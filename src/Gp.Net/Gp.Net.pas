{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Net - Delphi-native HTTP client (step 19).
// Schemes: data:, file:, http:, https:. http:/https: are delegated to a
// pluggable IGpHttpSink (default: Gp.Net.Sink.HttpClient, System.Net.HttpClient).
// Not Gecko netwerk.

unit Gp.Net;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.SyncObjs,
  Gp.Base, Gp.Url;

const
  GpNetUnitVersion = 1;

  { Net error codes. }
  GpNetOk = 0;
  GpNetError = 1;
  GpNetInvalidUrl = 2;
  GpNetUnsupportedScheme = 3;
  GpNetConnectionFailed = 4;
  GpNetTimeout = 5;
  GpNetCancelled = 6;
  GpNetTooManyRedirects = 7;
  GpNetProtocolError = 8;

  { Default maximum number of followed redirects. }
  CDefaultMaxRedirects = 10;

type
  TGpNetError = record
    Code: Integer;
    Message: string;
    class function Create(const ACode: Integer; const AMessage: string): TGpNetError; static; inline;
  end;

  TGpHttpMethod = (hmGet, hmHead, hmPost, hmPut, hmDelete, hmOptions, hmPatch);

  TGpHeader = record
    Name: string;
    Value: string;
  end;

  { Case-insensitive header collection. Repeated names are allowed (Set-Cookie).
    Header names are ASCII per HTTP spec; lookup is ASCII case-insensitive. }
  TGpHeaders = record
  strict private
    FItems: TArray<TGpHeader>;
    function IndexOfName(const AName: string): Integer;
  public
    { Adds a header; does not deduplicate. }
    procedure Add(const AName, AValue: string);
    { First value for AName (case-insensitive), or '' when absent. }
    function Get(const AName: string): string; overload;
    function Get(const AName: string; out AValue: string): Boolean; overload;
    { All values for AName (case-insensitive). }
    function GetAll(const AName: string): TArray<string>;
    function Has(const AName: string): Boolean;
    function Count: Integer;
    function Items(const AIndex: Integer): TGpHeader;
    procedure Clear;
  end;

  { HTTP request value type. Headers/Body arrays are shared on copy; treat the
    request as immutable after construction. Cancellation is not owned. }
  TGpRequest = record
  public
    Method: TGpHttpMethod;
    Url: TGpUrl;
    Headers: TGpHeaders;
    Body: TBytes;
    TimeoutMs: Integer;    // 0 = sink default
    Cancellation: TGpCancellation;  // not owned; caller keeps it alive during Send
    CorsOrigin: string; // empty for ordinary requests; serialized origin for font fetches
    OmitCookies: Boolean;
    class function Get(const AUrl: string): TGpRequest; static; inline;
    class function GetUrl(const AUrl: TGpUrl): TGpRequest; static; inline;
  end;

  { HTTP response value type. }
  TGpResponse = record
  public
    StatusCode: Integer;
    StatusText: string;
    Url: TGpUrl;          // final URL after redirects
    Headers: TGpHeaders;
    Body: TBytes;
    function IsSuccess: Boolean; inline;
  end;

  TGpCookie = record
    Name: string;
    Value: string;
    Domain: string;
    Path: string;
    Expires: TDateTime;   // 0 = session cookie
    HttpOnly: Boolean;
    Secure: Boolean;
  end;

  { Cookie store; thread-safe (internal lock), shared by Gp.Loader. }
  TGpCookieJar = class
  strict private
    FCookies: TArray<TGpCookie>;
    FLock: TCriticalSection;
    function MatchesDomain(const ACookieDomain, AUrlHost: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const ACookie: TGpCookie);
    { Cookie header value for AUrl (name=value pairs, no attributes). }
    function Get(const AUrl: TGpUrl): string;
    function Count: Integer;
    procedure Clear;
  end;

  TGpCacheEntry = record
    Response: TGpResponse;
    Expires: TDateTime;
  end;

  { In-memory HTTP cache; thread-safe (internal lock), shared by Gp.Loader.
    GET responses only (enforced by TGpHttpClient). }
  TGpCache = class
  strict private
    FEntries: TArray<TGpCacheEntry>;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    function Get(const AUrl: TGpUrl): TGpOption<TGpResponse>;
    procedure Put(const AUrl: TGpUrl; const AResponse: TGpResponse; const AExpires: TDateTime);
    function Count: Integer;
    procedure Clear;
  end;

  { Pluggable HTTP transport sink. The client holds the sink by interface
    lifetime; the default sink is TGpHttpSinkHttpClient (Gp.Net.Sink.HttpClient). }
  IGpHttpSink = interface
    ['{C4F7A1B2-3D4E-5F6A-7B8C-9D0E1F2A3B4C}']
    function Send(const ARequest: TGpRequest; const ACancellation: TGpCancellation)
      : TGpResult<TGpResponse, TGpNetError>;
  end;

  { Body chunk delivery for streaming sends. }
  TGpNetChunkProc = reference to procedure(const AChunk: TBytes);

  { Optional streaming transport. SendStreaming invokes AOnChunk with body
    chunks in order as received and returns the response with an empty Body
    (the body is conveyed by the callback). Redirect responses must drain
    their body WITHOUT invoking AOnChunk. Sinks that do not implement this
    interface are used whole-response by TGpHttpClient.SendStreaming. }
  IGpHttpStreamSink = interface
    ['{7E3A9C1D-4B2F-4A6E-9C5D-1F8E2B6A3D70}']
    function SendStreaming(const ARequest: TGpRequest; const ACancellation: TGpCancellation;
      const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
  end;

  { Cookie accept policy: return False to reject a parsed Set-Cookie. }
  TGpCookieAcceptProc = reference to function(const ACookie: TGpCookie;
    const AUrl: TGpUrl): Boolean;

  { HTTP client: scheme dispatch (data:, file:, http:, https:), redirect
    following, timeout, cancellation, cookies, cache. Not Gecko netwerk. }
  TGpHttpClient = class
  strict private
    FSink: IGpHttpSink;
    FCookieJar: TGpCookieJar;
    FCache: TGpCache;
    FOwnsCookieJar: Boolean;
    FOwnsCache: Boolean;
    FMaxRedirects: Integer;
    FCookieAcceptProc: TGpCookieAcceptProc;
    function SendCore(const ARequest: TGpRequest; const AOnChunk: TGpNetChunkProc)
      : TGpResult<TGpResponse, TGpNetError>;
    function SendHttp(const ARequest: TGpRequest; const AOnChunk: TGpNetChunkProc)
      : TGpResult<TGpResponse, TGpNetError>;
    function SendData(const AUrl: TGpUrl; const AOnChunk: TGpNetChunkProc)
      : TGpResult<TGpResponse, TGpNetError>;
    function SendFile(const AUrl: TGpUrl; const ACancellation: TGpCancellation;
      const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
    procedure StoreSetCookies(const AResponse: TGpResponse);
  public
    constructor Create(const ASink: IGpHttpSink); overload;
    { Borrowed cookie jar/cache (not owned or freed by the client; nil
      creates an owned instance). Lets Gp.Loader share one jar/cache
      across loads and parallel workers. }
    constructor Create(const ASink: IGpHttpSink; const ACookieJar: TGpCookieJar;
      const ACache: TGpCache); overload;
    destructor Destroy; override;
    property CookieJar: TGpCookieJar read FCookieJar;
    property Cache: TGpCache read FCache;
    property MaxRedirects: Integer read FMaxRedirects write FMaxRedirects;
    { Optional cookie accept policy (nil = accept all). Must not raise. }
    property CookieAcceptProc: TGpCookieAcceptProc read FCookieAcceptProc write FCookieAcceptProc;
    function Send(const ARequest: TGpRequest): TGpResult<TGpResponse, TGpNetError>;
    { Like Send, but AOnChunk (if assigned) receives the final response
      body in chunks as they are obtained (redirect hop bodies are not
      delivered). The returned response Body is still fully populated. }
    function SendStreaming(const ARequest: TGpRequest; const AOnChunk: TGpNetChunkProc)
      : TGpResult<TGpResponse, TGpNetError>;
    function Get(const AUrl: string): TGpResult<TGpResponse, TGpNetError>; overload;
    function GetUrl(const AUrl: TGpUrl): TGpResult<TGpResponse, TGpNetError>; overload;
  end;

implementation

uses
  System.DateUtils, System.IOUtils, Winapi.Windows,
  Gp.TextEncoding;

{ TGpNetError }

class function TGpNetError.Create(const ACode: Integer;
  const AMessage: string): TGpNetError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
end;

{ helpers }

function LowerAscii(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

function MonthFromName(const S: string): Integer;
const
  CMonthNames: array[1..12] of string = (
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to 12 do
    if SameText(CMonthNames[I], S) then
      Exit(I);
end;

function TryParseHttpDate(const S: string; out ADate: TDateTime): Boolean;
var
  Cleaned: string;
  Parts: TArray<string>;
  TimeParts: TArray<string>;
  Day, Month, Year, Hour, Minute, Second: Integer;
  UtcDate: TDateTime;
begin
  Result := False;
  Cleaned := StringReplace(S, ',', ' ', [rfReplaceAll]);
  Cleaned := StringReplace(Cleaned, '-', ' ', [rfReplaceAll]);
  Parts := Cleaned.Split([' '], TStringSplitOptions.ExcludeEmpty);
  if Length(Parts) < 5 then
    Exit;
  if not TryStrToInt(Parts[1], Day) then
    Exit;
  Month := MonthFromName(Parts[2]);
  if Month = 0 then
    Exit;
  if not TryStrToInt(Parts[3], Year) then
    Exit;
  if Length(Parts[3]) = 2 then
  begin
    if Year <= 68 then
      Year := Year + 2000
    else
      Year := Year + 1900;
  end;
  TimeParts := Parts[4].Split([':']);
  if Length(TimeParts) < 3 then
    Exit;
  if not TryStrToInt(TimeParts[0], Hour) then
    Exit;
  if not TryStrToInt(TimeParts[1], Minute) then
    Exit;
  if not TryStrToInt(TimeParts[2], Second) then
    Exit;
  if not TryEncodeDateTime(Year, Month, Day, Hour, Minute, Second, 0, UtcDate) then
    Exit;
  ADate := TTimeZone.Local.ToLocalTime(UtcDate);
  Result := True;
end;

{ TGpHeaders }

function TGpHeaders.IndexOfName(const AName: string): Integer;
var
  LName: string;
  I: Integer;
  H: TGpHeader;
begin
  Result := -1;
  LName := LowerAscii(AName);
  for I := 0 to Length(FItems) - 1 do
  begin
    H := FItems[I];
    if LowerAscii(H.Name) = LName then
      Exit(I);
  end;
end;

procedure TGpHeaders.Add(const AName, AValue: string);
begin
  SetLength(FItems, Length(FItems) + 1);
  FItems[High(FItems)].Name := AName;
  FItems[High(FItems)].Value := AValue;
end;

function TGpHeaders.Get(const AName: string): string;
var
  Dummy: string;
begin
  if Get(AName, Dummy) then
    Result := Dummy
  else
    Result := '';
end;

function TGpHeaders.Get(const AName: string; out AValue: string): Boolean;
var
  Idx: Integer;
begin
  Idx := IndexOfName(AName);
  if Idx < 0 then
    Exit(False);
  AValue := FItems[Idx].Value;
  Result := True;
end;

function TGpHeaders.GetAll(const AName: string): TArray<string>;
var
  LName: string;
  I: Integer;
  H: TGpHeader;
  N: Integer;
begin
  Result := nil;
  N := 0;
  LName := LowerAscii(AName);
  for I := 0 to Length(FItems) - 1 do
  begin
    H := FItems[I];
    if LowerAscii(H.Name) = LName then
    begin
      SetLength(Result, N + 1);
      Result[N] := H.Value;
      Inc(N);
    end;
  end;
end;

function TGpHeaders.Has(const AName: string): Boolean;
begin
  Result := IndexOfName(AName) >= 0;
end;

function TGpHeaders.Count: Integer;
begin
  Result := Length(FItems);
end;

function TGpHeaders.Items(const AIndex: Integer): TGpHeader;
begin
  Result := FItems[AIndex];
end;

procedure TGpHeaders.Clear;
begin
  FItems := nil;
end;

{ TGpRequest }

class function TGpRequest.Get(const AUrl: string): TGpRequest;
var
  Url: TGpUrl;
begin
  Result := Default(TGpRequest);
  Result.Method := hmGet;
  Result.Headers := Default(TGpHeaders);
  if TGpUrl.TryParse(AUrl, Url) then
    Result.Url := Url;
end;

class function TGpRequest.GetUrl(const AUrl: TGpUrl): TGpRequest;
begin
  Result := Default(TGpRequest);
  Result.Method := hmGet;
  Result.Url := AUrl;
  Result.Headers := Default(TGpHeaders);
end;

{ TGpResponse }

function TGpResponse.IsSuccess: Boolean;
begin
  Result := (StatusCode >= 200) and (StatusCode < 300);
end;

{ TGpCookieJar }

constructor TGpCookieJar.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpCookieJar.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TGpCookieJar.MatchesDomain(const ACookieDomain, AUrlHost: string): Boolean;
var
  CDomain: string;
  LHost: string;
  PrefixLen: Integer;
begin
  CDomain := ACookieDomain;
  LHost := LowerAscii(AUrlHost);
  if CDomain = '' then
    Exit(CDomain = LHost);
  { Drop a leading '.' from the cookie domain. }
  if (Length(CDomain) > 0) and (CDomain[1] = '.') then
    CDomain := Copy(CDomain, 2, Length(CDomain) - 1);
  CDomain := LowerAscii(CDomain);
  if LHost = CDomain then
    Exit(True);
  { URL host must be longer than cookie domain for a suffix match. }
  if Length(LHost) <= Length(CDomain) then
    Exit(False);
  PrefixLen := Length(LHost) - Length(CDomain);
  Result := (PrefixLen > 0) and (LHost[PrefixLen] = '.') and
    (Copy(LHost, PrefixLen + 1, Length(CDomain)) = CDomain);
end;

procedure TGpCookieJar.Add(const ACookie: TGpCookie);
var
  I: Integer;
  SameCookie: Boolean;
begin
  FLock.Acquire;
  try
    for I := 0 to Length(FCookies) - 1 do
    begin
      SameCookie :=
        (FCookies[I].Name = ACookie.Name) and
        (LowerAscii(FCookies[I].Domain) = LowerAscii(ACookie.Domain)) and
        (FCookies[I].Path = ACookie.Path);
      if SameCookie then
      begin
        FCookies[I] := ACookie;
        Exit;
      end;
    end;
    SetLength(FCookies, Length(FCookies) + 1);
    FCookies[High(FCookies)] := ACookie;
  finally
    FLock.Release;
  end;
end;

function TGpCookieJar.Get(const AUrl: TGpUrl): string;
var
  C: TGpCookie;
  ANow: TDateTime;
  N: Integer;
begin
  Result := '';
  N := 0;
  ANow := Now;
  FLock.Acquire;
  try
    for C in FCookies do
    begin
      if C.Expires <> 0 then
      begin
        if C.Expires < ANow then
          Continue;
      end;
      if C.Secure and not AUrl.IsHttps then
        Continue;
      if not MatchesDomain(C.Domain, AUrl.HostName) then
        Continue;
      { Path match: cookie path is a prefix of the URL path. }
      if (C.Path <> '') then
      begin
        if (Length(AUrl.Path) < Length(C.Path)) or
           (Copy(AUrl.Path, 1, Length(C.Path)) <> C.Path) then
          Continue;
      end;
      if N > 0 then
        Result := Result + '; ';
      Result := Result + C.Name + '=' + C.Value;
      Inc(N);
    end;
  finally
    FLock.Release;
  end;
end;

function TGpCookieJar.Count: Integer;
begin
  FLock.Acquire;
  try
    Result := Length(FCookies);
  finally
    FLock.Release;
  end;
end;

procedure TGpCookieJar.Clear;
begin
  FLock.Acquire;
  try
    FCookies := nil;
  finally
    FLock.Release;
  end;
end;

{ TGpCache }

constructor TGpCache.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpCache.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TGpCache.Get(const AUrl: TGpUrl): TGpOption<TGpResponse>;
var
  E: TGpCacheEntry;
  ANow: TDateTime;
begin
  Result := TGpOption<TGpResponse>.None;
  ANow := Now;
  FLock.Acquire;
  try
    for E in FEntries do
    begin
      if LowerAscii(E.Response.Url.Serialize) <> LowerAscii(AUrl.Serialize) then
        Continue;
      if (E.Expires <> 0) and (E.Expires < ANow) then
        Continue;
      Exit(TGpOption<TGpResponse>.Some(E.Response));
    end;
  finally
    FLock.Release;
  end;
end;

procedure TGpCache.Put(const AUrl: TGpUrl; const AResponse: TGpResponse;
  const AExpires: TDateTime);
var
  E: TGpCacheEntry;
begin
  E := Default(TGpCacheEntry);
  E.Response := AResponse;
  E.Response.Url := AUrl;  // key by the URL we were given
  E.Expires := AExpires;
  FLock.Acquire;
  try
    SetLength(FEntries, Length(FEntries) + 1);
    FEntries[High(FEntries)] := E;
  finally
    FLock.Release;
  end;
end;

function TGpCache.Count: Integer;
begin
  FLock.Acquire;
  try
    Result := Length(FEntries);
  finally
    FLock.Release;
  end;
end;

procedure TGpCache.Clear;
begin
  FLock.Acquire;
  try
    FEntries := nil;
  finally
    FLock.Release;
  end;
end;

{ TGpHttpClient }

constructor TGpHttpClient.Create(const ASink: IGpHttpSink);
begin
  inherited Create;
  if ASink = nil then
    raise Exception.Create('Sink must not be nil');
  FSink := ASink;
  FCookieJar := TGpCookieJar.Create;
  FOwnsCookieJar := True;
  FCache := TGpCache.Create;
  FOwnsCache := True;
  FMaxRedirects := CDefaultMaxRedirects;
end;

constructor TGpHttpClient.Create(const ASink: IGpHttpSink; const ACookieJar: TGpCookieJar;
  const ACache: TGpCache);
begin
  inherited Create;
  if ASink = nil then
    raise Exception.Create('Sink must not be nil');
  FSink := ASink;
  FCookieJar := ACookieJar;
  FOwnsCookieJar := ACookieJar = nil;
  if FCookieJar = nil then
    FCookieJar := TGpCookieJar.Create;
  FCache := ACache;
  FOwnsCache := ACache = nil;
  if FCache = nil then
    FCache := TGpCache.Create;
  FMaxRedirects := CDefaultMaxRedirects;
end;

destructor TGpHttpClient.Destroy;
begin
  if FOwnsCookieJar then
    FCookieJar.Free;
  if FOwnsCache then
    FCache.Free;
  inherited;
end;

{ Cache expiry for a GET 200 response: Cache-Control max-age wins over
  Expires; no-store/no-cache/private suppress caching. }
function CacheExpiryFor(const AResponse: TGpResponse; out AExpires: TDateTime): Boolean;
var
  CC, Token, ExpHeader: string;
  AgeText: string;
  Age: Int64;
  Exp: TDateTime;
begin
  Result := False;
  AExpires := 0;
  CC := LowerAscii(AResponse.Headers.Get('Cache-Control'));
  if CC <> '' then
  begin
    if (Pos('no-store', CC) > 0) or (Pos('no-cache', CC) > 0) or (Pos('private', CC) > 0) then
      Exit;
    for var Part in CC.Split([',']) do
    begin
      Token := Trim(Part);
      if Token.StartsWith('max-age=') then
      begin
        AgeText := Trim(Copy(Token, Length('max-age=') + 1, MaxInt));
        if TryStrToInt64(AgeText, Age) then
        begin
          if Age <= 0 then
            Exit;
          AExpires := Now + (Age / 86400);
          Exit(True);
        end;
      end;
    end;
  end;
  ExpHeader := Trim(AResponse.Headers.Get('Expires'));
  if ExpHeader <> '' then
  begin
    if ExpHeader.EndsWith(' GMT') then
      ExpHeader := Copy(ExpHeader, 1, Length(ExpHeader) - 4);
    var FS: TFormatSettings;
    FS := TFormatSettings.Create('en-US');
    if TryStrToDateTime(ExpHeader, Exp, FS) then
    begin
      { Expires is GMT; convert to local for comparison with Now. }
      var ST, LocalST: TSystemTime;
      DateTimeToSystemTime(Exp, ST);
      if SystemTimeToTzSpecificLocalTime(nil, ST, LocalST) then
        AExpires := SystemTimeToDateTime(LocalST)
      else
        AExpires := Exp;
      if AExpires > Now then
        Exit(True);
    end;
  end;
end;

function IsRedirectStatus(const AStatusCode: Integer): Boolean; inline;
begin
  Result := (AStatusCode = 301) or (AStatusCode = 302) or (AStatusCode = 303) or
    (AStatusCode = 307) or (AStatusCode = 308);
end;

procedure DeliverSlices(const ABody: TBytes; const AOnChunk: TGpNetChunkProc);
var
  Offset, N: Integer;
begin
  if not Assigned(AOnChunk) then
    Exit;
  Offset := 0;
  while Offset < Length(ABody) do
  begin
    N := Length(ABody) - Offset;
    if N > 65536 then
      N := 65536;
    AOnChunk(Copy(ABody, Offset, N));
    Inc(Offset, N);
  end;
end;

function TGpHttpClient.SendCore(const ARequest: TGpRequest;
  const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
var
  Url: TGpUrl;
  Redirects: Integer;
  Method: TGpHttpMethod;
  Body: TBytes;
  Headers: TGpHeaders;
  Cancellation: TGpCancellation;
  Resp: TGpResult<TGpResponse, TGpNetError>;
  StatusCode: Integer;
  Location: string;
  NewUrl: TGpUrl;
  Req: TGpRequest;
  IsRedirect: Boolean;
  CorsOrigin: string;
  CorsTainted: Boolean;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  if not ARequest.Url.IsValid then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetInvalidUrl, 'Invalid request URL: ' + ARequest.Url.Serialize)));

  Url := ARequest.Url;
  Method := ARequest.Method;
  Body := Copy(ARequest.Body, 0, Length(ARequest.Body));
  Headers := ARequest.Headers;
  Cancellation := ARequest.Cancellation;
  Redirects := 0;
  CorsOrigin := ARequest.CorsOrigin;
  CorsTainted := False;

  while True do
  begin
    { Cancellation checked before every attempt. }
    if (Cancellation <> nil) and Cancellation.IsCancelled then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetCancelled, 'Request cancelled')));

    Req := Default(TGpRequest);
    Req.Method := Method;
    Req.Url := Url;
    Req.Headers := Headers;
    Req.Body := Body;
    Req.TimeoutMs := ARequest.TimeoutMs;
    Req.Cancellation := Cancellation;
    Req.OmitCookies := ARequest.OmitCookies;
    if (CorsOrigin <> '') and not Url.IsData then
    begin
      if not (Url.IsHttp or Url.IsHttps) then
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetUnsupportedScheme, 'Disallowed font redirect')));
      CorsTainted := CorsTainted or (Url.Origin.Serialize <> CorsOrigin);
      Req.OmitCookies := CorsTainted;
      Req.Headers.Add('Origin', CorsOrigin);
      Req.Headers.Add('Cache-Control', 'no-store');
    end;

    if Url.IsData then
      Resp := SendData(Url, AOnChunk)
    else if Url.IsFile then
      Resp := SendFile(Url, Cancellation, AOnChunk)
    else if Url.IsHttp or Url.IsHttps then
      Resp := SendHttp(Req, AOnChunk)
    else
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetUnsupportedScheme,
          'Unsupported scheme: ' + Url.Scheme)));

    if not Resp.IsOk then
      Exit(Resp);
    if CorsTainted then
    begin
      var Allowed := Resp.Value.Headers.GetAll('Access-Control-Allow-Origin');
      if (Length(Allowed) <> 1) or
        ((Trim(Allowed[0]) <> '*') and (Trim(Allowed[0]) <> CorsOrigin)) then
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetConnectionFailed, 'Font response blocked by CORS')));
    end;
    if (Cancellation <> nil) and Cancellation.IsCancelled then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetCancelled, 'Request cancelled')));

    StatusCode := Resp.Value.StatusCode;

    { Follow redirects. }
    IsRedirect := IsRedirectStatus(StatusCode);
    if IsRedirect then
    begin
      Location := Resp.Value.Headers.Get('Location');
      if Location = '' then
        Break;  // redirect without Location; return the 3xx response
      if not TGpUrl.TryResolve(Url, Location, NewUrl) then
        Break;
      if not NewUrl.IsValid then
        Break;
      if CorsOrigin <> '' then
      begin
        if not (NewUrl.IsHttp or NewUrl.IsHttps) or (NewUrl.UserInfo <> '') then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(
            TGpNetError.Create(GpNetUnsupportedScheme, 'Disallowed font redirect')));
        if CorsTainted and (Url.Origin.Serialize <> NewUrl.Origin.Serialize) then
          CorsOrigin := 'null';
      end;
      if Redirects >= FMaxRedirects then
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetTooManyRedirects, 'Too many redirects')));
      { 303 (and 301/302 from POST historically) switch to GET without body;
        307/308 keep method and body. }
      if (StatusCode = 303) or
         (((StatusCode = 301) or (StatusCode = 302)) and (Method = hmPost)) then
      begin
        Method := hmGet;
        Body := nil;
      end;
      Url := NewUrl;
      Inc(Redirects);
      Continue;
    end;

    Break;
  end;

  Result := Resp;
