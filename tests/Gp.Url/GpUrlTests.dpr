{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpUrlTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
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

function BytesToString(const B: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(B);
end;

var
  U, Base, R: TGpUrl;
  P: TGpUrlParts;
  DU: TGpDataUrl;
  S, Mime, Encoded, Decoded: string;
  B: TBytes;
  IsBase64: Boolean;
  ResolvedOK: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;
  Check(TGpUrl.IsValidScheme('http'), 'scheme http');
  Check(TGpUrl.IsValidScheme('a+b-c.d'), 'scheme chars');
  Check(not TGpUrl.IsValidScheme('1http'), 'scheme rejects digit');
  Check(not TGpUrl.IsValidScheme(''), 'scheme empty');
  Check(TGpUrl.SchemeKindFor('HTTPS') = gpUrlSchemeHttps, 'SchemeKindFor https');
  Check(TGpUrl.SchemeKindFor('data') = gpUrlSchemeData, 'SchemeKindFor data');
  Check(TGpUrl.SchemeKindFor('x-custom') = gpUrlSchemeCustom, 'SchemeKindFor custom');
  Check(TGpUrl.DefaultPort('http') = 80, 'DefaultPort http');
  Check(TGpUrl.DefaultPort('https') = 443, 'DefaultPort https');
  Check(TGpUrl.DefaultPort('file') = -1, 'DefaultPort file');
  Check(TGpUrl.RemoveDotSegments('/a/./b/../c') = '/a/c', 'RemoveDotSegments');
  Check(TGpUrl.RemoveDotSegments('/a/b/..') = '/a/', 'RemoveDotSegments trailing');

  Check(TGpUrl.TryParse('http://Example.COM:80/a/../b?x=1#frag', U), 'parse http');
  Check(U.Scheme = 'http', 'scheme http value');
  Check(U.SchemeKind = gpUrlSchemeHttp, 'schemekind http');
  Check(U.Host = 'example.com', 'host lowercase');
  Check(U.HostName = 'example.com', 'HostName');
  Check(not U.HasPort, 'default port is null');
  Check(U.Port = -1, 'port null for default');
  Check(U.EffectivePort = 80, 'EffectivePort');
  Check(U.Path = '/b', 'dot segment removal');
  Check(U.Query = 'x=1', 'query');
  Check(U.HasQuery, 'HasQuery');
  Check(U.Fragment = 'frag', 'fragment');
  Check(U.HasFragment, 'HasFragment');
  Check(U.PathAndQuery = '/b?x=1', 'PathAndQuery');
  Check(U.Serialize = 'http://example.com/b?x=1#frag', 'Serialize http');
  Check(U.ToString = U.Serialize, 'ToString');
  Check(U.IsHttp, 'IsHttp');
  Check(not U.IsHttps, 'not IsHttps');
  Check(not U.IsSecure, 'not IsSecure http');
  Check(not U.CannotBeABase, 'not CannotBeABase http');

  Check(TGpUrl.TryParse('https://example.com', U), 'parse https');
  Check(U.IsHttps and U.IsSecure, 'https secure');
  Check(U.Origin.Serialize = 'https://example.com', 'Origin https');
  Check(U.OriginString = 'https://example.com', 'OriginString');
  Check(TGpUrl.TryParse('https://example.com:443/a', U), 'parse https 443');
  Check(U.Origin.Serialize = 'https://example.com', 'origin omits default port');

  Check(TGpUrl.TryParse('http://user:pass@example.com:8080/path', U), 'parse userinfo');
  Check(U.UserInfo = 'user:pass', 'UserInfo');
  Check(U.User = 'user', 'User');
  Check(U.Password = 'pass', 'Password');
  Check(U.Authority = 'user:pass@example.com:8080', 'Authority');
  Check(U.Origin.Serialize = 'http://example.com:8080', 'origin excludes userinfo');
  Check(U.Origin.HasPort and (U.Origin.Port = 8080), 'origin port');
  Check(U.Serialize = 'http://user:pass@example.com:8080/path', 'serialize userinfo');

  Check(TGpUrl.TryParse('http://[::1]:8080/x', U), 'parse ipv6');
  Check(U.Host = '[::1]', 'ipv6 host brackets');
  Check(U.HostName = '::1', 'ipv6 HostName');
  Check(U.IsIPv6, 'IsIPv6');
  Check(U.Port = 8080, 'ipv6 port');
  Check(U.Serialize = 'http://[::1]:8080/x', 'ipv6 serialize');

  Check(TGpUrl.TryParse('http://example.com/a%2Fb?x=%20#a%20b', U), 'parse percent');
  Check(U.Path = '/a%2Fb', 'path keeps percent');
  Check(U.PathDecoded = '/a/b', 'PathDecoded');
  Check(U.QueryDecoded = 'x= ', 'QueryDecoded');
  Check(U.FragmentDecoded = 'a b', 'FragmentDecoded');

  Check(TGpUrl.TryParse('file:///C:/dev/Guppy', U), 'parse file windows');
  Check(U.IsFile, 'IsFile');
  Check(U.SchemeKind = gpUrlSchemeFile, 'file kind');
  Check(U.Path = '/C:/dev/Guppy', 'file path');
  Check(U.FilePath = 'C:\dev\Guppy', 'file FilePath');
  Check(U.Origin.IsOpaque, 'file origin opaque');
  Check(U.OriginString = 'null', 'file origin null');

  Check(TGpUrl.TryParse('file://server/share/file.txt', U), 'parse file unc');
  Check(U.Host = 'server', 'file host');
  Check(U.FilePath = '\\server\share\file.txt', 'file UNC');

  Check(TGpUrl.TryParse('about:blank', U), 'parse about');
  Check(U.SchemeKind = gpUrlSchemeAbout, 'about kind');
  Check(U.IsAbout, 'IsAbout');
  Check(U.CannotBeABase, 'about cannot base');
  Check(U.Serialize = 'about:blank', 'about serialize');
  Check(U.Origin.IsOpaque, 'about origin');
  Check(U.OriginString = 'null', 'about origin null');

  Check(TGpUrl.TryParse('mailto:foo@example.com', U), 'parse mailto');
  Check(U.CannotBeABase, 'mailto cannot base');
  Check(U.Origin.IsOpaque, 'mailto origin');

  Check(TGpUrl.TryParse('javascript:alert(1)', U), 'parse javascript');
  Check(U.SchemeKind = gpUrlSchemeJavascript, 'javascript kind');
  Check(U.CannotBeABase, 'javascript cannot base');

  Check(TGpUrl.TryParse('data:,Hello%20World', U), 'parse data');
  Check(U.IsData, 'IsData');
  Check(U.CannotBeABase, 'data cannot base');
  Check(U.Serialize = 'data:,Hello%20World', 'data serialize');
  Check(U.TryDecodeData(Mime, B, IsBase64), 'data TryDecodeData');
  Check(Mime = 'text/plain;charset=US-ASCII', 'data default mime');
  Check(BytesToString(B) = 'Hello World', 'data percent payload');
  Check(not IsBase64, 'data not base64');

  Check(TGpUrl.TryDecodeData('data:text/plain;base64,SGVsbG8=', Mime, B, IsBase64), 'data base64');
  Check(Mime = 'text/plain', 'data base64 mime');
  Check(IsBase64, 'data base64 flag');
  Check(BytesToString(B) = 'Hello', 'data base64 payload');
  Check(TGpUrl.TryDecodeData('data:;base64,SGVsbG8=', Mime, B, IsBase64), 'data base64 empty mime');
  Check(Mime = 'text/plain;charset=US-ASCII', 'data base64 default mime');

  DU.TryDecode('data:text/html,%3Ch1%3EHi%3C/h1%3E', Mime, B, IsBase64);
  Check(Mime = 'text/html', 'TGpDataUrl mime');
  Check(BytesToString(B) = '<h1>Hi</h1>', 'TGpDataUrl payload');

  Base := TGpUrl.Parse('http://example.com/a/b?old#frag');
  Check(Base.Resolve('../c').Serialize = 'http://example.com/c', 'resolve ..');
  Check(TGpUrl.Resolve(Base, '/root').Serialize = 'http://example.com/root', 'resolve root');
  Check(TGpUrl.Resolve(Base, 'c').Serialize = 'http://example.com/a/c', 'resolve relative');
  Check(TGpUrl.Resolve(Base, '?new').Serialize = 'http://example.com/a/b?new', 'resolve query only');
  Check(TGpUrl.Resolve(Base, '#new').Serialize = 'http://example.com/a/b?old#new', 'resolve fragment only');
  Check(TGpUrl.Resolve(Base, '').Serialize = 'http://example.com/a/b?old', 'resolve empty drops fragment');
  Check(TGpUrl.Resolve(Base, 'https://other.example/x').Serialize = 'https://other.example/x', 'resolve absolute');
  Check(TGpUrl.Resolve(Base, '//other.example/x').Serialize = 'http://other.example/x', 'resolve scheme-relative');
  Check(TGpUrl.Resolve(Base, 'data:,x').Serialize = 'data:,x', 'resolve data');

  ResolvedOK := TGpUrl.TryResolve(Base, 'sub/page', R);
  Check(ResolvedOK and (R.Serialize = 'http://example.com/a/sub/page'), 'TryResolve relative');
  Check(not TGpUrl.TryResolve(Base, 'http://[bad', R), 'TryResolve invalid absolute');

  P := U.Parts;
  Check(P.Scheme <> '', 'Parts returns');

  Check(TGpPercent.IsUnreserved('A'), 'unreserved A');
  Check(TGpPercent.IsUnreserved('~'), 'unreserved ~');
  Check(not TGpPercent.IsUnreserved(' '), 'not unreserved space');
  Encoded := TGpPercent.Encode('a b&c=/' + string(#$00E9));
  Check(Encoded.Contains('%20'), 'percent encode space');
  Check(Encoded.Contains('%26'), 'percent encode amp');
  Check(Encoded.Contains('%3D'), 'percent encode equals');
  Check(Encoded.Contains('%C3%A9'), 'percent encode utf8');
  Check(Encoded.Contains('%2F'), 'percent encode slash');
  Check(TGpPercent.Decode(Encoded) = 'a b&c=/' + string(#$00E9), 'percent decode utf8');
  Check(TGpPercent.EncodePath('a/b c') = 'a/b%20c', 'EncodePath keeps slash');
  Check(TGpPercent.EncodeComponent('a/b') = 'a%2Fb', 'EncodeComponent');
  Check(TGpPercent.Decode('%20%C3%A9') = ' ' + string(#$00E9), 'percent Decode');
  Check(TGpPercent.Decode('a+b') = 'a+b', 'Decode does not plus-space');
  Check(TGpPercent.DecodeForm('a+b%20c') = 'a b c', 'DecodeForm plus');
  Check(TGpPercent.IsValidPercentEncoded('%20%C3%A9'), 'valid percent');
  Check(not TGpPercent.IsValidPercentEncoded('%'), 'invalid percent short');
  Check(not TGpPercent.IsValidPercentEncoded('%GG'), 'invalid percent hex');
  Check(TGpPercent.TryDecode('%20', Decoded) and (Decoded = ' '), 'TryDecode');
  Check(not TGpPercent.TryDecode('%', Decoded), 'TryDecode invalid');
  Check(Length(TGpPercent.DecodeBytes('%C3%A9')) = 2, 'DecodeBytes');
  Check(TGpPercent.TryDecodeBytes('%C3%A9', B) and (BytesToString(B) = string(#$00E9)), 'TryDecodeBytes');

  S := TGpUrl.PercentEncode('a b');
  Check(S = 'a%20b', 'TGpUrl.PercentEncode');
  Check(TGpUrl.PercentDecode(S) = 'a b', 'TGpUrl.PercentDecode');

  U := TGpUrl.Parse('https://example.com/x');
  S := U.Serialize;
  Check(string(U) = S, 'operator string');
  U := 'http://example.com/y';
  Check(U.Serialize = 'http://example.com/y', 'operator from string');
  Check(U = TGpUrl.Parse('http://example.com/y'), 'operator Equal');
  Check(U <> TGpUrl.Parse('http://example.com/z'), 'operator NotEqual');

  Writeln('GpUrlTests PASS');
end.
