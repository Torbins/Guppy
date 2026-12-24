{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Live local-server tests for Gp.Net step 19 (http: + https:).
// Skipped unless GPNET_TEST_HTTP_URL and/or GPNET_TEST_HTTPS_URL is set.

program GpNetLiveTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.Net.URLClient,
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

type
  TCancelAfterDelay = class(TThread)
  strict private
    FCancellation: TGpCancellation;
    FDelayMs: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(const ACancellation: TGpCancellation; const ADelayMs: Integer);
  end;

constructor TCancelAfterDelay.Create(const ACancellation: TGpCancellation;
  const ADelayMs: Integer);
begin
  inherited Create(True);
  FCancellation := ACancellation;
  FDelayMs := ADelayMs;
end;

procedure TCancelAfterDelay.Execute;
begin
  Sleep(FDelayMs);
  FCancellation.Cancel;
end;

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

procedure CheckContains(const AText, AFragment, Name: string);
begin
  if Pos(AFragment, AText) = 0 then
  begin
    Writeln('FAIL ', Name, ' missing "', AFragment, '" in "', AText, '"');
    Halt(1);
  end;
end;

function BodyText(const AResponse: TGpResponse): string;
begin
  Result := '';
  TGpTextEncoding.Utf8.TryDecode(AResponse.Body, Result);
end;

function TrimTrailingSlash(const S: string): string;
begin
  Result := S;
  while (Result <> '') and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
end;

procedure CheckError(const AResult: TGpResult<TGpResponse, TGpNetError>;
  const ACode: Integer; const Name: string);
begin
  Check(not AResult.IsOk, Name + ' returns error');
  CheckInt(AResult.Error.Code, ACode, Name + ' error code');
end;

procedure AcceptAnyServerCertificate(const Sender: TObject;
  const ARequest: TURLRequest; const Certificate: TCertificate; var Accepted: Boolean);
begin
  { Local verification server uses a generated test certificate. }
  Accepted := True;
end;

procedure RunLiveSuite(const ABaseUrlRaw, AName: string);
var
  BaseUrl: string;
  Client: TGpHttpClient;
  SinkObj: TGpHttpSinkHttpClient;
  Sink: IGpHttpSink;
  R: TGpResult<TGpResponse, TGpNetError>;
  Req: TGpRequest;
  Url: TGpUrl;
  Resp: TGpResponse;
  OtherUrl: TGpUrl;
  Cancel: TGpCancellation;
  CancelThread: TThread;
  StreamText: string;
  StreamChunks: Integer;
begin
  BaseUrl := TrimTrailingSlash(ABaseUrlRaw);
  SinkObj := TGpHttpSinkHttpClient.Create;
  { Local verification server uses a generated test certificate. }
  SinkObj.ValidateServerCertificateCallback := AcceptAnyServerCertificate;
  Sink := SinkObj;
  Client := TGpHttpClient.Create(Sink);
  try
    { GET + response headers. }
    R := Client.Get(BaseUrl + '/hello');
    Check(R.IsOk, AName + ' GET /hello ok');
    if R.IsOk then
    begin
      Resp := R.Value;
      CheckInt(Resp.StatusCode, 200, AName + ' GET /hello status');
      CheckStr(BodyText(Resp), 'Hello HTTP', AName + ' GET /hello body');
      CheckStr(Resp.Headers.Get('X-GeckoPas-Test'), 'yes', AName + ' custom response header');
      CheckContains(Resp.Headers.Get('Content-Type'), 'text/plain', AName + ' content type');
      CheckStr(Resp.Url.Serialize, BaseUrl + '/hello', AName + ' response URL');
    end
    else
      Writeln('  ', R.Error.Code, ': ', R.Error.Message);

    { Redirect following + relative Location resolution. }
    R := Client.Get(BaseUrl + '/redirect');
    Check(R.IsOk, AName + ' redirect ok');
    if R.IsOk then
    begin
      CheckInt(R.Value.StatusCode, 200, AName + ' redirect status');
      CheckStr(BodyText(R.Value), 'Hello HTTP', AName + ' redirect body');
      CheckStr(R.Value.Url.Serialize, BaseUrl + '/hello', AName + ' redirect final URL');
    end
    else
      Writeln('  ', R.Error.Code, ': ', R.Error.Message);

    Client.MaxRedirects := 1;
    R := Client.Get(BaseUrl + '/redirect');
    Check(R.IsOk, AName + ' MaxRedirects=1 ok');
    Client.MaxRedirects := CDefaultMaxRedirects;

    { Streaming send against the real transport: chunks concatenate to
      the full body and the returned response is fully populated. }
    Check(TGpUrl.TryParse(BaseUrl + '/stream', Url), AName + ' stream URL parses');
    Req := TGpRequest.GetUrl(Url);
    StreamText := '';
    StreamChunks := 0;
    R := Client.SendStreaming(Req,
      procedure(const AChunk: TBytes)
      begin
        Inc(StreamChunks);
        StreamText := StreamText + TEncoding.UTF8.GetString(AChunk);
      end);
    Check(R.IsOk, AName + ' streaming ok');
    if R.IsOk then
    begin
      CheckStr(StreamText, 'part1-part2-part3', AName + ' streamed body');
      CheckStr(BodyText(R.Value), 'part1-part2-part3', AName + ' streaming response body');
      Check(StreamChunks >= 1, AName + ' streaming chunks delivered');
    end
    else
      Writeln('  ', R.Error.Code, ': ', R.Error.Message);

    { Request method, headers, body. }
    Check(TGpUrl.TryParse(BaseUrl + '/echo', Url), AName + ' POST URL parses');
    Req := TGpRequest.GetUrl(Url);
    Req.Method := hmPost;
    Req.Body := TEncoding.UTF8.GetBytes('payload');
    Req.Headers.Add('Content-Type', 'text/plain');
    Req.Headers.Add('X-GeckoPas-Test', 'feature');
    R := Client.Send(Req);
    Check(R.IsOk, AName + ' POST /echo ok');
    if R.IsOk then
    begin
      CheckContains(BodyText(R.Value), '"method": "POST"', AName + ' POST method');
      CheckContains(BodyText(R.Value), '"body": "payload"', AName + ' POST body');
      CheckContains(BodyText(R.Value), '"x-geckopas-test": "feature"', AName + ' POST custom header');
      CheckContains(BodyText(R.Value), '"content-type": "text/plain"', AName + ' POST content type');
      CheckContains(BodyText(R.Value), '"content-length": "7"', AName + ' POST content length');
    end
    else
      Writeln('  ', R.Error.Code, ': ', R.Error.Message);

    { 303 redirect switches POST to GET and drops body. }
    Check(TGpUrl.TryParse(BaseUrl + '/redirect-post', Url), AName + ' redirect-post URL parses');
    Req := TGpRequest.GetUrl(Url);
    Req.Method := hmPost;
    Req.Body := TEncoding.UTF8.GetBytes('discard-me');
    R := Client.Send(Req);
    Check(R.IsOk, AName + ' 303 ok');
    if R.IsOk then
    begin
      CheckContains(BodyText(R.Value), '"method": "GET"', AName + ' 303 method');
      CheckContains(BodyText(R.Value), '"body": ""', AName + ' 303 body dropped');
      CheckStr(R.Value.Url.Serialize, BaseUrl + '/echo', AName + ' 303 final URL');
    end
    else
      Writeln('  ', R.Error.Code, ': ', R.Error.Message);

    { Per-request timeout. }
    Check(TGpUrl.TryParse(BaseUrl + '/slow', Url), AName + ' slow URL parses');
    Req := TGpRequest.GetUrl(Url);
    Req.TimeoutMs := 500;
    R := Client.Send(Req);
    CheckError(R, GpNetTimeout, AName + ' timeout');

    { In-flight cancellation. }
    Cancel := TGpCancellation.Create;
    try
      Check(TGpUrl.TryParse(BaseUrl + '/slow', Url), AName + ' cancel URL parses');
      Req := TGpRequest.GetUrl(Url);
      Req.Cancellation := Cancel;
      CancelThread := TCancelAfterDelay.Create(Cancel, 200);
      CancelThread.Start;
      try
        R := Client.Send(Req);
      finally
        CancelThread.WaitFor;
        CancelThread.Free;
      end;
      CheckError(R, GpNetCancelled, AName + ' cancellation');
    finally
      Cancel.Free;
    end;

    { Cookie capture + resend. }
    R := Client.Get(BaseUrl + '/set-cookie');
    Check(R.IsOk, AName + ' set-cookie ok');
    Check(Client.CookieJar.Count >= 1, AName + ' set-cookie stored');
    Check(TGpUrl.TryParse('http://other.example/', OtherUrl), AName + ' other URL parses');
    Check(Client.CookieJar.Get(OtherUrl) = '', AName + ' unrelated no cookie');
    R := Client.Get(BaseUrl + '/echo-cookie');
    Check(R.IsOk, AName + ' echo-cookie ok');
    if R.IsOk then
      CheckContains(BodyText(R.Value), 'session=abc123', AName + ' cookie sent');
  finally
    Client.Free;
    Sink := nil;
  end;
end;

var
  HttpUrl: string;
  HttpsUrl: string;
begin
  ReportMemoryLeaksOnShutdown := True;

  HttpUrl := GetEnvironmentVariable('GPNET_TEST_HTTP_URL');
  HttpsUrl := GetEnvironmentVariable('GPNET_TEST_HTTPS_URL');
  if (HttpUrl = '') and (HttpsUrl = '') then
  begin
    Writeln('GpNetLiveTests: skipped (set GPNET_TEST_HTTP_URL / GPNET_TEST_HTTPS_URL)');
    Halt(0);
  end;

  if HttpUrl <> '' then
    RunLiveSuite(HttpUrl, 'http');
  if HttpsUrl <> '' then
    RunLiveSuite(HttpsUrl, 'https');

  Writeln('GpNetLiveTests: all checks passed');
end.