end;

function TGpHttpClient.Send(const ARequest: TGpRequest): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := SendCore(ARequest, nil);
end;

function TGpHttpClient.SendStreaming(const ARequest: TGpRequest;
  const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := SendCore(ARequest, AOnChunk);
end;

function TGpHttpClient.Get(const AUrl: string): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := Send(TGpRequest.Get(AUrl));
end;

function TGpHttpClient.GetUrl(const AUrl: TGpUrl): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := Send(TGpRequest.GetUrl(AUrl));
end;

{ ---------- scheme: data: ---------- }

function TGpHttpClient.SendData(const AUrl: TGpUrl; const AOnChunk: TGpNetChunkProc)
  : TGpResult<TGpResponse, TGpNetError>;
var
  MimeType: string;
  Data: TBytes;
  IsBase64: Boolean;
  Reply: TGpResponse;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  if not AUrl.TryDecodeData(MimeType, Data, IsBase64) then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetProtocolError, 'Failed to decode data: URL')));
  Reply := Default(TGpResponse);
  Reply.StatusCode := 200;
  Reply.StatusText := 'OK';
  Reply.Url := AUrl;
  Reply.Headers := Default(TGpHeaders);
  Reply.Headers.Add('Content-Type', MimeType);
  Reply.Headers.Add('Content-Length', IntToStr(Length(Data)));
  Reply.Body := Copy(Data, 0, Length(Data));
  DeliverSlices(Reply.Body, AOnChunk);
  Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
