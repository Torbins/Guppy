{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Loader - resource loader (plan step 20).
// Fetches data:, file:, http:, https:, about:blank and blob: resources into
// TGpResource. http(s)/data: go through Gp.Net (IGpHttpSink factory, one client
// per load or worker, sharing this loader's cookie jar/cache and redirect
// limit); file: is read directly only when the path passes the file policy
// (absolute drive path, no UNC/device/ADS/traversal segments, under a root,
// and its symlink/junction-resolved final path still under a resolved root).
// LoadMany runs loads on worker threads. Not Gecko docshell/netwerk.

unit Gp.Loader;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections, System.SyncObjs,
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
  TGpResourceSource = (grsData, grsFile, grsNetwork, grsAbout, grsBlob);

  { Chunk delivery callback for LoadChunked. Chunks arrive in body order;
    for file: they are read incrementally, for other sources they are
    slices of the fetched body (transport stays whole-response). }
  TGpLoadChunkProc = reference to procedure(const AChunk: TBytes);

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
    { Resolved charset: BOM, else Content-Type parameter, else HTML meta /
      XML declaration prescan (first 1024 bytes), else the MIME default
      ('' when the type is not textual). }
    function Charset: string;
    { Decodes Body with the resolved charset (replacement mode, BOM aware). }
    function TryDecodeText(out AText: string): Boolean;
    function IsHtml: Boolean;
    function IsImage: Boolean;
  end;

  TGpLoadResult = TGpResult<TGpResource, TGpLoadError>;

  TGpLoadBatch = class abstract
  public
    function Await(AIndex: Integer): TGpLoadResult; virtual; abstract;
  end;

  { gpFileAccessDeny: every file: URL fails with GpLoadForbidden (default).
    gpFileAccessRoots: file: URLs are allowed only under added roots. }
  TGpFileAccessMode = (gpFileAccessDeny, gpFileAccessRoots);

  { Creates one HTTP transport sink per load/worker. Must return a new instance
    (sinks and clients are not shared between worker threads). }
  TGpLoaderSinkFactory = reference to function: IGpHttpSink;

  { One registered blob: (loader-internal store entry). }
  TGpLoaderBlobEntry = record
    Body: TBytes;
    MimeType: string;
  end;

  { Single-threaded configuration object; LoadMany may run loads concurrently,
    so do not mutate a loader while its loads are in flight. }
  TGpLoader = class
  private
    FTimeoutMs: Integer;
    FMaxResourceBytes: Integer;
    FMaxParallel: Integer;
    FMaxRedirects: Integer;
    FFileMode: TGpFileAccessMode;
    FFileRoots: TArray<string>;
    FSinkFactory: TGpLoaderSinkFactory;
    FCookieJar: TGpCookieJar;
    FCache: TGpCache;
    FCookiesEnabled: Boolean;
    FCookieAcceptProc: TGpCookieAcceptProc;
    FBlobs: TDictionary<string, TGpLoaderBlobEntry>;
    FBlobLock: TCriticalSection;
    function CreateClient: TGpHttpClient;
    function LoadOne(const AUrl: string; const ACancellation: TGpCancellation;
      const AClient: TGpHttpClient; const AOnChunk: TGpLoadChunkProc = nil;
      const AChunkSize: Integer = 0; const ACorsOrigin: string = ''): TGpLoadResult;
    function LoadFile(const AUrl: TGpUrl; const ACancellation: TGpCancellation;
      const AOnChunk: TGpLoadChunkProc = nil; const AChunkSize: Integer = 0): TGpLoadResult;
    function LoadBlob(const AUrl: string; const ARequested: TGpUrl): TGpLoadResult;
    { Delivers ABody in slices; False when cancelled mid-delivery. }
    function DeliverBody(const ABody: TBytes; const ACancellation: TGpCancellation;
      const AUrl: string; const AOnChunk: TGpLoadChunkProc; const AChunkSize: Integer): Boolean;
    function BuildResource(const ARequested: TGpUrl; const AResponse: TGpResponse;
      const ASource: TGpResourceSource): TGpLoadResult;
    function MapNetError(const AError: TGpNetError): TGpLoadError;
  public
    constructor Create(const ASinkFactory: TGpLoaderSinkFactory = nil);
    destructor Destroy; override;
    { Synchronous load. ACancellation is not owned. }
    function Load(const AUrl: string; const ACancellation: TGpCancellation = nil): TGpLoadResult;
    function LoadFont(const AUrl, AOrigin: string; AAllowFile: Boolean;
      const ACancellation: TGpCancellation): TBytes;
    { Load with chunk delivery: AOnChunk (if assigned) receives the body
      in order, in slices of AChunkSize bytes (<=0 = transport slices as
      they arrive), before the result is returned. file: bodies are read
      and delivered incrementally; http(s)/data: go through
      TGpHttpClient.SendStreaming when the sink supports it (chunks
      delivered as downloaded, with the size cap and cancellation
      cancelling the inner token between chunks), otherwise the fetched
      body is sliced after the fact. Chunks already delivered stay
      delivered if a later error (too large, cancelled) fails the load.
      AOnChunk must not raise. The returned resource still carries the
      whole Body. }
    function LoadChunked(const AUrl: string; const ACancellation: TGpCancellation = nil;
      const AOnChunk: TGpLoadChunkProc = nil; const AChunkSize: Integer = 65536): TGpLoadResult;
    { Registers an in-memory blob and returns its blob: URL for Load.
      The body is copied. An unparseable AMimeType is treated as absent
      (sniffed on load). }
    function CreateBlob(const ABody: TBytes; const AMimeType: string = ''): string;
    { Removes a blob URL created by CreateBlob; False when unknown. }
    function RevokeBlob(const AUrl: string): Boolean;
    { Shared cookie jar / cache used by every client this loader creates
      (sequential loads and LoadMany workers alike). Thread-safe. }
    property CookieJar: TGpCookieJar read FCookieJar;
    property Cache: TGpCache read FCache;
    { When True (default), clients use the shared jar; when False, each
      client gets a throwaway jar, so no cookies are sent or persisted. }
    property CookiesEnabled: Boolean read FCookiesEnabled write FCookiesEnabled;
    { Optional per-cookie accept policy copied to every client
      (nil = accept all). }
    property CookieAcceptProc: TGpCookieAcceptProc read FCookieAcceptProc write FCookieAcceptProc;
    { Maximum redirects followed per load (applied to each client). }
    property MaxRedirects: Integer read FMaxRedirects write FMaxRedirects;
    { Parallel load of AUrls; results are in input order. One worker per
      concurrent load (AMaxParallel 0 = MaxParallel, clamped to length).
      Cancellation is cooperative: workers observe ACancellation and return
      GpLoadCancelled; the call returns after every worker has finished. }
    function LoadMany(const AUrls: TArray<string>;
      const ACancellation: TGpCancellation = nil;
      const AMaxParallel: Integer = 0): TArray<TGpLoadResult>;
    { Starts a batch immediately; Await waits for one result. Free the batch
      to join all workers before freeing the loader or cancellation token. }
    function BeginLoadMany(const AUrls: TArray<string>;
      const ACancellation: TGpCancellation = nil;
      const AMaxParallel: Integer = 0): TGpLoadBatch;
    { Normalizes and adds a file: root. Returns False when the root is empty,
      relative or UNC/device. Switches FileAccessMode to gpFileAccessRoots. }
    function AddFileRoot(const APath: string): Boolean;
    procedure ClearFileRoots;
    { True when APath is a syntactically safe absolute file path under an added
      root and file access is not denied. }
    function AllowFile(const APath: string): Boolean;
    function FileRoots: TArray<string>;
    { Lexical file: safety checks (absolute drive path, no UNC/device/ADS path,
      no '..' segment, no trailing dot/space segment, no control characters). }
    class function IsSafeFilePath(const APath: string): Boolean; static;
    { Final on-disk path with symlinks/junctions resolved (\\?\ stripped);
      '' when the path does not exist or cannot be resolved. }
    class function CanonicalPath(const APath: string): string; static;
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
  System.Classes,
  System.IOUtils, Winapi.Windows,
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
    FReady: TArray<Boolean>;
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
    function Await(AIndex: Integer): TGpLoadResult;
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

  TGpLoaderBatch = class(TGpLoadBatch)
  private
    FWork: TGpLoaderWork;
    FThreads: TArray<TGpLoaderThread>;
    FStarted: Integer;
  public
    constructor Create(ALoader: TGpLoader; const AUrls: TArray<string>;
      ACancellation: TGpCancellation; AParallel: Integer);
    destructor Destroy; override;
    function Await(AIndex: Integer): TGpLoadResult; override;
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
  Name := AnsiUpperCase(AName);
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

{ ---------- charset prescan helpers ---------- }

function PrescanByte(const B: TBytes; const I: Integer): Integer; inline;
begin
  if (I >= 0) and (I < Length(B)) then
    Result := B[I]
  else
    Result := -1;
end;

function PrescanIsSpace(V: Integer): Boolean; inline;
begin
  Result := (V = 9) or (V = 10) or (V = 12) or (V = 13) or (V = 32);
end;

function PrescanMatchCI(const B: TBytes; const APos, ALimit: Integer; const ALiteral: string): Boolean;
var
  K, V: Integer;
begin
  Result := False;
  for K := 0 to Length(ALiteral) - 1 do
  begin
    V := PrescanByte(B, APos + K);
    if (V < 0) or (APos + K >= ALimit) then
      Exit;
    if (V >= Ord('A')) and (V <= Ord('Z')) then
      Inc(V, 32);
    if V <> Ord(ALiteral[K + 1]) then
      Exit;
  end;
  Result := True;
end;

function PrescanBytesToString(const B: TBytes; const AStart, ALen: Integer): string;
var
  I: Integer;
begin
  if ALen <= 0 then
    Exit('');
  SetLength(Result, ALen);
  for I := 0 to ALen - 1 do
    Result[I + 1] := Char(PrescanByte(B, AStart + I));
end;

function PrescanLabel(const ALabel: string): string;
var
  Enc: TGpTextEncoding;
begin
  Result := '';
  if TGpTextEncoding.FromNameWhatwg(ALabel, Enc) then
    Result := LowerCase(Trim(ALabel));
end;

{ First attribute AName (ASCII case-insensitive) of the tag whose
  attributes start at AFrom; parsing stops at '>' or ALimit. }
function PrescanTagAttr(const B: TBytes; AFrom, ALimit: Integer;
  const AName: string; out AValue: string): Boolean;
var
  P, NameStart, VStart, Quote: Integer;
  AttrName: string;
begin
  Result := False;
  AValue := '';
  P := AFrom;
  while P < ALimit do
  begin
    while (P < ALimit) and (PrescanIsSpace(PrescanByte(B, P)) or (PrescanByte(B, P) = Ord('/'))) do
      Inc(P);
    if (P >= ALimit) or (PrescanByte(B, P) = Ord('>')) then
      Exit;
    NameStart := P;
    while (P < ALimit) and not PrescanIsSpace(PrescanByte(B, P)) and
      (PrescanByte(B, P) <> Ord('=')) and (PrescanByte(B, P) <> Ord('/')) and
      (PrescanByte(B, P) <> Ord('>')) do
      Inc(P);
    AttrName := LowerCase(PrescanBytesToString(B, NameStart, P - NameStart));
    while (P < ALimit) and PrescanIsSpace(PrescanByte(B, P)) do
      Inc(P);
    var Value := '';
    if (P < ALimit) and (PrescanByte(B, P) = Ord('=')) then
    begin
      Inc(P);
      while (P < ALimit) and PrescanIsSpace(PrescanByte(B, P)) do
        Inc(P);
      if (P < ALimit) and ((PrescanByte(B, P) = Ord('"')) or (PrescanByte(B, P) = Ord(''''))) then
      begin
        Quote := PrescanByte(B, P);
        Inc(P);
        VStart := P;
        while (P < ALimit) and (PrescanByte(B, P) <> Quote) do
          Inc(P);
        Value := PrescanBytesToString(B, VStart, P - VStart);
        if P < ALimit then
          Inc(P);
      end
      else
      begin
        VStart := P;
        while (P < ALimit) and not PrescanIsSpace(PrescanByte(B, P)) and
          (PrescanByte(B, P) <> Ord('>')) do
          Inc(P);
        Value := PrescanBytesToString(B, VStart, P - VStart);
      end;
    end;
    if AttrName = AName then
    begin
      AValue := Value;
      Exit(True);
    end;
  end;
end;

function PrescanHtmlCharset(const B: TBytes): string;
var
  Limit, I, P, ClosePos: Integer;
  V, Next: string;
begin
  Result := '';
  Limit := Length(B);
  if Limit > 1024 then
    Limit := 1024;
  I := 0;
  while I < Limit do
  begin
    if PrescanByte(B, I) <> Ord('<') then
    begin
      Inc(I);
      Continue;
    end;
    if PrescanMatchCI(B, I, Limit, '<!--') then
    begin
      ClosePos := -1;
      P := I + 4;
      while P + 2 < Limit do
      begin
        if PrescanMatchCI(B, P, Limit, '-->') then
        begin
          ClosePos := P;
          Break;
        end;
        Inc(P);
      end;
      if ClosePos < 0 then
        Exit;
      I := ClosePos + 3;
      Continue;
    end;
    Next := '';
    if I + 1 < Limit then
      Next := Char(PrescanByte(B, I + 1));
    if (Next = '!') or (Next = '/') or (Next = '?') then
    begin
      Inc(I);
      while (I < Limit) and (PrescanByte(B, I) <> Ord('>')) do
        Inc(I);
      Inc(I);
      Continue;
    end;
    if PrescanMatchCI(B, I + 1, Limit, 'meta') and (I + 5 < Limit) and
       (PrescanIsSpace(PrescanByte(B, I + 5)) or (PrescanByte(B, I + 5) = Ord('/'))) then
    begin
      if PrescanTagAttr(B, I + 5, Limit, 'charset', V) then
      begin
        Result := PrescanLabel(V);
        if Result <> '' then
          Exit;
      end;
      if PrescanTagAttr(B, I + 5, Limit, 'http-equiv', V) and SameText(Trim(V), 'content-type') and
         PrescanTagAttr(B, I + 5, Limit, 'content', V) then
      begin
        var Lower := LowerCase(V);
        var At := Pos('charset', Lower);
        if At > 0 then
        begin
          var Rest := Copy(V, At + Length('charset'), MaxInt);
          Rest := TrimLeft(Rest);
          if Rest.StartsWith('=') then
          begin
            Rest := TrimLeft(Copy(Rest, 2, MaxInt));
            var EndPos := 1;
            while (EndPos <= Length(Rest)) and not CharInSet(Rest[EndPos], [';', ' ', #9, #10, #13, '"', '''']) do
              Inc(EndPos);
            Result := PrescanLabel(Copy(Rest, 1, EndPos - 1));
            if Result <> '' then
              Exit;
          end;
        end;
      end;
      Inc(I);
      while (I < Limit) and (PrescanByte(B, I) <> Ord('>')) do
        Inc(I);
      Inc(I);
      Continue;
    end;
    Inc(I);
  end;
end;

function PrescanXmlCharset(const B: TBytes): string;
var
  Limit: Integer;
  V: string;
begin
  Result := '';
  Limit := Length(B);
  if Limit > 1024 then
    Limit := 1024;
  if PrescanMatchCI(B, 0, Limit, '<?xml') and
     PrescanTagAttr(B, 5, Limit, 'encoding', V) then
    Result := PrescanLabel(V);
end;

{ ---------- TGpResource ---------- }

function TGpResource.Essence: string;
begin
  Result := MimeType.Essence;
end;

function TGpResource.Charset: string;
var
  Enc: TGpTextEncoding;
  BomLen: Integer;
begin
  { BOM wins (TryDecodeText decodes by BOM); then the Content-Type
    charset parameter; then HTML meta / XML declaration prescan;
    then the MIME default. }
  if TGpTextEncoding.DetectBom(Body, Enc, BomLen) then
    Exit(Enc.EncodingName);
  Result := MimeType.Charset;
  if Result <> '' then
    Exit;
  if IsHtmlMime(MimeType) then
  begin
    Result := PrescanHtmlCharset(Body);
    if Result <> '' then
      Exit;
  end;
  if IsXmlMimeType(MimeType) then
  begin
    Result := PrescanXmlCharset(Body);
    if Result <> '' then
      Exit;
  end;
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
    Result := TGpMimeType.Parse('video/webm')
  else if Ext = '.xhtml' then
    Result := TGpMimeType.Parse('application/xhtml+xml')
  else if Ext = '.csv' then
    Result := TGpMimeType.Parse('text/csv')
  else if Ext = '.md' then
    Result := TGpMimeType.Parse('text/markdown')
  else if Ext = '.ics' then
    Result := TGpMimeType.Parse('text/calendar')
  else if Ext = '.vcf' then
    Result := TGpMimeType.Parse('text/vcard')
  else if Ext = '.rtf' then
    Result := TGpMimeType.Parse('application/rtf')
  else if Ext = '.yaml' then
    Result := TGpMimeType.Parse('application/yaml')
  else if Ext = '.yml' then
    Result := TGpMimeType.Parse('application/yaml')
  else if Ext = '.webmanifest' then
    Result := TGpMimeType.Parse('application/manifest+json')
  else if Ext = '.jsonld' then
    Result := TGpMimeType.Parse('application/ld+json')
  else if Ext = '.zip' then
    Result := TGpMimeType.Parse('application/zip')
  else if Ext = '.gz' then
    Result := TGpMimeType.Parse('application/gzip')
  else if Ext = '.tar' then
    Result := TGpMimeType.Parse('application/x-tar')
  else if Ext = '.rar' then
    Result := TGpMimeType.Parse('application/vnd.rar')
  else if Ext = '.7z' then
    Result := TGpMimeType.Parse('application/x-7z-compressed')
  else if Ext = '.eot' then
    Result := TGpMimeType.Parse('application/vnd.ms-fontobject')
  else if Ext = '.flac' then
    Result := TGpMimeType.Parse('audio/flac')
  else if Ext = '.ogg' then
    Result := TGpMimeType.Parse('audio/ogg')
  else if Ext = '.m3u8' then
    Result := TGpMimeType.Parse('application/vnd.apple.mpegurl')
  else if (Ext = '.exe') or (Ext = '.dll') then
    Result := TGpMimeType.Parse('application/vnd.microsoft.portable-executable')
  else if (Ext = '.tif') or (Ext = '.tiff') then
    Result := TGpMimeType.Parse('image/tiff')
  else if Ext = '.cur' then
    Result := TGpMimeType.Parse('image/x-icon')
  else if (Ext = '.mpg') or (Ext = '.mpeg') then
    Result := TGpMimeType.Parse('video/mpeg')
  else if Ext = '.mov' then
    Result := TGpMimeType.Parse('video/quicktime')
  else if Ext = '.avi' then
    Result := TGpMimeType.Parse('video/x-msvideo')
  else if Ext = '.mkv' then
    Result := TGpMimeType.Parse('video/x-matroska')
  else if Ext = '.doc' then
    Result := TGpMimeType.Parse('application/msword')
  else if Ext = '.docx' then
    Result := TGpMimeType.Parse('application/vnd.openxmlformats-officedocument.wordprocessingml.document')
  else if Ext = '.xls' then
    Result := TGpMimeType.Parse('application/vnd.ms-excel')
  else if Ext = '.xlsx' then
    Result := TGpMimeType.Parse('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
  else if Ext = '.ppt' then
    Result := TGpMimeType.Parse('application/vnd.ms-powerpoint')
  else if Ext = '.pptx' then
    Result := TGpMimeType.Parse('application/vnd.openxmlformats-officedocument.presentationml.presentation')
  else if Ext = '.odt' then
    Result := TGpMimeType.Parse('application/vnd.oasis.opendocument.text')
  else if Ext = '.ods' then
    Result := TGpMimeType.Parse('application/vnd.oasis.opendocument.spreadsheet')
  else if Ext = '.odp' then
    Result := TGpMimeType.Parse('application/vnd.oasis.opendocument.presentation')
  else if Ext = '.epub' then
    Result := TGpMimeType.Parse('application/epub+zip');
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
  FUrls := Copy(AUrls);
  FCancellation := ACancellation;
  FClients := TObjectList<TGpHttpClient>.Create(True);
  FNext := 0;
  SetLength(FResults, Length(AUrls));
  SetLength(FReady, Length(AUrls));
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
  TMonitor.Enter(Self);
  try
    FResults[AIndex] := AResult;
    FReady[AIndex] := True;
    TMonitor.PulseAll(Self);
  finally
    TMonitor.Exit(Self);
  end;
end;

function TGpLoaderWork.UrlAt(const AIndex: Integer): string;
begin
  Result := FUrls[AIndex];
end;

function TGpLoaderWork.Await(AIndex: Integer): TGpLoadResult;
begin
  if (AIndex < 0) or (AIndex >= Length(FResults)) then
    Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadError, 'Invalid load batch index')));
  TMonitor.Enter(Self);
  try
    while not FReady[AIndex] do
    begin
      if TThread.CurrentThread.ThreadID <> MainThreadID then
        TMonitor.Wait(Self, INFINITE)
      else if not TMonitor.Wait(Self, 15) then
      begin
        // As with TThread.WaitFor, allow a transport's synchronized callback
        // to finish without holding the result lock.
        TMonitor.Exit(Self);
        try
          CheckSynchronize;
        finally
          TMonitor.Enter(Self);
        end;
      end;
    end;
    Result := FResults[AIndex];
  finally
    TMonitor.Exit(Self);
  end;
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
  FMaxRedirects := CDefaultMaxRedirects;
  FFileMode := gpFileAccessDeny;
  FSinkFactory := ASinkFactory;
  FCookieJar := TGpCookieJar.Create;
  FCache := TGpCache.Create;
  FCookiesEnabled := True;
  FBlobs := TDictionary<string, TGpLoaderBlobEntry>.Create;
  FBlobLock := TCriticalSection.Create;
end;

destructor TGpLoader.Destroy;
begin
  FSinkFactory := nil;
  FBlobLock.Free;
  FBlobs.Free;
  FCache.Free;
  FCookieJar.Free;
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
    begin
      if FCookiesEnabled then
        Result := TGpHttpClient.Create(Sink, FCookieJar, FCache)
      else
        Result := TGpHttpClient.Create(Sink, nil, FCache);
      Result.MaxRedirects := FMaxRedirects;
      Result.CookieAcceptProc := FCookieAcceptProc;
    end;
  except
    Result := nil;
  end;
end;

function TGpLoader.CreateBlob(const ABody: TBytes; const AMimeType: string): string;
var
  Key: string;
  Entry: TGpLoaderBlobEntry;
  Mime: TGpMimeType;
begin
  Entry := Default(TGpLoaderBlobEntry);
  Result := 'blob:loader/' + GuidToString(TGUID.NewGuid);
  Key := LowerCase(Result);
  Entry.Body := Copy(ABody, 0, Length(ABody));
  Entry.MimeType := '';
  if (AMimeType <> '') and TGpMimeType.TryParse(AMimeType, Mime) then
    Entry.MimeType := Mime.Serialize;
  FBlobLock.Acquire;
  try
    FBlobs.Add(Key, Entry);
  finally
    FBlobLock.Release;
  end;
end;

function TGpLoader.RevokeBlob(const AUrl: string): Boolean;
begin
  FBlobLock.Acquire;
  try
    Result := FBlobs.ContainsKey(LowerCase(AUrl));
    if Result then
      FBlobs.Remove(LowerCase(AUrl));
  finally
    FBlobLock.Release;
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
  { No traversal segments (TFile.ReadAllBytes would resolve them). A
    segment ending in '.' or ' ' is also rejected: Win32 file-open trims
    trailing dots/spaces per component, so '.. ' would traverse. }
  for Segment in P.Split(['\', '/']) do
    if (Segment = '..') or
       ((Segment <> '') and ((Segment[Length(Segment)] = '.') or (Segment[Length(Segment)] = ' '))) then
      Exit;
  if HasReservedDeviceSegment(P) then
    Exit;
  Result := True;
end;

class function TGpLoader.CanonicalPath(const APath: string): string;
var
  Handle: THandle;
  Needed, Got: DWORD;
  Buf: TArray<Char>;
begin
  Result := '';
  if APath = '' then
    Exit;
  Handle := CreateFileW(PChar(APath), 0,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil,
    OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  try
    {$WARN SYMBOL_PLATFORM OFF} // This path resolver uses Win32 handles.
    Needed := GetFinalPathNameByHandleW(Handle, nil, 0, 0);
    if Needed = 0 then
      Exit;
    SetLength(Buf, Needed + 1);
    Got := GetFinalPathNameByHandleW(Handle, PChar(Buf), Length(Buf), 0);
    {$WARN SYMBOL_PLATFORM DEFAULT}
    if Got = 0 then
      Exit;
    SetLength(Buf, Got);
    Result := string.Create(Buf);
  finally
    CloseHandle(Handle);
  end;
  { Strip the extended-length prefix: \\?\C:\... or \\?\UNC\host\share\... }
  if (Length(Result) >= 4) and (Copy(Result, 1, 4) = '\\?\') then
  begin
    if (Length(Result) >= 8) and SameText(Copy(Result, 5, 4), 'UNC\') then
      Result := '\\' + Copy(Result, 9, MaxInt)
    else
      Result := Copy(Result, 5, MaxInt);
  end;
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
  Result := Copy(FFileRoots);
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
  Options: TGpMimeSniffOptions;
  SniffBytes: TBytes;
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
  Options := Default(TGpMimeSniffOptions);
  Options.Context := gpSniffBrowsingContext;
  { The Apache-bug flag (§5.1) applies only to HTTP-retrieved resources. }
  Options.CheckForApacheBug := (ASource = grsNetwork) and
    IsApacheBugSuppliedType(Supplied);
  SniffBytes := AResponse.Body;
  { A UTF-8 BOM is stripped before HTML sniffing (the §7.1 patterns do not
    skip it); the body itself is kept intact above. }
  if (Length(SniffBytes) >= 3) and (SniffBytes[0] = $EF) and
     (SniffBytes[1] = $BB) and (SniffBytes[2] = $BF) then
    SniffBytes := Copy(SniffBytes, 3, Length(SniffBytes) - 3);
  Resolved := SniffResponse(Supplied, SniffBytes, Options);
  if Resolved = '' then
    Resolved := 'application/octet-stream';
  Resource.MimeType := TGpMimeType.Parse(Resolved);
  Result := TGpLoadResult.Ok(Resource);
end;

function TGpLoader.LoadBlob(const AUrl: string; const ARequested: TGpUrl): TGpLoadResult;
var
  Entry: TGpLoaderBlobEntry;
  BodyCopy: TBytes;
  Response: TGpResponse;
begin
  Result := Default(TGpLoadResult);
  FBlobLock.Acquire;
  try
    if not FBlobs.TryGetValue(LowerCase(AUrl), Entry) then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadNotFound, 'Blob not found: ' + AUrl)));
    BodyCopy := Copy(Entry.Body, 0, Length(Entry.Body));
  finally
    FBlobLock.Release;
  end;
  Response := Default(TGpResponse);
  Response.StatusCode := 200;
  Response.StatusText := 'OK';
  Response.Url := ARequested;
  Response.Body := BodyCopy;
  Response.Headers := Default(TGpHeaders);
  if Entry.MimeType <> '' then
    Response.Headers.Add('Content-Type', Entry.MimeType);
  Response.Headers.Add('Content-Length', IntToStr(Length(BodyCopy)));
  Result := BuildResource(ARequested, Response, grsBlob);
end;

function TGpLoader.LoadFile(const AUrl: TGpUrl;
  const ACancellation: TGpCancellation; const AOnChunk: TGpLoadChunkProc;
  const AChunkSize: Integer): TGpLoadResult;
var
  Path, Canonical, Root, CanonRoot: string;
  CanonicalOk: Boolean;
  Data, Buffer: TBytes;
  Stream: TFileStream;
  ReadBufSize, N: Integer;
  Total: Int64;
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

    { Symlink/junction escapes: the resolved final path must stay under
      a resolved root (fail closed when it cannot be resolved). }
    Canonical := CanonicalPath(Path);
    CanonicalOk := False;
    if Canonical <> '' then
      for Root in FFileRoots do
      begin
        // Drive-letter roots are stored slashless ('C:'); canonicalize
        // 'C:\' instead - 'C:' alone resolves drive-relative to the
        // process cwd (53 file: navigation fix).
        if (Length(Root) = 2) and (Root[2] = ':') then
          CanonRoot := CanonicalPath(Root + '\')
        else
          CanonRoot := CanonicalPath(Root);
        // Prefix-compare against the slashless root ('C:' + separator).
        if CanonRoot <> '' then
          CanonRoot := ExcludeTrailingPathDelimiter(CanonRoot);
        if (CanonRoot <> '') and
           (SameText(Canonical, CanonRoot) or
            ((Length(Canonical) > Length(CanonRoot)) and
             SameText(Copy(Canonical, 1, Length(CanonRoot)), CanonRoot) and
             CharInSet(Canonical[Length(CanonRoot) + 1], ['\', '/']))) then
        begin
          CanonicalOk := True;
          Break;
        end;
      end;
    if not CanonicalOk then
      Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadForbidden,
        'File resolves outside allowed roots: ' + Path)));

    ReadBufSize := AChunkSize;
    if ReadBufSize <= 0 then
      ReadBufSize := 262144;
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if (FMaxResourceBytes > 0) and (Stream.Size > FMaxResourceBytes) then
        Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadTooLarge,
          Format('File exceeds %d bytes: %s', [FMaxResourceBytes, Path]))));
      SetLength(Buffer, ReadBufSize);
      if Stream.Size > 0 then
        SetLength(Data, Integer(Stream.Size));
      Total := 0;
      while True do
      begin
        if (ACancellation <> nil) and ACancellation.IsCancelled then
          Exit(TGpLoadResult.Err(
            TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + Path)));
        N := Stream.Read(Buffer[0], ReadBufSize);
        if N = 0 then
          Break;
        Inc(Total, N);
        if (FMaxResourceBytes > 0) and (Total > FMaxResourceBytes) then
          Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadTooLarge,
            Format('File exceeds %d bytes: %s', [FMaxResourceBytes, Path]))));
        if Total > Length(Data) then
          SetLength(Data, Integer(Total));
        Move(Buffer[0], Data[Total - N], N);
        if Assigned(AOnChunk) then
          AOnChunk(Copy(Buffer, 0, N));
      end;
      SetLength(Data, Integer(Total));
    finally
      Stream.Free;
    end;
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

