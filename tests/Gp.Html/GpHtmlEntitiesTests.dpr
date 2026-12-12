{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtmlEntitiesTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

{ Error codes collected from DecodeWithErrors as 'code@offset ' in order. }
function ErrCodes(const ASource: string; const AContext: TGpHtmlEntityContext): string;
var
  Acc: string;
begin
  Acc := '';
  TGpHtmlEntities.DecodeWithErrors(ASource, AContext,
    procedure(const ACode: string; const AOffset: Integer)
    begin
      Acc := Acc + ACode + '@' + IntToStr(AOffset) + ' ';
    end);
  Result := Acc;
end;

var
  V: string;

begin
  ReportMemoryLeaksOnShutdown := True;
  Check(TGpHtmlEntities.DecodeText('&amp;') = '&', 'amp');
  Check(TGpHtmlEntities.DecodeText('&AMP;') = '&', 'AMP');
  Check(TGpHtmlEntities.DecodeText('&lt;') = '<', 'lt');
  Check(TGpHtmlEntities.DecodeText('&LT;') = '<', 'LT');
  Check(TGpHtmlEntities.DecodeText('&gt;') = '>', 'gt');
  Check(TGpHtmlEntities.DecodeText('&GT;') = '>', 'GT');
  Check(TGpHtmlEntities.DecodeText('&quot;') = '"', 'quot');
  Check(TGpHtmlEntities.DecodeText('&QUOT;') = '"', 'QUOT');
  Check(TGpHtmlEntities.DecodeText('&apos;') = '''', 'apos');
  Check(TGpHtmlEntities.DecodeText('&nbsp;')[1] = #$A0, 'nbsp');
  Check(TGpHtmlEntities.DecodeText('&copy;') = string(#$A9), 'copy');
  Check(TGpHtmlEntities.DecodeText('&reg;') = string(#$AE), 'reg');
  Check(TGpHtmlEntities.DecodeText('&trade;') = string(#$2122), 'trade');
  Check(TGpHtmlEntities.DecodeText('&hellip;') = string(#$2026), 'hellip');
  Check(TGpHtmlEntities.DecodeText('&mdash;') = string(#$2014), 'mdash');
  Check(TGpHtmlEntities.DecodeText('&euro;') = string(#$20AC), 'euro');
  Check(TGpHtmlEntities.DecodeText('&eacute;') = string(#$E9), 'eacute');
  Check(TGpHtmlEntities.DecodeText('&Eacute;') = string(#$C9), 'Eacute');
  Check(TGpHtmlEntities.DecodeText('&zwnj;') = string(#$200C), 'zwnj');
  Check(TGpHtmlEntities.DecodeText('&zwj;') = string(#$200D), 'zwj');
  Check(TGpHtmlEntities.DecodeText('&amp;amp;') = '&amp;', 'nested');
  Check(TGpHtmlEntities.DecodeText('&bogus;') = '&bogus;', 'unknown named');
  // WHATWG longest-prefix matching (PLAN 22.a): `&notanentity;` -> `&not` + `anentity;`
  Check(TGpHtmlEntities.DecodeText('&notanentity;') = string(#$AC) + 'anentity;', 'longest-prefix legacy not');
  Check(TGpHtmlEntities.DecodeText('&notit;') = string(#$AC) + 'it;', 'longest-prefix notit');
  Check(TGpHtmlEntities.DecodeText('&notin;') = string(#$2209), 'longest-prefix notin wins');
  Check(TGpHtmlEntities.DecodeText('&notinx;') = string(#$AC) + 'inx;', 'longest-prefix not shadowed');
  Check(TGpHtmlEntities.DecodeText('&ampamp;') = '&amp;', 'longest-prefix amp');
  Check(TGpHtmlEntities.DecodeText('&ampx') = '&x', 'longest-prefix amp no-semi text');
  Check(TGpHtmlEntities.DecodeAttribute('&notanentity;') = '&notanentity;', 'attribute rule blocks prefix inside semi name');
  Check(TGpHtmlEntities.DecodeAttribute('&notin;') = string(#$2209), 'attribute longest-prefix semi');
  Check(TGpHtmlEntities.DecodeAttribute('&notit;') = '&notit;', 'attribute rule blocks no-semi prefix');
  Check(TGpHtmlEntities.DecodeAttribute('&ampx') = '&ampx', 'attribute rule blocks amp');
  Check(TGpHtmlEntities.DecodeAttribute('&amp=1') = '&amp=1', 'attribute rule blocks equals');

  Check(TGpHtmlEntities.DecodeText('&#65;') = 'A', 'decimal');
  Check(TGpHtmlEntities.DecodeText('&#00065;') = 'A', 'decimal leading zeros');
  Check(TGpHtmlEntities.DecodeText('&#x41;') = 'A', 'hex lowercase x');
  Check(TGpHtmlEntities.DecodeText('&#X41;') = 'A', 'hex uppercase X');
  Check(TGpHtmlEntities.DecodeText('&#x1F600;') = string(#$D83D#$DE00), 'hex astral');
  Check(TGpHtmlEntities.DecodeText('&#128512;') = string(#$D83D#$DE00), 'decimal astral');
  Check(TGpHtmlEntities.DecodeText('&#128;') = string(#$20AC), 'numeric windows-1252 0x80');
  Check(TGpHtmlEntities.DecodeText('&#x80;') = string(#$20AC), 'hex windows-1252 0x80');
  Check(TGpHtmlEntities.DecodeText('&#x9F;') = string(#$0178), 'hex windows-1252 0x9F');
  Check(TGpHtmlEntities.DecodeText('&#0;') = string(#$FFFD), 'numeric zero');
  Check(TGpHtmlEntities.DecodeText('&#xD800;') = string(#$FFFD), 'numeric surrogate');
  Check(TGpHtmlEntities.DecodeText('&#x110000;') = string(#$FFFD), 'numeric too large');
  Check(TGpHtmlEntities.DecodeText('&#x;') = '&#x;', 'numeric no digits');
  Check(TGpHtmlEntities.DecodeText('&#xGG;') = '&#xGG;', 'numeric bad hex');
  Check(TGpHtmlEntities.DecodeText('&#;') = '&#;', 'numeric no number');
  Check(TGpHtmlEntities.DecodeText('&#') = '&#', 'numeric truncated');

  Check(TGpHtmlEntities.DecodeText('&amp') = '&', 'amp no semicolon text');
  Check(TGpHtmlEntities.DecodeText('&copy') = string(#$A9), 'copy no semicolon text');
  Check(TGpHtmlEntities.DecodeText('&nbsp')[1] = #$A0, 'nbsp no semicolon text');
  Check(TGpHtmlEntities.DecodeText('&ampx') = '&x', 'no semicolon alnum boundary text longest-prefix');
  Check(TGpHtmlEntities.DecodeAttribute('&amp=1') = '&amp=1', 'attribute no semicolon before equals');
  Check(TGpHtmlEntities.DecodeAttribute('&ampx') = '&ampx', 'attribute no semicolon alnum');
  Check(TGpHtmlEntities.DecodeAttribute('&amp;=1') = '&=1', 'attribute semicolon');
  Check(TGpHtmlEntities.DecodeAttribute('&amp=1') = '&amp=1', 'attribute amp no semicolon equals');
  Check(TGpHtmlEntities.DecodeAttribute('&amp ') = '& ', 'attribute amp no semicolon space');

  // TryDecodeNamedSpan: allocation-free probe used by Decode and the
  // tokenizer's character-reference error scan.
  Check(TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 2, 3, True), 'span amp semi');
  Check(TGpHtmlEntities.TryDecodeNamedSpan('&amp', 2, 3, False), 'span amp legacy');
  Check(TGpHtmlEntities.TryDecodeNamedSpan('xnotin;', 2, 5, True), 'span notin semi');
  Check(not TGpHtmlEntities.TryDecodeNamedSpan('&ampx', 2, 4, False), 'span ampx no match');
  Check(TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 2, 3, False), 'span amp legacy key ignoring following semi');
  Check(TGpHtmlEntities.TryDecode('amp;', V) and (V = '&'), 'TryDecode named');
  Check(TGpHtmlEntities.TryDecode('&#65;', V) and (V = 'A'), 'TryDecode numeric');
  Check(not TGpHtmlEntities.TryDecode('bogus;', V), 'TryDecode unknown');
  Check(TGpHtmlEntities.Decode('amp;') = '&', 'Decode');
  Check(TGpHtmlEntities.Decode('bogus;') = '&bogus;', 'Decode unknown restores');
  // Single-entity Decode mirrors TryDecode's optional '&'.
  Check(TGpHtmlEntities.Decode('&amp;') = '&', 'Decode with amp');
  Check(TGpHtmlEntities.Decode('&bogus;') = '&bogus;', 'Decode unknown with amp not doubled');
  Check(TGpHtmlEntities.Decode('&') = '&', 'Decode bare amp');

  // Two-codepoint entities and the longest name in the table.
  Check(TGpHtmlEntities.DecodeText('&acE;') = string(#$223E#$0333), 'two codepoints acE');
  Check(TGpHtmlEntities.DecodeText('&NotEqualTilde;') = string(#$2242#$0338), 'two codepoints NotEqualTilde');
  Check(TGpHtmlEntities.DecodeText('&fjlig;') = 'fj', 'two codepoints fjlig');
  Check(TGpHtmlEntities.DecodeText('&CounterClockwiseContourIntegral;') = string(#$2233), 'longest name');
  Check(TGpHtmlEntities.TryDecodeNamed('fjlig;', V) and (V = 'fj'), 'TryDecodeNamed two codepoints');
  Check(TGpHtmlEntities.DecodeText('&frac12;') = string(#$BD), 'frac12 semi');
  Check(TGpHtmlEntities.DecodeAttribute('&frac12') = string(#$BD), 'frac12 legacy at end of attribute');
  Check(TGpHtmlEntities.DecodeAttribute('&frac12=') = '&frac12=', 'frac12 legacy blocked by equals');
  Check(TGpHtmlEntities.DecodeAttribute('&notin') = '&notin', 'attribute blocks prefix of notin');
  Check(TGpHtmlEntities.DecodeText('&Amp;') = '&Amp;', 'named matching is case-sensitive');

  // Windows-1252 numeric remap (WHATWG numeric character reference end
  // state): every mapped C1 code point, plus the unmapped ones stay as-is.
  var RemapFrom: TArray<Cardinal> := [$80,$82,$83,$84,$85,$86,$87,$88,$89,$8A,$8B,$8C,$8E,$91,$92,$93,$94,$95,$96,$97,$98,$99,$9A,$9B,$9C,$9E,$9F];
  var RemapTo: TArray<Cardinal> := [$20AC,$201A,$0192,$201E,$2026,$2020,$2021,$02C6,$2030,$0160,$2039,$0152,$017D,$2018,$2019,$201C,$201D,$2022,$2013,$2014,$02DC,$2122,$0161,$203A,$0153,$017E,$0178];
  for var RI := 0 to High(RemapFrom) do
    Check(TGpHtmlEntities.DecodeText('&#x' + IntToHex(RemapFrom[RI], 1) + ';') = string(Char(RemapTo[RI])),
      'windows-1252 remap ' + IntToHex(RemapFrom[RI], 2));
  for var UCp in [$81, $8D, $8F, $90, $9D] do
    Check(TGpHtmlEntities.DecodeText('&#x' + IntToHex(UCp, 1) + ';') = string(Char(UCp)),
      'windows-1252 unmapped ' + IntToHex(UCp, 2));
  Check(TGpHtmlEntities.DecodeText('&#x10FFFF;') = string(#$DBFF#$DFFF), 'numeric max codepoint');
  Check(TGpHtmlEntities.DecodeText('&#x1FFFE;') = string(#$D83F#$DFFE), 'astral noncharacter as-is');
  Check(TGpHtmlEntities.DecodeText('&#xFFFFFFFFFFFFFFFF;') = string(#$FFFD), 'numeric huge hex overflow');

  // Numeric character-reference errors (code + offset convention: the
  // classification errors point just past the ';', or at the first
  // non-digit when the semicolon is missing).
  Check(ErrCodes('&#0;', gpHtmlEntityText) = 'null-character-reference@5 ', 'err null ref');
  Check(ErrCodes('&#x0;', gpHtmlEntityText) = 'null-character-reference@6 ', 'err null hex ref');
  Check(ErrCodes('&#xD800;', gpHtmlEntityText) = 'surrogate-character-reference@9 ', 'err surrogate ref');
  Check(ErrCodes('&#x110000;', gpHtmlEntityText) = 'character-reference-outside-unicode-range@11 ', 'err outside range ref');
  Check(ErrCodes('&#xFDD0;', gpHtmlEntityText) = 'noncharacter-character-reference@9 ', 'err noncharacter ref');
  Check(ErrCodes('&#xFFFE;', gpHtmlEntityText) = 'noncharacter-character-reference@9 ', 'err noncharacter FFFE ref');
  Check(TGpHtmlEntities.DecodeText('&#xFFFE;') = string(#$FFFE), 'noncharacter ref as-is');
  Check(ErrCodes('&#x1FFFE;', gpHtmlEntityText) = 'noncharacter-character-reference@10 ', 'err astral noncharacter ref');
  Check(ErrCodes('&#1;', gpHtmlEntityText) = 'control-character-reference@5 ', 'err control ref');
  Check(ErrCodes('&#13;', gpHtmlEntityText) = 'control-character-reference@6 ', 'err CR ref');
  Check(ErrCodes('&#x7F;', gpHtmlEntityText) = 'control-character-reference@7 ', 'err DEL ref');
  Check(ErrCodes('&#9;', gpHtmlEntityText) = '', 'tab ref no error');
  Check(ErrCodes('&#12;', gpHtmlEntityText) = '', 'FF ref no error');
  Check(ErrCodes('&#32;', gpHtmlEntityText) = '', 'space ref no error');
  Check(ErrCodes('&#65', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@5 ', 'err numeric missing semi');
  Check(ErrCodes('&#x41', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@6 ', 'err hex missing semi');
  Check(ErrCodes('&#xD800', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@8 surrogate-character-reference@8 ', 'err missing semi before surrogate');
  Check(ErrCodes('&#;', gpHtmlEntityText) = 'absence-of-digits-in-numeric-character-reference@3 ', 'err decimal no digits');
  Check(ErrCodes('&#x;', gpHtmlEntityText) = 'absence-of-digits-in-numeric-character-reference@4 ', 'err hex no digits');
  Check(ErrCodes('&#xZ;', gpHtmlEntityText) = 'absence-of-digits-in-numeric-character-reference@4 ', 'err hex bad digit');
  Check(TGpHtmlEntities.DecodeText('&#xZ;') = '&#xZ;', 'hex bad digit stays literal');

  // Named character-reference errors.
  Check(ErrCodes('&bogus;', gpHtmlEntityText) = 'unknown-named-character-reference@7 ', 'err unknown named');
  Check(ErrCodes('&bogus', gpHtmlEntityText) = '', 'unknown without semi no error');
  Check(ErrCodes('&Amp;', gpHtmlEntityText) = 'unknown-named-character-reference@5 ', 'err unknown case');
  Check(ErrCodes('&noti;', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@5 ', 'err named missing semi');
  Check(ErrCodes('&notin', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@5 ', 'err named prefix missing semi');
  Check(TGpHtmlEntities.DecodeText('&notin') = string(#$AC) + 'in', 'named prefix decodes not');
  Check(ErrCodes('&notit;', gpHtmlEntityAttribute) = '', 'attr blocked prefix no error');
  Check(ErrCodes('&ampersand;', gpHtmlEntityText) = 'missing-semicolon-after-character-reference@5 ', 'err amp prefix missing semi');
  Check(TGpHtmlEntities.DecodeText('&ampersand;') = '&ersand;', 'amp prefix decodes in text');
  Check(TGpHtmlEntities.DecodeAttribute('&ampersand;') = '&ampersand;', 'amp prefix stays literal in attribute');
  Check(ErrCodes('&;', gpHtmlEntityText) = '', 'bare amp semi no error');

  // Direct numeric/named helpers.
  Check(TGpHtmlEntities.TryDecodeNumeric('#65;', V) and (V = 'A'), 'TryDecodeNumeric semi');
  Check(TGpHtmlEntities.TryDecodeNumeric('#x41', V) and (V = 'A'), 'TryDecodeNumeric no semi');
  Check(not TGpHtmlEntities.TryDecodeNumeric('#x', V), 'TryDecodeNumeric no digits');
  Check(not TGpHtmlEntities.TryDecodeNumeric('#65x', V), 'TryDecodeNumeric trailing junk');
  Check(TGpHtmlEntities.TryDecodeNumeric('#0;', V) and (V = string(#$FFFD)), 'TryDecodeNumeric zero');
  Check(TGpHtmlEntities.TryDecodeNumeric('#99999999999999999;', V) and (V = string(#$FFFD)), 'TryDecodeNumeric overflow');
  Check(TGpHtmlEntities.TryDecode('&amp;', V) and (V = '&'), 'TryDecode with amp');

  // TryDecodeNamedSpan bounds: out-of-range probes are false, not crashes.
  Check(not TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 10, 3, True), 'span start past end');
  Check(not TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 2, 100, True), 'span length past end');
  Check(not TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 0, 3, True), 'span start zero');
  Check(not TGpHtmlEntities.TryDecodeNamedSpan('&amp;', 2, 0, False), 'span length zero');

  Writeln('GpHtmlEntitiesTests PASS');
end.
