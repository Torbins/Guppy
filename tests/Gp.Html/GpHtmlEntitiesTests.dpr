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

  Writeln('GpHtmlEntitiesTests PASS');
end.