function TGpLoader.DeliverBody(const ABody: TBytes; const ACancellation: TGpCancellation;
  const AUrl: string; const AOnChunk: TGpLoadChunkProc; const AChunkSize: Integer): Boolean;
var
  SliceSize, Offset, N: Integer;
begin
  Result := True;
  if not Assigned(AOnChunk) or (Length(ABody) = 0) then
    Exit;
  SliceSize := AChunkSize;
  if SliceSize <= 0 then
    SliceSize := Length(ABody);
  Offset := 0;
  while Offset < Length(ABody) do
  begin
    if (ACancellation <> nil) and ACancellation.IsCancelled then
      Exit(False);
    N := SliceSize;
    if Offset + N > Length(ABody) then
      N := Length(ABody) - Offset;
    AOnChunk(Copy(ABody, Offset, N));
    Inc(Offset, N);
  end;
end;

function TGpLoader.LoadOne(const AUrl: string;
  const ACancellation: TGpCancellation;
  const AClient: TGpHttpClient; const AOnChunk: TGpLoadChunkProc;
  const AChunkSize: Integer; const ACorsOrigin: string): TGpLoadResult;
var
  Url: TGpUrl;
  Source: TGpResourceSource;
  Request: TGpRequest;
  Sent: TGpResult<TGpResponse, TGpNetError>;
  Response: TGpResponse;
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
    Exit(LoadFile(Url, ACancellation, AOnChunk, AChunkSize));

  if Url.IsData then
    Source := grsData
  else if Url.IsHttp or Url.IsHttps then
    Source := grsNetwork
  else if Url.IsAbout then
  begin
    if not (SameText(Url.Path, 'blank') or SameText(Url.Opaque, 'blank')) then
      Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadUnsupportedScheme,
        'Unsupported about: URL: ' + AUrl)));
    Response := Default(TGpResponse);
    Response.StatusCode := 200;
    Response.StatusText := 'OK';
    Response.Url := Url;
    Response.Headers := Default(TGpHeaders);
    Response.Headers.Add('Content-Type', 'text/html');
    Response.Headers.Add('Content-Length', '0');
    Result := BuildResource(Url, Response, grsAbout);
    Exit(Result);
  end
  else if Url.SchemeKind = gpUrlSchemeBlob then
  begin
    Result := LoadBlob(AUrl, Url);
    if Result.IsOk and Assigned(AOnChunk) and
       not DeliverBody(Result.Value.Body, ACancellation, AUrl, AOnChunk, AChunkSize) then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + AUrl)));
    Exit(Result);
  end
  else
    { Includes javascript: — a navigational scheme, not a fetchable
      resource (navigation policy belongs to the browsing context). }
    Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadUnsupportedScheme,
      'Unsupported scheme: ' + Url.Scheme)));

  if AClient = nil then
    Exit(TGpLoadResult.Err(
      TGpLoadError.Create(GpLoadError, 'No HTTP sink configured')));

  Request := TGpRequest.GetUrl(Url);
  Request.TimeoutMs := FTimeoutMs;
  Request.CorsOrigin := ACorsOrigin;
  if Assigned(AOnChunk) then
  begin
    { Streaming delivery through an inner cancellation token: the size
      cap and the caller's token both cancel it, and the transport
      observes it between chunks. Transport chunks are re-sliced to
      AChunkSize (when > 0) before reaching the caller's callback. }
    var Inner := TGpCancellation.Create;
    var Pending: TBytes := nil;
    var StreamTotal: Int64 := 0;
    var CapExceeded := False;
    var StreamProc: TGpNetChunkProc := procedure(const AChunk: TBytes)
      begin
        Inc(StreamTotal, Length(AChunk));
        if (FMaxResourceBytes > 0) and (StreamTotal > FMaxResourceBytes) then
        begin
          CapExceeded := True;
          Inner.Cancel;
          Exit;
        end;
        if (ACancellation <> nil) and ACancellation.IsCancelled then
        begin
          Inner.Cancel;
          Exit;
        end;
        if AChunkSize > 0 then
        begin
          var OldLen := Length(Pending);
          SetLength(Pending, OldLen + Length(AChunk));
          if Length(AChunk) > 0 then
            Move(AChunk[0], Pending[OldLen], Length(AChunk));
          while Length(Pending) >= AChunkSize do
          begin
            if (ACancellation <> nil) and ACancellation.IsCancelled then
            begin
              Inner.Cancel;
              Exit;
            end;
            AOnChunk(Copy(Pending, 0, AChunkSize));
            if Length(Pending) > AChunkSize then
              Move(Pending[AChunkSize], Pending[0], Length(Pending) - AChunkSize);
            SetLength(Pending, Length(Pending) - AChunkSize);
          end;
        end
        else
          AOnChunk(AChunk);
      end;
    try
      Request.Cancellation := Inner;
      Sent := AClient.SendStreaming(Request, StreamProc);
    finally
      StreamProc := nil;
      Inner.Free;
    end;
    if CapExceeded then
      Exit(TGpLoadResult.Err(TGpLoadError.Create(GpLoadTooLarge,
        Format('Resource exceeds %d bytes', [FMaxResourceBytes]))));
    if not Sent.IsOk then
      Exit(TGpLoadResult.Err(MapNetError(Sent.Error)));
    if (ACancellation <> nil) and ACancellation.IsCancelled then
      Exit(TGpLoadResult.Err(
        TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + AUrl)));
    Result := BuildResource(Url, Sent.Value, Source);
    if Result.IsOk and (Length(Pending) > 0) then
    begin
      if (ACancellation <> nil) and ACancellation.IsCancelled then
        Exit(TGpLoadResult.Err(
          TGpLoadError.Create(GpLoadCancelled, 'Load cancelled: ' + AUrl)));
      AOnChunk(Copy(Pending, 0, Length(Pending)));
    end;
    Exit(Result);
  end;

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

