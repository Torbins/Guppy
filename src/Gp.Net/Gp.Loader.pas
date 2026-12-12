{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Loader - resource loader (plan step 20).
// Fetches data:, file:, http: and https: resources into TGpResource.
// http(s)/data: go through Gp.Net (IGpHttpSink factory, one client per load or
// worker); file: is read directly only when the path passes the file policy
// (absolute drive path, no UNC/device/ADS/traversal segments, under a root).
// LoadMany runs loads on worker threads. Not Gecko docshell/netwerk.

unit Gp.Loader;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils,
  Gp.Base, Gp.Url, Gp.Net, Gp.MimeType;

const
  GpLoaderUnitVersion = 1;

  { Loader error codes (network codes are mapped 1:1 where they exist). }
  GpLoadOk = 0;
  GpLoadError = 1;
  GpLoadInvalidUrl = 2;
  GpLoadUnsupportedScheme = 3;
  GpLoadConnectionFailed = 4;
  GpLoadTimeout = 5;
  GpLoadCancelled = 6;
  GpLoadTooManyRedirects = 7;
  GpLoadProtocolError = 8;
  GpLoadNotFound = 9;
  GpLoadForbidden = 10;
  GpLoadTooLarge = 11;
  GpLoadHttpStatus = 12;

  { Default per-request timeout handed to the sink (0 = sink default). }
  CDefaultLoadTimeoutMs = 30000;
  { Default maximum resource body; 0 = unlimited. }
  CDefaultLoadMaxResourceBytes = 64 * 1024 * 1024;
  { Default worker count for TGpLoader.LoadMany. }
  CDefaultLoadMaxParallel = 4;

type
  TGpResourceSource = (grsData, grsFile, grsNetwork);

  TGpLoadError = record
    Code: Integer;
    Message: string;
    { Original Gp.Net error code when the failure came from the network layer. }
    NetCode: Integer;
    { HTTP status when Code = GpLoadHttpStatus. }
    HttpStatus: Integer;
    class function Create(const ACode: Integer; const AMessage: string): TGpLoadError; static;
  end;

  { Loaded resource. Body is never nil unless empty; the record is a value type. }
  TGpResource = record
  public
    RequestedUrl: TGpUrl;
    FinalUrl: TGpUrl;          { after redirects }
    Source: TGpResourceSource;
    StatusCode: Integer;
    MimeType: TGpMimeType;     { parsed Content-Type, sniffed when absent }
    Headers: TGpHeaders;       { response headers as received }
    Body: TBytes;
    function Essence: string;
    { Charset parameter, else the default charset for this MIME type ('' when the
      type is not textual). }
    function Charset: string;
    { Decodes Body with the resolved charset (replacement mode, BOM aware). }
    function TryDecodeText(out AText: string): Boolean;
    function IsHtml: Boolean;
    function IsImage: Boolean;
  end;

  TGpLoadResult = TGpResult<TGpResource, TGpLoadError>;

  { gpFileAccessDeny: every file: URL fails with GpLoadForbidden (default).
    gpFileAccessRoots: file: URLs are allowed only under added roots. }
  TGpFileAccessMode = (gpFileAccessDeny, gpFileAccessRoots);

  { Creates one HTTP transport sink per load/worker. Must return a new instance
    (sinks and clients are not shared between worker threads). }
  TGpLoaderSinkFactory = reference to function: IGpHttpSink;

  { Single-threaded configuration object; LoadMany may run loads concurrently,
    so do not mutate a loader while its loads are in flight. }
  TGpLoader = class
  private
    FTimeoutMs: Integer;
    FMaxResourceBytes: Integer;
    FMaxParallel: Integer;
    FFileMode: TGpFileAccessMode;
    FFileRoots: TArray<string>;
    FSinkFactory: TGpLoaderSinkFactory;
    function CreateClient: TGpHttpClient;
    function LoadOne(const AUrl: string; const ACancellation: TGpCancellation;
      const AClient: TGpHttpClient): TGpLoadResult;
    function LoadFile(const AUrl: TGpUrl; const ACancellation: TGpCancellation): TGpLoadResult;
    function BuildResource(const ARequested: TGpUrl; const AResponse: TGpResponse;
      const ASource: TGpResourceSource): TGpLoadResult;
    function MapNetError(const AError: TGpNetError): TGpLoadError;
  public
    constructor Create(const ASinkFactory: TGpLoaderSinkFactory = nil);
    destructor Destroy; override;
    { Synchronous load. ACancellation is not owned. }
    function Load(const AUrl: string; const ACancellation: TGpCancellation = nil): TGpLoadResult;
    { Parallel load of AUrls; results are in input order. One worker per
      concurrent load (AMaxParallel 0 = MaxParallel, clamped to length).
      Cancellation is cooperative: workers observe ACancellation and return
      GpLoadCancelled; the call returns after every worker has finished. }
    function LoadMany(const AUrls: TArray<string>;
      const ACancellation: TGpCancellation = nil;
      const AMaxParallel: Integer = 0): TArray<TGpLoadResult>;
    { Normalizes and adds a file: root. Returns False when the root is empty,
      relative or UNC/device. Switches FileAccessMode to gpFileAccessRoots. }
    function AddFileRoot(const APath: string): Boolean;
    procedure ClearFileRoots;
    { True when APath is a syntactically safe absolute file path under an added
      root and file access is not denied. }
    function AllowFile(const APath: string): Boolean;
    function FileRoots: TArray<string>;
    { Lexical file: safety checks (absolute drive path, no UNC/device/ADS path,
      no '..' segment, no control characters). }
    class function IsSafeFilePath(const APath: string): Boolean; static;
    property TimeoutMs: Integer read FTimeoutMs write FTimeoutMs;
    property MaxResourceBytes: Integer read FMaxResourceBytes write FMaxResourceBytes;
    property MaxParallel: Integer read FMaxParallel write FMaxParallel;
    property FileAccessMode: TGpFileAccessMode read FFileMode write FFileMode;
    property SinkFactory: TGpLoaderSinkFactory read FSinkFactory write FSinkFactory;
  end;

  { MIME type derived from a file extension; invalid record when unknown. }
  function GpMimeTypeForPath(const APath: string): TGpMimeType;

  { Default charset for a MIME type (WHATWG-ish): text/html -> windows-1252,
    other text/JSON/JavaScript/XML -> utf-8, otherwise ''. }
  function GpDefaultCharsetForMime(const AMime: TGpMimeType): string;

implementation

uses
  System.Classes, System.Generics.Collections,
  System.IOUtils, System.SyncObjs,
  Gp.TextEncoding,
  Gp.Net.Sink.HttpClient;

{ Shared state for one LoadMany call. Read-only config is read through the
  owner loader; per-slot results are written by exactly one worker. }
type
  TGpLoaderWork = class
  strict private
    FLoader: TGpLoader;
    FUrls: TArray<string>;
    FResults: TArray<TGpLoadResult>;
    FCancellation: TGpCancellation;
    FClients: TObjectList<TGpHttpClient>;
    FNext: Integer;
  public
    constructor Create(const ALoader: TGpLoader; const AUrls: TArray<string>;
      const ACancellation: TGpCancellation);
    destructor Destroy; override;
    procedure AddClient(const AClient: TGpHttpClient);
    function ClientAt(const AIndex: Integer): TGpHttpClient;
    function Claim(out AIndex: Integer): Boolean;
    procedure Store(const AIndex: Integer; const AResult: TGpLoadResult);
    function UrlAt(const AIndex: Integer): string;
    function Results: TArray<TGpLoadResult>;
    property Loader: TGpLoader read FLoader;
    property Cancellation: TGpCancellation read FCancellation;
  end;

  TGpLoaderThread = class(TThread)
  strict private
    FWork: TGpLoaderWork;
    FClientIndex: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(const AWork: TGpLoaderWork; const AClientIndex: Integer);
  end;

{ ---------- helpers ---------- }

function IsReservedDeviceName(const AName: string): Boolean;
const
  CNames: array[0..4] of string = ('CON', 'PRN', 'AUX', 'NUL', 'CLOCK$');
var
  Name: string;
  I: Integer;
  Dot: Integer;
begin
  Name := UpperCase(AName);
  { Windows ignores trailing dots and spaces. }
  while (Name <> '') and ((Name[Length(Name)] = '.') or (Name[Length(Name)] = ' ')) do
    SetLength(Name, Length(Name) - 1);
  Dot := Pos('.', Name);
  if Dot > 0 then
    Name := Copy(Name, 1, Dot - 1);
  for I := Low(CNames) to High(CNames) do
    if Name = CNames[I] then
      Exit(True);
  if (Length(Name) = 4) and (CharInSet(Name[4], ['0'..'9'])) then
    if (Copy(Name, 1, 3) = 'COM') or (Copy(Name, 1, 3) = 'LPT') then
      Exit(True);
  Result := False;
end;

function HasReservedDeviceSegment(const APath: string): Boolean;
var
  Segment: string;
begin
  for Segment in APath.Split(['\', '/']) do
    if (Segment <> '') and IsReservedDeviceName(Segment) then
      Exit(True);
  Result := False;
end;

{ ---------- TGpLoadError ---------- }

class function TGpLoadError.Create(const ACode: Integer;
  const AMessage: string): TGpLoadError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
  Result.NetCode := 0;
  Result.HttpStatus := 0;
end;

{ ---------- TGpResource ---------- }

function TGpResource.Essence: string;
begin
  Result := MimeType.Essence;
end;

function TGpResource.Charset: string;
begin
  Result := MimeType.Charset;
  if Result = '' then
    Result := GpDefaultCharsetForMime(MimeType);
end;

function TGpResource.TryDecodeText(out AText: string): Boolean;
var
  Encoding: TGpTextEncoding;
  CharsetName: string;
begin
  AText := '';
  CharsetName := Charset;
  if CharsetName = '' then
    Exit(False);
  if not TGpTextEncoding.FromNameWhatwg(CharsetName, Encoding) then
    Exit(False);
  Result := Encoding.TryDecode(Body, AText, gpDecodeReplacement);
end;

function TGpResource.IsHtml: Boolean;
begin
  Result := IsHtmlMime(MimeType);
end;

function TGpResource.IsImage: Boolean;
begin
  Result := IsImageMimeType(MimeType);
end;

{ ---------- free functions ---------- }

function GpMimeTypeForPath(const APath: string): TGpMimeType;
var
  Ext: string;
begin
  Result := Default(TGpMimeType);
  Ext := LowerCase(TPath.GetExtension(APath));
  if (Ext = '.html') or (Ext = '.htm') then
    Result := TGpMimeType.Parse('text/html')
  else if Ext = '.css' then
    Result := TGpMimeType.Parse('text/css')
  else if (Ext = '.js') or (Ext = '.mjs') then
    Result := TGpMimeType.Parse('text/javascript')
  else if Ext = '.json' then
    Result := TGpMimeType.Parse('application/json')
  else if Ext = '.txt' then
    Result := TGpMimeType.Parse('text/plain')
  else if Ext = '.xml' then
    Result := TGpMimeType.Parse('application/xml')
  else if Ext = '.svg' then
    Result := TGpMimeType.Parse('image/svg+xml')
  else if Ext = '.png' then
    Result := TGpMimeType.Parse('image/png')
  else if (Ext = '.jpg') or (Ext = '.jpeg') then
    Result := TGpMimeType.Parse('image/jpeg')
  else if Ext = '.gif' then
    Result := TGpMimeType.Parse('image/gif')
  else if Ext = '.webp' then
    Result := TGpMimeType.Parse('image/webp')
  else if Ext = '.bmp' then
    Result := TGpMimeType.Parse('image/bmp')
  else if Ext = '.ico' then
    Result := TGpMimeType.Parse('image/vnd.microsoft.icon')
  else if Ext = '.avif' then
    Result := TGpMimeType.Parse('image/avif')
  else if Ext = '.woff' then
    Result := TGpMimeType.Parse('font/woff')
  else if Ext = '.woff2' then
    Result := TGpMimeType.Parse('font/woff2')
  else if Ext = '.ttf' then
    Result := TGpMimeType.Parse('font/ttf')
  else if Ext = '.otf' then
    Result := TGpMimeType.Parse('font/otf')
  else if Ext = '.wasm' then
    Result := TGpMimeType.Parse('application/wasm')
  else if Ext = '.pdf' then
    Result := TGpMimeType.Parse('application/pdf')
  else if Ext = '.mp3' then
    Result := TGpMimeType.Parse('audio/mpeg')
  else if Ext = '.wav' then
    Result := TGpMimeType.Parse('audio/wav')
  else if Ext = '.mp4' then
    Result := TGpMimeType.Parse('video/mp4')
  else if Ext = '.webm' then
    Result := TGpMimeType.Parse('video/webm');
end;

function GpDefaultCharsetForMime(const AMime: TGpMimeType): string;
begin
  if not AMime.IsValid then
    Exit('');
  { WHATWG HTML: default encoding is windows-1252 until a BOM/meta is seen. }
  if IsHtmlMime(AMime) then
    Exit('windows-1252');
  if (AMime.AType = 'text') or IsJsonMimeType(AMime) or
     IsJavaScriptMimeType(AMime) or IsXmlMimeType(AMime) then
    Exit('utf-8');
  Result := '';
end;

{ ---------- TGpLoaderWork ---------- }

constructor TGpLoaderWork.Create(const ALoader: TGpLoader;
  const AUrls: TArray<string>; const ACancellation: TGpCancellation);
begin
  inherited Create;
  FLoader := ALoader;
  FUrls := AUrls;
  FCancellation := ACancellation;
  FClients := TObjectList<TGpHttpClient>.Create(True);
  FNext := 0;
  SetLength(FResults, Length(AUrls));
end;

destructor TGpLoaderWork.Destroy;
begin
  FClients.Free;
  inherited;
end;

procedure TGpLoaderWork.AddClient(const AClient: TGpHttpClient);
begin
  FClients.Add(AClient);
end;

function TGpLoaderWork.ClientAt(const AIndex: Integer): TGpHttpClient;
begin
  Result := FClients[AIndex];
end;

function TGpLoaderWork.Claim(out AIndex: Integer): Boolean;
begin
  AIndex := TInterlocked.Increment(FNext) - 1;
  Result := AIndex < Length(FUrls);
end;

procedure TGpLoaderWork.Store(const AIndex: Integer; const AResult: TGpLoadResult);
begin
  FResults[AIndex] := AResult;
end;

function TGpLoaderWork.UrlAt(const AIndex: Integer): string;
begin
  Result := FUrls[AIndex];
end;

function TGpLoaderWork.Results: TArray<TGpLoadResult>;
begin
  Result := FResults;
end;

{ ---------- TGpLoaderThread ---------- }

constructor TGpLoaderThread.Create(const AWork: TGpLoaderWork;
  const AClientIndex: Integer);
begin
  inherited Create(True);
  FWork := AWork;
  FClientIndex := AClientIndex;
end;

procedure TGpLoaderThread.Execute;
var
  Index: Integer;
  Client: TGpHttpClient;
  R: TGpLoadResult;
begin
  Client := FWork.ClientAt(FClientIndex);
  while FWork.Claim(Index) do
  begin
    try
      R := FWork.Loader.LoadOne(FWork.UrlAt(Index), FWork.Cancellation, Client);
    except
      on E: Exception do
        R := TGpLoadResult.Err(
          TGpLoadError.Create(GpLoadError, E.ClassName + ': ' + E.Message));
    end;
    FWork.Store(Index, R);
  end;
end;

{ ---------- TGpLoader ---------- }

constructor TGpLoader.Create(const ASinkFactory: TGpLoaderSinkFactory);
begin
  inherited Create;
  FTimeoutMs := CDefaultLoadTimeoutMs;
  FMaxResourceBytes := CDefaultLoadMaxResourceBytes;
  FMaxParallel := CDefaultLoadMaxParallel;
  FFileMode := gpFileAccessDeny;
  FSinkFactory := ASinkFactory;
end;

destructor TGpLoader.Destroy;
begin
  FSinkFactory := nil;
  inherited;
end;

function TGpLoader.CreateClient: TGpHttpClient;
var
  Sink: IGpHttpSink;
begin
  Result := nil;
  try
    if Assigned(FSinkFactory) then
      Sink := FSinkFactory()
    else
      Sink := TGpHttpSinkHttpClient.Create;
    if Sink <> nil then
      Result := TGpHttpClient.Create(Sink);
  except
    Result := nil;
  end;
end;

class function TGpLoader.IsSafeFilePath(const APath: string): Boolean;
var
  P: string;
  I, N: Integer;
  Segment: string;
begin
  Result := False;
  P := APath;
  N := Length(P);
  if N < 3 then
    Exit;
  for I := 1 to N do
    if Ord(P[I]) < 32 then
      Exit;
  { Absolute drive path only: X:\... or X:/... (UNC/device paths start with \). }
  if not CharInSet(P[1], ['A'..'Z', 'a'..'z']) then
    Exit;
  if P[2] <> ':' then
    Exit;
  if (P[3] <> '\') and (P[3] <> '/') then
    Exit;
  { No alternate data streams or extra drive colons. }
  for I := 3 to N do
    if P[I] = ':' then
      Exit;
  { No traversal segments (TFile.ReadAllBytes would resolve them). }
  for Segment in P.Split(['\', '/']) do
    if Segment = '..' then
      Exit;
  if HasReservedDeviceSegment(P) then
    Exit;
  Result := True;
end;

function TGpLoader.AddFileRoot(const APath: string): Boolean;
var
  Full, Root, Existing: string;
begin
  Result := False;
  if Trim(APath) = '' then
    Exit;
  try
    if not TPath.IsPathRooted(APath) then
      Exit;
    Full := TPath.GetFullPath(APath);
  except
    Exit;
  end;
  Root := ExcludeTrailingPathDelimiter(Full);
  if Root = '' then
    Exit;
  { Reject UNC and device roots. }
  if (Length(Root) < 2) or (Root[1] = '\') then
    Exit;
  for Existing in FFileRoots do
    if SameText(Existing, Root) then
    begin
      FFileMode := gpFileAccessRoots;
      Exit(True);
    end;
  SetLength(FFileRoots, Length(FFileRoots) + 1);
  FFileRoots[High(FFileRoots)] := Root;
  FFileMode := gpFileAccessRoots;
  Result := True;
end;

procedure TGpLoader.ClearFileRoots;
begin
  FFileRoots := nil;
  FFileMode := gpFileAccessDeny;
end;

function TGpLoader.FileRoots: TArray<string>;
begin
  Result := FFileRoots;
end;

function TGpLoader.AllowFile(const APath: string): Boolean;
var
  Root, Full: string;
begin
  Result := False;
  if FFileMode <> gpFileAccessRoots then
    Exit;
  if not IsSafeFilePath(APath) then
    Exit;
  try
    Full := TPath.GetFullPath(APath);
  except
    Exit;
  end;
  for Root in FFileRoots do
  begin
    if SameText(Full, Root) then
      Exit(True);
    if (Length(Full) > Length(Root)) and
       SameText(Copy(Full, 1, Length(Root)), Root) and
       CharInSet(Full[Length(Root) + 1], ['\', '/']) then
      Exit(True);
  end;
end;

function TGpLoader.MapNetError(const AError: TGpNetError): TGpLoadError;
begin
  case AError.Code of
    GpNetInvalidUrl:
      Result := TGpLoadError.Create(GpLoadInvalidUrl, AError.Message);
    GpNetUnsupportedScheme:
      Result := TGpLoadError.Create(GpLoadUnsupportedScheme, AError.Message);
    GpNetConnectionFailed:
      Result := TGpLoadError.Create(GpLoadConnectionFailed, AError.Message);
    GpNetTimeout:
      Result := TGpLoadError.Create(GpLoadTimeout, AError.Message);
    GpNetCancelled:
      Result := TGpLoadError.Create(GpLoadCancelled, AError.Message);
    GpNetTooManyRedirects:
      Result := TGpLoadError.Create(GpLoadTooManyRedirects, AError.Message);
    GpNetProtocolError:
      Result := TGpLoadError.Create(GpLoadProtocolError, AError.Message);
  else
    Result := TGpLoadError.Create(GpLoadError, AError.Message);
  end;
  Result.NetCode := AError.Code;
end;

function TGpLoader.BuildResource(const ARequested: TGpUrl;
  const AResponse: TGpResponse; const ASource: TGpResourceSource): TGpLoadResult;
var
  Resource: TGpResource;
  Supplied, Resolved: string;
  E: TGpLoadError;
begin
  Result := Default(TGpLoadResult);
  if (AResponse.StatusCode < 200) or (AResponse.StatusCode > 299) then
  begin
    E := TGpLoadError.Create(GpLoadHttpStatus,
      Format('HTTP %d %s', [AResponse.StatusCode, AResponse.StatusText]));
    E.HttpStatus := AResponse.StatusCode;
    Exit(TGpLoadResult.Err(E));
  end;
  if (FMaxResourceBytes > 0) and (Length(AResponse.Body) > FMaxResourceBytes) then
  begin
    E := TGpLoadError.Create(GpLoadTooLarge,
      Format('Resource exceeds %d bytes', [FMaxResourceBytes]));
    Exit(TGpLoadResult.Err(E));
  end;

  Resource := Default(TGpResource);
  Resource.RequestedUrl := ARequested;
  if AResponse.Url.IsValid then
    Resource.FinalUrl := AResponse.Url
  else
    Resource.FinalUrl := ARequested;
  Resource.Source := ASource;
  Resource.StatusCode := AResponse.StatusCode;
  Resource.Headers := AResponse.Headers;
  Resource.Body := AResponse.Body;
  Supplied := AResponse.Headers.Get('Content-Type');
  Resolved := SniffResponse(Supplied, AResponse.Body);
  if Resolved = '' then
    Resolved := 'application/octet-stream';
  Resource.MimeType := TGpMimeType.Parse(Resolved);
  Result := TGpLoadResult.Ok(Resource);
end;

function TGpLoader.LoadFile(const AUrl: TGpUrl;
  const ACancellation: TGpCancellation): TGpLoadResult;
var
  Path: string;
  Size: Int64;
  Data: TBytes;
  Response: TGpResponse;
  Mime: TGpMimeType;
  E: TGpLoadError;
begin
  Result := Default(TGpLoadResult);
  Path := AUrl.FilePath;
  if Path = '' then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadInvalidUrl, 'file: URL has no path')));
  if not AllowFile(Path) then
  begin
    E := TGpLoadError.Create(GpLoadForbidden, 'File access is not allowed: ' + Path);
    Exit(TGpLoadResult.Err(E));
  end;

  try
    if TDirectory.Exists(Path) then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadNotFound, 'Not a file: ' + Path)));
    if not TFile.Exists(Path) then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadNotFound, 'File not found: ' + Path)));
    Size := TFile.GetSize(Path);
    if (FMaxResourceBytes > 0) and (Size > FMaxResourceBytes) then
      Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadTooLarge,
        Format('File exceeds %d bytes: %s', [FMaxResourceBytes, Path]))));
    if (ACancellation <> nil) and ACancellation.IsCancelled then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + Path)));
    Data := TFile.ReadAllBytes(Path);
  except
    on Ex: Exception do
      Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadError, Ex.Message)));
  end;

  if (ACancellation <> nil) and ACancellation.IsCancelled then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + Path)));

  Response := Default(TGpResponse);
  Response.StatusCode := 200;
  Response.StatusText := 'OK';
  Response.Url := AUrl;
  Response.Body := Data;
  Response.Headers := Default(TGpHeaders);
  Mime := GpMimeTypeForPath(Path);
  if Mime.IsValid then
    Response.Headers.Add('Content-Type', Mime.Serialize);
  Response.Headers.Add('Content-Length', IntToStr(Length(Data)));
  Result := BuildResource(AUrl, Response, grsFile);