end;

{ ---------- scheme: file: ---------- }

function TGpHttpClient.SendFile(const AUrl: TGpUrl; const ACancellation: TGpCancellation;
  const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
var
  Path: string;
  Reply: TGpResponse;
  Stream: TFileStream;
  Buffer, Body: TBytes;
  N, Total: Integer;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  Path := AUrl.FilePath;
  if Path = '' then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetInvalidUrl, 'file: URL has no path')));

  try
    if not TFile.Exists(Path) then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetConnectionFailed, 'file not found: ' + Path)));

    Reply := Default(TGpResponse);
    Reply.StatusCode := 200;
    Reply.StatusText := 'OK';
    Reply.Url := AUrl;
    Reply.Headers := Default(TGpHeaders);
    if Assigned(AOnChunk) then
    begin
      Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
      try
        SetLength(Buffer, 65536);
        if Stream.Size > 0 then
          SetLength(Body, Integer(Stream.Size));
        Total := 0;
        while True do
        begin
          if (ACancellation <> nil) and ACancellation.IsCancelled then
            Exit(TGpResult<TGpResponse, TGpNetError>.Err(
              TGpNetError.Create(GpNetCancelled, 'Request cancelled')));
          N := Stream.Read(Buffer[0], Length(Buffer));
          if N = 0 then
            Break;
          if Total + N > Length(Body) then
            SetLength(Body, Total + N);
          Move(Buffer[0], Body[Total], N);
          Inc(Total, N);
          AOnChunk(Copy(Buffer, 0, N));
        end;
        SetLength(Body, Total);
      finally
        Stream.Free;
      end;
      Reply.Body := Body;
    end
    else
      Reply.Body := TFile.ReadAllBytes(Path);
    Reply.Headers.Add('Content-Length', IntToStr(Length(Reply.Body)));
    Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
  except
    on E: Exception do
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetConnectionFailed, E.Message)));
  end;