function TGpLoader.LoadFont(const AUrl, AOrigin: string; AAllowFile: Boolean;
  const ACancellation: TGpCancellation): TBytes;
begin
  Result := nil;
  var Url: TGpUrl;
  if not TGpUrl.TryParse(AUrl, Url) or (Url.UserInfo <> '') or
    not (Url.IsData or Url.IsHttp or Url.IsHttps or (AAllowFile and Url.IsFile)) then Exit;
  var Client := CreateClient;
  try
    var Loaded := LoadOne(AUrl, ACancellation, Client, nil, 0, AOrigin);
    if Loaded.IsOk and (Loaded.Value.StatusCode div 100 = 2) then
      Result := Loaded.Value.Body;
  finally
    Client.Free;
  end;
end;

function TGpLoader.LoadChunked(const AUrl: string;
  const ACancellation: TGpCancellation; const AOnChunk: TGpLoadChunkProc;
  const AChunkSize: Integer): TGpLoadResult;
var
  Client: TGpHttpClient;
begin
  Client := CreateClient;
  try
    Result := LoadOne(AUrl, ACancellation, Client, AOnChunk, AChunkSize);
  finally
    Client.Free;
  end;
end;

constructor TGpLoaderBatch.Create(ALoader: TGpLoader; const AUrls: TArray<string>;
  ACancellation: TGpCancellation; AParallel: Integer);