end;

function TGpLoader.LoadOne(const AUrl: string;
  const ACancellation: TGpCancellation;
  const AClient: TGpHttpClient): TGpLoadResult;
var
  Url: TGpUrl;
  Source: TGpResourceSource;
  Request: TGpRequest;
  Sent: TGpResult<TGpResponse, TGpNetError>;
begin
  Result := Default(TGpLoadResult);
  if (ACancellation <> nil) and ACancellation.IsCancelled then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + AUrl)));
  if not TGpUrl.TryParse(AUrl, Url) then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadInvalidUrl, 'Invalid URL: ' + AUrl)));
  if not Url.IsValid then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadInvalidUrl, 'Invalid URL: ' + AUrl)));

  if Url.IsFile then
    Exit(LoadFile(Url, ACancellation));

  if Url.IsData then
    Source := grsData
  else if Url.IsHttp or Url.IsHttps then
    Source := grsNetwork
  else
    Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadUnsupportedScheme,
      'Unsupported scheme: ' + Url.Scheme)));

  if AClient = nil then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadError, 'No HTTP sink configured')));

  Request := TGpRequest.GetUrl(Url);
  Request.TimeoutMs := FTimeoutMs;
  Request.Cancellation := ACancellation;
  Sent := AClient.Send(Request);
  if not Sent.IsOk then
    Exit(TGpLoadResult.Err(MapNetError(Sent.Error)));
  if (ACancellation <> nil) and ACancellation.IsCancelled then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + AUrl)));
  Result := BuildResource(Url, Sent.Value, Source);
