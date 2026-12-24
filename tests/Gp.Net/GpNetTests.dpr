{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Net tests (step 19): data:, file:, headers, cookies, cache, client.

program GpNetTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.IOUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Net in '..\..\src\Gp.Net\Gp.Net.pas',
  Gp.Net.Sink.HttpClient in '..\..\src\Gp.Net\Gp.Net.Sink.HttpClient.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckInt(const Got, Want: Int64; const Name: string);
begin
  if Got <> Want then
  begin
    Writeln('FAIL ', Name, ' got ', Got, ' want ', Want);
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
  Client: TGpHttpClient;
  Sink: IGpHttpSink;
  Result: TGpResult<TGpResponse, TGpNetError>;
  Resp: TGpResponse;
  Headers: TGpHeaders;
  CookieJar: TGpCookieJar;
  Cache: TGpCache;
  TempFile: string;
  TempPath: string;
  Url: TGpUrl;
  Cancel: TGpCancellation;
  Req: TGpRequest;
  Opt: TGpOption<TGpResponse>;
  Decoded: string;
begin
  ReportMemoryLeaksOnShutdown := True;

  Sink := TGpHttpSinkHttpClient.Create;
  Client := TGpHttpClient.Create(Sink);
  try
    { ---------- TGpHeaders ---------- }
    Headers := Default(TGpHeaders);
    Headers.Add('Content-Type', 'text/html');
    Headers.Add('Set-Cookie', 'a=1');
    Headers.Add('Set-Cookie', 'b=2');
    CheckInt(Headers.Count, 3, 'headers count');
    CheckStr(Headers.Get('Content-Type'), 'text/html', 'headers get');
    CheckStr(Headers.Get('content-type'), 'text/html', 'headers get case-insensitive');
    CheckStr(Headers.Get('Missing'), '', 'headers get missing');
    Check(Headers.Has('SET-COOKIE'), 'headers has case-insensitive');
    Check(not Headers.Has('X-Not-There'), 'headers has missing');
    CheckInt(Length(Headers.GetAll('Set-Cookie')), 2, 'headers getall count');

    { ---------- TGpRequest ---------- }
    Req := TGpRequest.Get('data:text/plain,hello');
    Check(Req.Url.IsData, 'request url is data');

    Req := TGpRequest.Get('not a url');
    Check(not Req.Url.IsValid, 'request get invalid url');

    { ---------- TGpResponse ---------- }
    Resp := Default(TGpResponse);
    Resp.StatusCode := 200;
    Check(Resp.IsSuccess, 'response is success 200');
    Resp.StatusCode := 304;
    Check(not Resp.IsSuccess, 'response is not success 304');

    { ---------- scheme: data: ---------- }
    Result := Client.Get('data:text/plain,hello');
    Check(Result.IsOk, 'data get ok');
    if Result.IsOk then
    begin
      Resp := Result.Value;
      CheckInt(Resp.StatusCode, 200, 'data status');
      CheckStr(Resp.Headers.Get('Content-Type'), 'text/plain', 'data content-type');
      Check(TGpTextEncoding.Utf8.TryDecode(Resp.Body, Decoded), 'data body decode');
      CheckStr(Decoded, 'hello', 'data body');
    end;

    Result := Client.Get('data:,');
    Check(Result.IsOk, 'data empty get ok');

    Result := Client.Get('data:text/plain;base64,SGVsbG8=');
    Check(Result.IsOk, 'data base64 get ok');
    if Result.IsOk then
    begin
      Check(TGpTextEncoding.Utf8.TryDecode(Result.Value.Body, Decoded), 'data base64 body decode');
      CheckStr(Decoded, 'Hello', 'data base64 body');
    end;

    { ---------- scheme: file: ---------- }
    TempPath := TPath.GetTempPath;
    TempFile := TPath.Combine(TempPath, 'GpNetTests-file.txt');
    TFile.WriteAllText(TempFile, 'file contents here');
    var FileUrl := 'file:///' + StringReplace(TempFile, '\', '/', [rfReplaceAll]);

    Result := Client.Get(FileUrl);
    Check(Result.IsOk, 'file get ok');
    if Result.IsOk then
    begin
      Resp := Result.Value;
      CheckInt(Resp.StatusCode, 200, 'file status');
      Check(TGpTextEncoding.Utf8.TryDecode(Resp.Body, Decoded), 'file body decode');
      CheckStr(Decoded, 'file contents here', 'file body');
    end;

    Result := Client.Get('file:///nonexistent.txt');
    Check(not Result.IsOk, 'file missing get error');
    if not Result.IsOk then
      CheckInt(Result.Error.Code, GpNetConnectionFailed, 'file missing error code');

    Result := Client.Get('file:');
    Check(not Result.IsOk, 'file no path get error');

    TFile.Delete(TempFile);

    { ---------- unsupported scheme ---------- }
    Result := Client.Get('ftp://example.com/');
    Check(not Result.IsOk, 'unsupported scheme error');
    if not Result.IsOk then
      CheckInt(Result.Error.Code, GpNetUnsupportedScheme, 'unsupported scheme error code');

    { ---------- invalid url ---------- }
    Result := Client.Get('   ');
    Check(not Result.IsOk, 'blank url error');

    { ---------- TGpCookieJar ---------- }
    CookieJar := TGpCookieJar.Create;
    try
      CheckInt(CookieJar.Count, 0, 'cookie jar empty');
      var C1: TGpCookie;
      C1 := Default(TGpCookie);
      C1.Name := 'session';
      C1.Value := 'abc123';
      C1.Domain := 'example.com';
      C1.Path := '/';
      C1.Expires := 0;
      C1.HttpOnly := False;
      C1.Secure := False;
      CookieJar.Add(C1);
      CheckInt(CookieJar.Count, 1, 'cookie jar count');

      TGpUrl.TryParse('http://example.com/', Url);
      CheckStr(CookieJar.Get(Url), 'session=abc123', 'cookie jar get matching');

      TGpUrl.TryParse('http://sub.example.com/', Url);
      CheckStr(CookieJar.Get(Url), 'session=abc123', 'cookie jar get matching subdomain');

      { Same name + domain + path replaces the existing cookie. }
      var C1Replacement: TGpCookie;
      C1Replacement := C1;
      C1Replacement.Value := 'updated';
      CookieJar.Add(C1Replacement);
      CheckInt(CookieJar.Count, 1, 'cookie jar replacement keeps count');
      CheckStr(CookieJar.Get(Url), 'session=updated', 'cookie jar replacement value');
      C1Replacement.Value := 'abc123';
      CookieJar.Add(C1Replacement);

      TGpUrl.TryParse('http://other.com/', Url);
      CheckStr(CookieJar.Get(Url), '', 'cookie jar get non-matching domain');

      { Expired cookie }
      var C2: TGpCookie;
      C2 := Default(TGpCookie);
      C2.Name := 'old';
      C2.Value := 'x';
      C2.Domain := 'example.com';
      C2.Path := '/';
      C2.Expires := EncodeDate(2000, 1, 1);
      C2.HttpOnly := False;
      C2.Secure := False;
      CookieJar.Add(C2);
      CheckInt(CookieJar.Count, 2, 'cookie jar count after expired add');
      TGpUrl.TryParse('http://example.com/', Url);
      CheckStr(CookieJar.Get(Url), 'session=abc123', 'cookie jar get excludes expired');

      CookieJar.Clear;
      CheckInt(CookieJar.Count, 0, 'cookie jar clear');
    finally
      CookieJar.Free;
    end;

    { ---------- TGpCache ---------- }
    Cache := TGpCache.Create;
    try
      CheckInt(Cache.Count, 0, 'cache empty');
      TGpUrl.TryParse('http://example.com/cached', Url);
      Resp := Default(TGpResponse);
      Resp.StatusCode := 200;
      Resp.Body := TEncoding.UTF8.GetBytes('cached body');
      Cache.Put(Url, Resp, 0);
      CheckInt(Cache.Count, 1, 'cache count after put');

      Opt := Cache.Get(Url);
      Check(Opt.IsSome, 'cache get some');
      if Opt.IsSome then
        Check(TGpTextEncoding.Utf8.TryDecode(Opt.Value.Body, Decoded), 'cache get body decode');
      CheckStr(Decoded, 'cached body', 'cache get body');

      { Cache miss for different URL }
      TGpUrl.TryParse('http://example.com/other', Url);
      Opt := Cache.Get(Url);
      Check(not Opt.IsSome, 'cache get none for different url');

      { Expired cache entry }
      TGpUrl.TryParse('http://example.com/expiring', Url);
      Resp := Default(TGpResponse);
      Resp.StatusCode := 200;
      Cache.Put(Url, Resp, EncodeDate(2000, 1, 1));
      Opt := Cache.Get(Url);
      Check(not Opt.IsSome, 'cache get none for expired');

      Cache.Clear;
      CheckInt(Cache.Count, 0, 'cache clear');
    finally
      Cache.Free;
    end;

    { ---------- TGpCancellation integration ---------- }
    Cancel := TGpCancellation.Create;
    try
      Cancel.Cancel;
      var CancelUrl: TGpUrl;
      TGpUrl.TryParse('data:text/plain,x', CancelUrl);
      Req := TGpRequest.GetUrl(CancelUrl);
      Req.Cancellation := Cancel;
      Result := Client.Send(Req);
      Check(not Result.IsOk, 'cancelled request error');
      if not Result.IsOk then
        CheckInt(Result.Error.Code, GpNetCancelled, 'cancelled request error code');
    finally
      Cancel.Free;
    end;

  finally
    Client.Free;
    Sink := nil;
  end;

  Writeln('GpNetTests: all checks passed');
end.