end;

{ ---------- scheme: http:/https: (via sink) ---------- }

function TGpHttpClient.SendHttp(const ARequest: TGpRequest; const AOnChunk: TGpNetChunkProc)
  : TGpResult<TGpResponse, TGpNetError>;
var
  Req: TGpRequest;
  Cached: TGpOption<TGpResponse>;
  Expires: TDateTime;
  ReqCC: string;
  StreamSink: IGpHttpStreamSink;
  Accum: TBytes;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  Req := ARequest;
  ReqCC := LowerAscii(Req.Headers.Get('Cache-Control'));
  { Cache lookup for GET (skipped for Authorization / no-store / no-cache). }
  if (Req.Method = hmGet) and (Req.Headers.Get('Authorization') = '') and
     (Pos('no-cache', ReqCC) = 0) and (Pos('no-store', ReqCC) = 0) then
  begin
    Cached := FCache.Get(Req.Url);
    if Cached.IsSome then
    begin
      DeliverSlices(Cached.Value.Body, AOnChunk);
      Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Cached.Value));
    end;
  end;
  { Attach cookies from the jar. }
  if not Req.OmitCookies and (FCookieJar.Get(Req.Url) <> '') then
    Req.Headers.Add('Cookie', FCookieJar.Get(Req.Url));

  if Assigned(AOnChunk) and Supports(FSink, IGpHttpStreamSink, StreamSink) then
  begin
    Accum := nil;
    try
      Result := StreamSink.SendStreaming(Req, ARequest.Cancellation,
        procedure(const AChunk: TBytes)
        var
          OldLen: Integer;
        begin
          OldLen := Length(Accum);
          SetLength(Accum, OldLen + Length(AChunk));
          if Length(AChunk) > 0 then
            Move(AChunk[0], Accum[OldLen], Length(AChunk));
          AOnChunk(AChunk);
        end);
    except
      on E: Exception do
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetConnectionFailed, E.Message)));
    end;
    if not Result.IsOk then
      Exit;
    var StreamedResp := Result.Value;
    StreamedResp.Body := Accum;
    Result := TGpResult<TGpResponse, TGpNetError>.Ok(StreamedResp);
  end
  else
  begin
    try
      Result := FSink.Send(Req, ARequest.Cancellation);
    except
      on E: Exception do
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetConnectionFailed, E.Message)));
    end;
    if not Result.IsOk then
      Exit;
    { Whole-response fallback: replay slices for non-redirect responses. }
    if Assigned(AOnChunk) and not IsRedirectStatus(Result.Value.StatusCode) then
      DeliverSlices(Result.Value.Body, AOnChunk);
  end;

  { Store Set-Cookie cookies from the response. }
  if not Req.OmitCookies then
    StoreSetCookies(Result.Value);
  { Cache only plain, variant-free GET 200 responses: no Authorization
    request, no Vary / Set-Cookie / no-store response, no no-store request. }
  if (Req.Method = hmGet) and (Result.Value.StatusCode = 200) and
     (Req.Headers.Get('Authorization') = '') and (Pos('no-store', ReqCC) = 0) and
     (Result.Value.Headers.Get('Vary') = '') and
     (Length(Result.Value.Headers.GetAll('Set-Cookie')) = 0) and
     CacheExpiryFor(Result.Value, Expires) then
    FCache.Put(Req.Url, Result.Value, Expires);