end;

function TGpLoader.Load(const AUrl: string;
  const ACancellation: TGpCancellation): TGpLoadResult;
var
  Client: TGpHttpClient;
begin
  Client := CreateClient;
  try
    Result := LoadOne(AUrl, ACancellation, Client);
  finally
    Client.Free;
  end;
end;

function TGpLoader.LoadMany(const AUrls: TArray<string>;
  const ACancellation: TGpCancellation;
  const AMaxParallel: Integer): TArray<TGpLoadResult>;
var
  Work: TGpLoaderWork;
  Threads: TArray<TGpLoaderThread>;
  Parallel, I, Started: Integer;
begin
  SetLength(Result, Length(AUrls));
  if Length(AUrls) = 0 then
    Exit;

  Parallel := AMaxParallel;
  if Parallel <= 0 then
    Parallel := FMaxParallel;
  if Parallel <= 0 then
    Parallel := 1;
  if Parallel > Length(AUrls) then
    Parallel := Length(AUrls);

  Work := TGpLoaderWork.Create(Self, AUrls, ACancellation);
  try
    for I := 0 to Parallel - 1 do
      Work.AddClient(CreateClient);

    SetLength(Threads, Parallel);
    Started := 0;
    try
      for I := 0 to Parallel - 1 do
        Threads[I] := TGpLoaderThread.Create(Work, I);
      for I := 0 to Parallel - 1 do
      begin
        Threads[I].Start;
        Inc(Started);
      end;
      for I := 0 to Parallel - 1 do
        Threads[I].WaitFor;
    finally
      { Join started workers; suspended ones never ran and are freed as-is. }
      for I := 0 to Started - 1 do
        Threads[I].WaitFor;
      for I := 0 to Parallel - 1 do
        Threads[I].Free;
    end;
    Result := Work.Results;
  finally
    Work.Free;
  end;
end;

end.
