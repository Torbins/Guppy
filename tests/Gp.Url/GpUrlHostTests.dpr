{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpUrlHostTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function CanParse(const AUrl: string): Boolean;
var
  U: TGpUrl;
begin
  Result := TGpUrl.TryParse(AUrl, U);
end;

function CheckHost(const AUrl, AWant, AName: string): Boolean;
var
  U: TGpUrl;
begin
  if not TGpUrl.TryParse(AUrl, U) then
  begin
    Writeln('FAIL ', AName, ' parse');
    Halt(1);
  end;
  if U.Host <> AWant then
  begin
    Writeln('FAIL ', AName, ' got ', U.Host, ' want ', AWant);
    Halt(1);
  end;
  Result := True;
end;

procedure CheckReject(const AUrl, AName: string);
begin
  Check(not CanParse(AUrl), AName);
end;

procedure TestIpv4Valid;
begin
  CheckHost('http://192.0x00A80001', '192.168.0.1', 'IPv4 hex');
  CheckHost('http://192.168.0x000A.1', '192.168.10.1', 'IPv4 per-part hex');
  CheckHost('http://192.168.1.0x1', '192.168.1.1', 'IPv4 last hex');
  CheckHost('http://0xC0.0xA8.0x0.0x1', '192.168.0.1', 'IPv4 all hex');
  CheckHost('http://0xC0.0xA8.1', '192.168.0.1', 'IPv4 short hex');
  CheckHost('http://0xC0.0xA801', '192.0.168.1', 'IPv4 short hex 2');
  CheckHost('http://0300.0250.0.1', '192.168.0.1', 'IPv4 octal');
  CheckHost('http://0300.0250.1', '192.168.0.1', 'IPv4 short octal');
  CheckHost('http://192.168.1', '192.168.0.1', 'IPv4 short');
  CheckHost('http://192.168.1.', '192.168.0.1', 'IPv4 short trailing dot');
  CheckHost('http://192.168.257', '192.168.1.1', 'IPv4 short overflow last');
  CheckHost('http://192.168.257.', '192.168.1.1', 'IPv4 short overflow last trailing');
  CheckHost('http://256', '0.0.1.0', 'IPv4 total short');
  CheckHost('http://256.', '0.0.1.0', 'IPv4 total short trailing');
  CheckHost('http://999999999', '59.154.201.255', 'IPv4 total numeric');
  CheckHost('http://999999999.', '59.154.201.255', 'IPv4 total numeric trailing');
  CheckHost('http://4294967295', '255.255.255.255', 'IPv4 max');
  CheckHost('http://4294967295.', '255.255.255.255', 'IPv4 max trailing');
  CheckHost('http://0xffffffff', '255.255.255.255', 'IPv4 hex max');
  CheckHost('http://1.2.3.4.', '1.2.3.4', 'IPv4 trailing dot');
  CheckHost('http://1.2.3.8', '1.2.3.8', 'IPv4 last part 8');
end;

procedure TestIpv4Invalid;
begin
  CheckReject('http://1.2.3.4.5', 'IPv4 too many parts');
  CheckReject('http://1.2.3.4.5.', 'IPv4 too many parts trailing');
  CheckReject('http://1.2.3.08', 'IPv4 invalid last octal');
  CheckReject('http://1.2.3.09', 'IPv4 invalid last octal 9');
  CheckReject('http://1.2.3.09.', 'IPv4 invalid last octal trailing');
  CheckReject('http://09.2.3.4', 'IPv4 invalid octal lead');
  CheckReject('http://09.2.3.4.', 'IPv4 invalid octal lead trailing');
  CheckReject('http://4294967296', 'IPv4 overflow');
  CheckReject('http://4294967296.', 'IPv4 overflow trailing');
  CheckReject('http://18446744073709551616', 'IPv4 UInt64 overflow');
  CheckReject('http://18446744073709551616.', 'IPv4 UInt64 overflow trailing');
  CheckReject('http://18446744073709551697', 'IPv4 huge');
  CheckReject('http://4294967295.1', 'IPv4 last overflow with leading');
  CheckReject('http://256.256.256.256', 'IPv4 all parts overflow');
  CheckReject('http://256.0.0.1', 'IPv4 first part overflow');
  CheckReject('http://192.168.0.257', 'IPv4 last part overflow');
  CheckReject('http://192.168.0.1 hello', 'IPv4 trailing garbage');
  CheckReject('http://0x100000000', 'IPv4 hex overflow');
  CheckReject('http://0xffffffff1', 'IPv4 hex overflow digit');
  CheckReject('http://0x100.2.3.4', 'IPv4 hex first overflow');
  CheckReject('http://0x1.2.3.4.5', 'IPv4 hex too many');
  CheckReject('http://foo.1.2.3.4', 'IPv4 invalid earlier part');
  CheckReject('http://foo.0x4', 'IPv4 invalid earlier hex');
  CheckReject('http://foo.0x', 'IPv4 invalid earlier empty hex');
end;

procedure TestIpv6;
begin
  CheckHost('http://[::1]:8080/x', '[::1]', 'IPv6 simple');
  CheckHost('http://[1:0::]', '[1::]', 'IPv6 trailing compression');
  CheckHost('http://[1::]', '[1::]', 'IPv6 trailing compression already');
  CheckHost('http://[1:2:3:4:5:6:7::]', '[1:2:3:4:5:6:7:0]', 'IPv6 compression one');
  CheckHost('http://[1:2:0:0:5:0:0:0]', '[1:2:0:0:5::]', 'IPv6 longest run');
  CheckHost('http://[1:2:0:0:0:0:0:3]', '[1:2::3]', 'IPv6 longer run');
  CheckHost('http://[0:1:2:3:4:5:6:7]', '[0:1:2:3:4:5:6:7]', 'IPv6 no compression length1');
  CheckHost('http://[1:0:0:2:0:0:3:4]', '[1::2:0:0:3:4]', 'IPv6 choose first equal run');
  CheckHost('http://[1:0:0:2:0:0:0:4]', '[1:0:0:2::4]', 'IPv6 choose longer run');
  CheckHost('http://[::ffff:192.0.2.1]', '[::ffff:c000:201]', 'IPv6 embedded IPv4');
  CheckHost('http://[::ffff:c000:201]', '[::ffff:c000:201]', 'IPv6 embedded IPv4 hex input');
  CheckHost('http://[::1.2.3.4]', '[::102:304]', 'IPv6 embedded IPv4 simple');
  CheckHost('http://[1:2:3:4:5:6:192.0.2.1]', '[1:2:3:4:5:6:c000:201]', 'IPv6 embedded IPv4 full');
  CheckHost('http://[1:2:3:4:5::192.0.2.1]', '[1:2:3:4:5:0:c000:201]', 'IPv6 embedded IPv4 one explicit zero');
end;

procedure TestIpv6Invalid;
begin
  CheckReject('http://[]', 'IPv6 empty');
  CheckReject('http://[:]', 'IPv6 colon only');
  CheckReject('http://[::1.2.3.4x]', 'IPv6 bad embedded IPv4 x');
  CheckReject('http://[::1.2.3.]', 'IPv6 bad embedded IPv4 trailing dot');
  CheckReject('http://[::1.2.]', 'IPv6 bad embedded IPv4 shortened');
  CheckReject('http://[::1.]', 'IPv6 bad embedded IPv4 one');
  CheckReject('http://[::.1.2]', 'IPv6 bad embedded IPv4 empty first');
  CheckReject('http://[::.1]', 'IPv6 bad embedded IPv4 empty first one');
  CheckReject('http://[::1.2.3.4.5]', 'IPv6 embedded IPv4 too many');
  CheckReject('http://[::127.0.0.0.1]', 'IPv6 embedded IPv4 too many 127');
  CheckReject('http://[::%31]', 'IPv6 percent');
  CheckReject('http://[0::0::0]', 'IPv6 two compression');
  CheckReject('http://[0:.0]', 'IPv6 empty hex before IPv4');
  CheckReject('http://[0:0:]', 'IPv6 trailing colon');
  CheckReject('http://[0:1:2:3:4:5:6:7:8]', 'IPv6 too many groups');
  CheckReject('http://[1:2:3:4:5:6:7:8::]', 'IPv6 compression no room');
  CheckReject('http://[0:1.00.0.0.0]', 'IPv6 embedded IPv4 leading zeros');
  CheckReject('http://[0:1.290.0.0.0]', 'IPv6 embedded IPv4 out of range');
  CheckReject('http://[0:1.23.23]', 'IPv6 embedded IPv4 too few');
  CheckReject('http://[0x1::]', 'IPv6 hex prefix');
end;

procedure TestForbiddenCodePoints;
const
  Forbidden: array[0..12] of string = (
    'a b', 'a^b', 'a|b', 'a<b', 'a>b',
    'a[b', 'a]b', 'a:b', 'a' + #0 + 'b', 'a' + #$7F + 'b',
    'a%b', 'a%', 'a%GG'
  );
var
  F: string;
begin
  for F in Forbidden do
    CheckReject('http://' + F + '/', 'forbidden host code point');
  CheckReject('http://example example.com', 'space in host');
  CheckReject('http://Goo%20 goo%7C|.com', 'mixed invalid host');
  CheckHost('http://a\b/', 'a', 'backslash ends special host');
end;

procedure TestPort;
var
  U: TGpUrl;
begin
  CheckReject('http://a:-80/', 'negative port');
  CheckReject('http://a:-1/', 'negative port 1');
  CheckReject('http://a:abc/', 'nonnumeric port');
  CheckReject('http://a:80x/', 'trailing port garbage');
  CheckReject('http://a:x80/', 'leading port garbage');
  CheckReject('http://a:65536/', 'port too high');
  CheckReject('http://a:4294967377/', 'port overflow');
  CheckReject('http://a:18446744073709551697/', 'port huge');
  CheckReject('http://a:+80/', 'port plus');
  CheckReject('http://a: 80/', 'port space');
  CheckReject('http://a::80/', 'port colon');
  Check(TGpUrl.TryParse('http://a:00080/', U) and (not U.HasPort) and (U.EffectivePort = 80), 'port leading zeros default null');
  Check(TGpUrl.TryParse('http://a:0/', U) and U.HasPort and (U.Port = 0), 'port zero');
  Check(TGpUrl.TryParse('http://a:65535/', U) and (U.Port = 65535), 'port max');
  Check(TGpUrl.TryParse('http://a:/', U) and not U.HasPort, 'empty port');
end;

procedure TestAsciiTabNewline;
var
  U: TGpUrl;
begin
  Check(TGpUrl.TryParse('h' + #9 + 't' + #10 + 't' + #13 + 'p://h' + #9 + 'o' + #10 + 's' + #13 +
    't:9' + #9 + '0' + #10 + '0' + #13 + '0/p' + #9 + 'a' + #10 + 't' + #13 + 'h?q' + #9 + 'u' + #10 +
    'e' + #13 + 'ry#f' + #9 + 'r' + #10 + 'a' + #13 + 'g', U), 'ASCII tab/newline removal parse');
  Check(U.Serialize = 'http://host:9000/path?query#frag', 'ASCII tab/newline removal serialization');
  CheckHost('http://f:' + #10 + '/c', 'f', 'newline in empty port');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestIpv4Valid;
  TestIpv4Invalid;
  TestIpv6;
  TestIpv6Invalid;
  TestForbiddenCodePoints;
  TestPort;
  TestAsciiTabNewline;
  Writeln('GpUrlHostTests PASS');
end.