end;

procedure TGpHttpClient.StoreSetCookies(const AResponse: TGpResponse);
var
  Header: string;
  Parts: TArray<string>;
  FirstPart, AttrPart, AttrName, AttrValue: string;
  EqPos, I: Integer;
  Cookie: TGpCookie;
  MaxAge: Int64;
  HasMaxAge: Boolean;
  ExpiresText: string;
  RequestHost: string;
begin
  for Header in AResponse.Headers.GetAll('Set-Cookie') do
  begin
    Parts := Header.Split([';']);
    if Length(Parts) = 0 then
      Continue;
    FirstPart := Trim(Parts[0]);
    EqPos := Pos('=', FirstPart);
    if EqPos <= 0 then
      Continue;

    Cookie := Default(TGpCookie);
    Cookie.Name := Trim(Copy(FirstPart, 1, EqPos - 1));
    Cookie.Value := Trim(Copy(FirstPart, EqPos + 1, Length(FirstPart) - EqPos));
    if Cookie.Name = '' then
      Continue;

    RequestHost := AResponse.Url.HostName;
    Cookie.Domain := RequestHost;
    Cookie.Path := '/';
    Cookie.Expires := 0;
    Cookie.HttpOnly := False;
    Cookie.Secure := False;
    HasMaxAge := False;
    ExpiresText := '';

    for I := 1 to Length(Parts) - 1 do
    begin
      AttrPart := Trim(Parts[I]);
      AttrName := AttrPart;
      AttrValue := '';
      EqPos := Pos('=', AttrPart);
      if EqPos > 0 then
      begin
        AttrName := Trim(Copy(AttrPart, 1, EqPos - 1));
        AttrValue := Trim(Copy(AttrPart, EqPos + 1, Length(AttrPart) - EqPos));
      end;
      AttrName := LowerAscii(AttrName);

      if AttrName = 'domain' then
      begin
        if AttrValue <> '' then
        begin
          if AttrValue[1] = '.' then
            AttrValue := Copy(AttrValue, 2, Length(AttrValue) - 1);
          if AttrValue <> '' then
            Cookie.Domain := LowerAscii(AttrValue);
        end;
      end
      else if AttrName = 'path' then
      begin
        if (AttrValue <> '') and (AttrValue[1] = '/') then
          Cookie.Path := AttrValue;
      end
      else if AttrName = 'expires' then
        ExpiresText := AttrValue
      else if AttrName = 'max-age' then
      begin
        if TryStrToInt64(AttrValue, MaxAge) then
        begin
          HasMaxAge := True;
          if MaxAge <= 0 then
            Cookie.Expires := EncodeDate(2000, 1, 1)
          else
            Cookie.Expires := Now + (MaxAge / SecsPerDay);
        end;
      end
      else if AttrName = 'secure' then
        Cookie.Secure := True
      else if AttrName = 'httponly' then
        Cookie.HttpOnly := True;
    end;

    if (not HasMaxAge) and (ExpiresText <> '') then
      TryParseHttpDate(ExpiresText, Cookie.Expires);

    if Assigned(FCookieAcceptProc) and not FCookieAcceptProc(Cookie, AResponse.Url) then
      Continue;
    FCookieJar.Add(Cookie);
  end;
end;

end.
