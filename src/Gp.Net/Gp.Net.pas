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
    function SendHttp(const ARequest: TGpRequest): TGpResult<TGpResponse, TGpNetError>;
    function SendData(const AUrl: TGpUrl): TGpResult<TGpResponse, TGpNetError>;
    function SendFile(const AUrl: TGpUrl): TGpResult<TGpResponse, TGpNetError>;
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
    function Send(const ARequest: TGpRequest): TGpResult<TGpResponse, TGpNetError>;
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
  Result.Body := nil;
  Result.TimeoutMs := 0;
  Result.Cancellation := nil;
  if TGpUrl.TryParse(AUrl, Url) then
    Result.Url := Url;
end;

class function TGpRequest.GetUrl(const AUrl: TGpUrl): TGpRequest;
begin
  Result := Default(TGpRequest);
  Result.Method := hmGet;
  Result.Url := AUrl;
  Result.Headers := Default(TGpHeaders);
  Result.Body := nil;
  Result.TimeoutMs := 0;
  Result.Cancellation := nil;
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
  FCookies := nil;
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
  FEntries := nil;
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
  Parts: TArray<string>;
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

function TGpHttpClient.Send(const ARequest: TGpRequest): TGpResult<TGpResponse,
  TGpNetError>;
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

    if Url.IsData then
      Resp := SendData(Url)
    else if Url.IsFile then
      Resp := SendFile(Url)
    else if Url.IsHttp or Url.IsHttps then
      Resp := SendHttp(Req)
    else
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetUnsupportedScheme,
          'Unsupported scheme: ' + Url.Scheme)));

    if not Resp.IsOk then
      Exit(Resp);
    if (Cancellation <> nil) and Cancellation.IsCancelled then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetCancelled, 'Request cancelled')));

    StatusCode := Resp.Value.StatusCode;

    { Follow redirects. }
    IsRedirect :=
      (StatusCode = 301) or (StatusCode = 302) or (StatusCode = 303) or
      (StatusCode = 307) or (StatusCode = 308);
    if IsRedirect then
    begin
      Location := Resp.Value.Headers.Get('Location');
      if Location = '' then
        Break;  // redirect without Location; return the 3xx response
      if not TGpUrl.TryResolve(Url, Location, NewUrl) then
        Break;
      if not NewUrl.IsValid then
        Break;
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

function TGpHttpClient.Get(const AUrl: string): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := Send(TGpRequest.Get(AUrl));
end;

function TGpHttpClient.GetUrl(const AUrl: TGpUrl): TGpResult<TGpResponse, TGpNetError>;
begin
  Result := Send(TGpRequest.GetUrl(AUrl));
end;

{ ---------- scheme: data: ---------- }

function TGpHttpClient.SendData(const AUrl: TGpUrl): TGpResult<TGpResponse,
  TGpNetError>;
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
  Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
end;

{ ---------- scheme: file: ---------- }

function TGpHttpClient.SendFile(const AUrl: TGpUrl): TGpResult<TGpResponse,
  TGpNetError>;
var
  Path: string;
  Reply: TGpResponse;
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

function TGpHttpClient.SendHttp(const ARequest: TGpRequest): TGpResult<TGpResponse,
  TGpNetError>;
var
  Req: TGpRequest;
  Cached: TGpOption<TGpResponse>;
  Expires: TDateTime;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  Req := ARequest;
  { Cache lookup for GET (unless the request says no-cache). }
  if (Req.Method = hmGet) and
     (Pos('no-cache', LowerAscii(Req.Headers.Get('Cache-Control'))) = 0) then
  begin
    Cached := FCache.Get(Req.Url);
    if Cached.IsSome then
      Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Cached.Value));
  end;
  { Attach cookies from the jar. }
  if FCookieJar.Get(Req.Url) <> '' then
    Req.Headers.Add('Cookie', FCookieJar.Get(Req.Url));

  try
    Result := FSink.Send(Req, ARequest.Cancellation);
  except
    on E: Exception do
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetConnectionFailed, E.Message)));
  end;
  if not Result.IsOk then
    Exit;

  { Store Set-Cookie cookies from the response. }
  StoreSetCookies(Result.Value);
  if (Req.Method = hmGet) and (Result.Value.StatusCode = 200) and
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

    FCookieJar.Add(Cookie);
  end;
end;

end.