begin
  inherited Create;
  FWork := TGpLoaderWork.Create(ALoader, AUrls, ACancellation);
  for var I := 1 to AParallel do
    FWork.AddClient(ALoader.CreateClient);
  SetLength(FThreads, AParallel);
  for var I := 0 to High(FThreads) do
    FThreads[I] := TGpLoaderThread.Create(FWork, I);
  for var Thread in FThreads do
  begin
    Thread.Start;
    Inc(FStarted);
  end;
end;

destructor TGpLoaderBatch.Destroy;
begin
  for var I := 0 to FStarted - 1 do
    FThreads[I].WaitFor;
  for var Thread in FThreads do
    Thread.Free;
  FWork.Free;
  inherited;
end;

function TGpLoaderBatch.Await(AIndex: Integer): TGpLoadResult;
begin
  Result := FWork.Await(AIndex);
end;

function TGpLoader.BeginLoadMany(const AUrls: TArray<string>;
  const ACancellation: TGpCancellation;
  const AMaxParallel: Integer): TGpLoadBatch;
var
  Parallel: Integer;
begin
  Parallel := AMaxParallel;
  if Parallel <= 0 then
    Parallel := FMaxParallel;
  if Parallel <= 0 then
    Parallel := 1;
  if Parallel > Length(AUrls) then
    Parallel := Length(AUrls);
  Result := TGpLoaderBatch.Create(Self, AUrls, ACancellation, Parallel);
end;

function TGpLoader.LoadMany(const AUrls: TArray<string>;
  const ACancellation: TGpCancellation;
  const AMaxParallel: Integer): TArray<TGpLoadResult>;
begin
  SetLength(Result, Length(AUrls));
  if Length(AUrls) = 0 then
    Exit;
  var Batch := BeginLoadMany(AUrls, ACancellation, AMaxParallel);
  try
    for var I := 0 to High(Result) do
      Result[I] := Batch.Await(I);
  finally
    Batch.Free;
  end;
end;

end.
