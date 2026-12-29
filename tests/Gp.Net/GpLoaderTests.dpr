{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Loader tests (plan step 20): TGpResource, TGpLoader, error mapping,
// safe file:, parallel loads, cancellation, no hangs.

program GpLoaderTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.Diagnostics, System.IOUtils,
  System.Generics.Collections, System.SyncObjs, Winapi.Windows,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Net in '..\..\src\Gp.Net\Gp.Net.pas',
  Gp.Net.Sink.HttpClient in '..\..\src\Gp.Net\Gp.Net.Sink.HttpClient.pas',
  Gp.Loader in '..\..\src\Gp.Net\Gp.Loader.pas';

type
  TGpMockMode = (mmOk, mmStatus, mmNetError, mmBlock);

  { Counters are shared by all mock sinks of one factory call. }
  TGpMockShared = class
  strict private
    FCalls: Integer;
    FActive: Integer;
    FMaxActive: Integer;
    FInstances: Integer;
    FLock: TCriticalSection;
  public
    Mode: TGpMockMode;
    DelayMs: Integer;
    StatusCode: Integer;
    NetCode: Integer;
    ContentType: string;
    BodyText: string;
    BodyBytes: TBytes;
    SetCookie: string;
    VaryValue: string;
    CacheMaxAge: Integer;
    CacheControlRaw: string;
    RedirectTo: string;
    LastCookieHeader: string;
    constructor Create;
    destructor Destroy; override;
    procedure ResetStats;
    procedure NoteInstance;
    procedure BeginCall;
    procedure EndCall;
    procedure NoteRequest(const ARequest: TGpRequest);
    property Calls: Integer read FCalls;
    property MaxActive: Integer read FMaxActive;
    property Instances: Integer read FInstances;
  end;

  TGpMockSink = class(TInterfacedObject, IGpHttpSink, IGpHttpStreamSink)
  strict private
    FShared: TGpMockShared;
    function PreSend(const ACancellation: TGpCancellation;
      out AResult: TGpResult<TGpResponse, TGpNetError>): Boolean;
    function MakeResponse(const ARequest: TGpRequest; out AResponse: TGpResponse;
      out ABody: TBytes): Boolean;
  public
    constructor Create(const AShared: TGpMockShared);
    function Send(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
    function SendStreaming(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation; const AOnChunk: TGpNetChunkProc)
      : TGpResult<TGpResponse, TGpNetError>;
  end;

  TCancelAfterDelay = class(TThread)
  strict private
    FCancellation: TGpCancellation;
    FDelayMs: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(const ACancellation: TGpCancellation; const ADelayMs: Integer);
  end;

constructor TGpMockShared.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpMockShared.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TGpMockShared.ResetStats;
begin
  FCalls := 0;
  FActive := 0;
  FMaxActive := 0;
  FInstances := 0;
  FLock.Acquire;
  try
    LastCookieHeader := '';
  finally
    FLock.Release;
  end;
end;

procedure TGpMockShared.NoteRequest(const ARequest: TGpRequest);
begin
  FLock.Acquire;
  try
    LastCookieHeader := ARequest.Headers.Get('Cookie');
  finally
    FLock.Release;
  end;
end;

procedure TGpMockShared.NoteInstance;
begin
  TInterlocked.Increment(FInstances);
end;

procedure TGpMockShared.BeginCall;
var
  Active, Observed: Integer;
begin
  TInterlocked.Increment(FCalls);
  Active := TInterlocked.Increment(FActive);
  while True do
  begin
    Observed := FMaxActive;
    if Active <= Observed then
      Break;
    if TInterlocked.CompareExchange(FMaxActive, Active, Observed) = Observed then
      Break;
  end;
end;

procedure TGpMockShared.EndCall;
begin
  TInterlocked.Decrement(FActive);
end;

constructor TGpMockSink.Create(const AShared: TGpMockShared);
begin
  inherited Create;
  FShared := AShared;
end;

function TGpMockSink.PreSend(const ACancellation: TGpCancellation;
  out AResult: TGpResult<TGpResponse, TGpNetError>): Boolean;
var
  Tries: Integer;
begin
  Result := False;
  AResult := Default(TGpResult<TGpResponse, TGpNetError>);
  if FShared.Mode = mmBlock then
  begin
    Tries := 0;
    while True do
    begin
      if (ACancellation <> nil) and ACancellation.IsCancelled then
      begin
        AResult := TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetCancelled, 'mock cancelled'));
        Exit(True);
      end;
      Inc(Tries);
      if Tries > 2000 then
      begin
        AResult := TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetTimeout, 'mock block limit'));
        Exit(True);
      end;
      Sleep(2);
    end;
  end;
  if FShared.DelayMs > 0 then
    Sleep(FShared.DelayMs);
  if FShared.Mode = mmNetError then
  begin
    AResult := TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(FShared.NetCode, 'mock net error'));
    Exit(True);
  end;
end;

function TGpMockSink.MakeResponse(const ARequest: TGpRequest;
  out AResponse: TGpResponse; out ABody: TBytes): Boolean;
begin
  AResponse := Default(TGpResponse);
  AResponse.StatusCode := 200;
  AResponse.StatusText := 'OK';
  AResponse.Url := ARequest.Url;
  AResponse.Headers := Default(TGpHeaders);
  ABody := nil;
  Result := False;
  if (FShared.RedirectTo <> '') and (Pos('/redir', ARequest.Url.Serialize) > 0) then
  begin
    AResponse.StatusCode := 302;
    AResponse.StatusText := 'Found';
    AResponse.Headers.Add('Location', FShared.RedirectTo);
    Exit(True);
  end;
  if FShared.ContentType <> '' then
    AResponse.Headers.Add('Content-Type', FShared.ContentType);
  if FShared.SetCookie <> '' then
    AResponse.Headers.Add('Set-Cookie', FShared.SetCookie);
  if FShared.VaryValue <> '' then
    AResponse.Headers.Add('Vary', FShared.VaryValue);
  if FShared.CacheControlRaw <> '' then
    AResponse.Headers.Add('Cache-Control', FShared.CacheControlRaw)
  else if FShared.CacheMaxAge > 0 then
    AResponse.Headers.Add('Cache-Control', 'max-age=' + IntToStr(FShared.CacheMaxAge));
  if FShared.StatusCode <> 0 then
    AResponse.StatusCode := FShared.StatusCode;
  if Length(FShared.BodyBytes) > 0 then
    ABody := Copy(FShared.BodyBytes)
  else
    ABody := TEncoding.UTF8.GetBytes(FShared.BodyText);
  AResponse.Headers.Add('Content-Length', IntToStr(Length(ABody)));
end;

function TGpMockSink.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Response: TGpResponse;
  ABody: TBytes;
  Pre: TGpResult<TGpResponse, TGpNetError>;
begin
  FShared.BeginCall;
  FShared.NoteRequest(ARequest);
  try
    if PreSend(ACancellation, Pre) then
    begin
      Result := Pre;
      Exit;
    end;

    MakeResponse(ARequest, Response, ABody);
    Response.Body := ABody;
    Result := TGpResult<TGpResponse, TGpNetError>.Ok(Response);
  finally
    FShared.EndCall;
  end;
end;

function TGpMockSink.SendStreaming(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation; const AOnChunk: TGpNetChunkProc)
  : TGpResult<TGpResponse, TGpNetError>;
var
  Response: TGpResponse;
  ABody: TBytes;
  Pre: TGpResult<TGpResponse, TGpNetError>;
  Offset, N: Integer;
begin
  FShared.BeginCall;
  FShared.NoteRequest(ARequest);
  try
    if PreSend(ACancellation, Pre) then
    begin
      Result := Pre;
      Exit;
    end;
    if MakeResponse(ARequest, Response, ABody) then
    begin
      { Redirect: drain silently, no chunks (streaming contract). }
      Result := TGpResult<TGpResponse, TGpNetError>.Ok(Response);
      Exit;
    end;
    Offset := 0;
    while Offset < Length(ABody) do
    begin
      if (ACancellation <> nil) and ACancellation.IsCancelled then
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetCancelled, 'mock cancelled')));
      N := Length(ABody) - Offset;
      if N > 7 then
        N := 7;
      if Assigned(AOnChunk) then
        AOnChunk(Copy(ABody, Offset, N));
      Inc(Offset, N);
    end;
    Result := TGpResult<TGpResponse, TGpNetError>.Ok(Response);
  finally
    FShared.EndCall;
  end;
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

function FileUrl(const APath: string): string;
begin
  Result := 'file:///' + StringReplace(APath, '\', '/', [rfReplaceAll]);
end;

function AllCancelled(const AResults: TArray<TGpLoadResult>): Boolean;
var
  R: TGpLoadResult;
begin
  Result := True;
  for R in AResults do
    if R.IsOk or (R.Error.Code <> GpLoadCancelled) then
      Exit(False);
end;

function RunCmd(const ACmdLine: string): Boolean;
var
  SI: STARTUPINFOW;
  PI: PROCESS_INFORMATION;
  ExitCode: DWORD;
begin
  Result := False;
  ZeroMemory(@SI, SizeOf(SI));
  SI.cb := SizeOf(SI);
  if not CreateProcessW(nil, PChar(ACmdLine), nil, nil, False, 0, nil, nil, SI, PI) then
    Exit;
  WaitForSingleObject(PI.hProcess, 10000);
  GetExitCodeProcess(PI.hProcess, ExitCode);
  CloseHandle(PI.hThread);
  CloseHandle(PI.hProcess);
  Result := ExitCode = 0;
end;

function MakeJunction(const ALink, ATarget: string): Boolean;
begin
  Result := RunCmd('cmd.exe /c mklink /J "' + ALink + '" "' + ATarget + '"') and
    TDirectory.Exists(ALink);
end;

procedure CleanTestDirs(const ARoot, AOutside: string);
var
  Link: string;
begin
  { Unlink junctions first (cmd rmdir removes the link only): recursive
    delete would follow them into their targets. Best-effort: a cleanup
    failure must not abort the test. }
  for Link in [ARoot + '\linkout', ARoot + '\linkin'] do
  begin
    { Unconditional: a broken junction reports Exists=False but still
      occupies the link path. }
    RunCmd('cmd.exe /c rmdir "' + Link + '"');
    try
      if TDirectory.Exists(Link) then
        TDirectory.Delete(Link, False);
    except
    end;
  end;
  try
    if TDirectory.Exists(ARoot) then
      TDirectory.Delete(ARoot, True);
  except
  end;
  try
    if TDirectory.Exists(AOutside) then
      TDirectory.Delete(AOutside, True);
  except
  end;
end;

var
  Shared: TGpMockShared;
  SinkFactory: TGpLoaderSinkFactory;
  Loader: TGpLoader;
  R: TGpLoadResult;
  Res: TGpResource;
  Text: string;
  RootDir, OutsideDir: string;
  HtmlPath, OutsidePath, CssPath: string;
  Results: TArray<TGpLoadResult>;
  Urls: TArray<string>;
  Cancel, PreCancelled: TGpCancellation;
  CancelThread: TCancelAfterDelay;
  Watch: TStopwatch;
  I: Integer;
  AllOk: Boolean;
  ChunkAccum: TBytes;
  ChunkCount: Integer;
  RootsCopy: TArray<string>;
  BlobUrl: string;
  ChunkCancel: TGpCancellation;
begin
  ReportMemoryLeaksOnShutdown := True;

  Shared := TGpMockShared.Create;
  try
    Shared.Mode := mmOk;
    Shared.ContentType := 'text/plain';
    Shared.BodyText := 'mock body';

    SinkFactory :=
      function: IGpHttpSink
      begin
        Shared.NoteInstance;
        Result := TGpMockSink.Create(Shared);
      end;

    Loader := TGpLoader.Create(SinkFactory);
    try
      { ---------- data: ---------- }
      R := Loader.Load('data:text/plain,hello');
      Check(R.IsOk, 'data load ok');
      if R.IsOk then
      begin
        Res := R.Value;
        CheckInt(Ord(Res.Source), Ord(grsData), 'data source');
        CheckInt(Res.StatusCode, 200, 'data status');
        CheckStr(Res.Essence, 'text/plain', 'data essence');
        CheckStr(Res.Charset, 'utf-8', 'data charset');
        Check(Res.TryDecodeText(Text), 'data decode');
        CheckStr(Text, 'hello', 'data text');
        Check(not Res.IsHtml, 'data not html');
        Check(not Res.IsImage, 'data not image');
      end;

      { ---------- default charset by MIME ---------- }
      CheckStr(GpDefaultCharsetForMime(TGpMimeType.Parse('text/html')),
        'windows-1252', 'html default charset');
      CheckStr(GpDefaultCharsetForMime(TGpMimeType.Parse('text/plain')),
        'utf-8', 'plain default charset');
      CheckStr(GpDefaultCharsetForMime(TGpMimeType.Parse('application/json')),
        'utf-8', 'json default charset');
      CheckStr(GpDefaultCharsetForMime(TGpMimeType.Parse('image/png')),
        '', 'image default charset');

      { Extension MIME table (expanded subset). }
      CheckStr(GpMimeTypeForPath('a.csv').Serialize, 'text/csv', 'ext csv');
      CheckStr(GpMimeTypeForPath('a.md').Serialize, 'text/markdown', 'ext md');
      CheckStr(GpMimeTypeForPath('a.yaml').Serialize, 'application/yaml', 'ext yaml');
      CheckStr(GpMimeTypeForPath('a.zip').Serialize, 'application/zip', 'ext zip');
      CheckStr(GpMimeTypeForPath('a.docx').Serialize,
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'ext docx');
      CheckStr(GpMimeTypeForPath('a.epub').Serialize, 'application/epub+zip', 'ext epub');
      CheckStr(GpMimeTypeForPath('a.mkv').Serialize, 'video/x-matroska', 'ext mkv');
      Check(not GpMimeTypeForPath('a.zzzunknown').IsValid, 'ext unknown invalid');

      { ---------- http via mock sink ---------- }
      R := Loader.Load('http://example.test/a');
      Check(R.IsOk, 'mock http ok');
      if R.IsOk then
      begin
        Res := R.Value;
        CheckInt(Ord(Res.Source), Ord(grsNetwork), 'http source');
        CheckInt(Res.StatusCode, 200, 'http status');
        CheckStr(Res.Essence, 'text/plain', 'http essence');
        CheckStr(Res.FinalUrl.Serialize, 'http://example.test/a', 'http final url');
        Check(Res.TryDecodeText(Text), 'http decode');
        CheckStr(Text, 'mock body', 'http body');
      end;

      { Not byte-exact with an Apache-bug value (§5.1), so §7 step 4 does
        not replace the supplied type and drop its parameters. }
      Shared.ContentType := 'text/plain;charset=iso-8859-1';
      R := Loader.Load('http://example.test/latin');
      Check(R.IsOk, 'charset param load ok');
      if R.IsOk then
        CheckStr(R.Value.Charset, 'iso-8859-1', 'charset param');

      { Missing Content-Type -> sniff HTML. }
      Shared.ContentType := '';
      Shared.BodyText := '<!DOCTYPE html><p>x</p>';
      R := Loader.Load('http://example.test/sniff');
      Check(R.IsOk, 'sniff load ok');
      if R.IsOk then
      begin
        CheckStr(R.Value.Essence, 'text/html', 'sniffed html');
        Check(R.Value.IsHtml, 'sniffed is html');
        CheckStr(R.Value.Charset, 'windows-1252', 'html default charset resource');
      end;

      { Missing Content-Type -> sniff PNG signature. }
      SetLength(Shared.BodyBytes, 12);
      Shared.BodyBytes[0] := $89;
      Shared.BodyBytes[1] := $50;
      Shared.BodyBytes[2] := $4E;
      Shared.BodyBytes[3] := $47;
      Shared.BodyBytes[4] := $0D;
      Shared.BodyBytes[5] := $0A;
      Shared.BodyBytes[6] := $1A;
      Shared.BodyBytes[7] := $0A;
      Shared.BodyBytes[8] := $00;
      Shared.BodyBytes[9] := $00;
      Shared.BodyBytes[10] := $00;
      Shared.BodyBytes[11] := $0D;
      R := Loader.Load('http://example.test/image');
      Check(R.IsOk, 'image sniff load ok');
      if R.IsOk then
      begin
        CheckStr(R.Value.Essence, 'image/png', 'sniffed png');
        Check(R.Value.IsImage, 'sniffed is image');
        Check(not R.Value.TryDecodeText(Text), 'image not decodable');
      end;
      { UTF-8 BOM is stripped before HTML sniffing (17.a). }
      Shared.ContentType := '';
      Shared.BodyBytes := TBytes.Create($EF, $BB, $BF) +
        TEncoding.UTF8.GetBytes('<!DOCTYPE html><p>bom sniff</p>');
      R := Loader.Load('http://example.test/bomsniff');
      Check(R.IsOk, 'bom sniff load ok');
      if R.IsOk then
        CheckStr(R.Value.Essence, 'text/html', 'bom sniffed html');

      { HTTP Apache-bug Content-Type: text/binary rules apply (17.a). }
      Shared.ContentType := 'text/plain';
      Shared.BodyBytes := TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10);
      R := Loader.Load('http://example.test/apachebug');
      Check(R.IsOk, 'apache bug load ok');
      if R.IsOk then
        CheckStr(R.Value.Essence, 'application/octet-stream', 'apache bug binary reclassified');

      Shared.BodyBytes := nil;
      Shared.BodyText := 'mock body';
      Shared.ContentType := 'text/plain';

      { ---------- error mapping ---------- }
      R := Loader.Load('not a url');
      Check(not R.IsOk, 'invalid url error');
      CheckInt(R.Error.Code, GpLoadInvalidUrl, 'invalid url code');

      R := Loader.Load('ftp://example.com/');
      Check(not R.IsOk, 'unsupported scheme error');
      CheckInt(R.Error.Code, GpLoadUnsupportedScheme, 'unsupported scheme code');

      Shared.Mode := mmNetError;
      Shared.NetCode := GpNetTimeout;
      R := Loader.Load('http://example.test/timeout');
      CheckInt(R.Error.Code, GpLoadTimeout, 'timeout mapped');
      CheckInt(R.Error.NetCode, GpNetTimeout, 'timeout net code kept');

      Shared.NetCode := GpNetConnectionFailed;
      R := Loader.Load('http://example.test/conn');
      CheckInt(R.Error.Code, GpLoadConnectionFailed, 'connection failed mapped');

      Shared.NetCode := GpNetCancelled;
      R := Loader.Load('http://example.test/cancel');
      CheckInt(R.Error.Code, GpLoadCancelled, 'cancelled mapped');

      Shared.NetCode := GpNetProtocolError;
      R := Loader.Load('http://example.test/protocol');
      CheckInt(R.Error.Code, GpLoadProtocolError, 'protocol error mapped');

      Shared.NetCode := GpNetTooManyRedirects;
      R := Loader.Load('http://example.test/redirects');
      CheckInt(R.Error.Code, GpLoadTooManyRedirects, 'redirects mapped');

      Shared.NetCode := GpNetInvalidUrl;
      R := Loader.Load('http://example.test/badurl');
      CheckInt(R.Error.Code, GpLoadInvalidUrl, 'net invalid url mapped');

      Shared.NetCode := GpNetUnsupportedScheme;
      R := Loader.Load('http://example.test/badscheme');
      CheckInt(R.Error.Code, GpLoadUnsupportedScheme, 'net scheme mapped');

      Shared.NetCode := 99;
      R := Loader.Load('http://example.test/other');
      CheckInt(R.Error.Code, GpLoadError, 'unknown net code generic');

      Shared.Mode := mmStatus;
      Shared.StatusCode := 404;
      R := Loader.Load('http://example.test/missing');
      CheckInt(R.Error.Code, GpLoadHttpStatus, 'http status error');
      CheckInt(R.Error.HttpStatus, 404, 'http status value');

      Shared.Mode := mmOk;
      Shared.StatusCode := 0;

      { ---------- file: policy ---------- }
      RootDir := TPath.Combine(TPath.GetTempPath, 'GpLoaderTests-root');
      OutsideDir := TPath.Combine(TPath.GetTempPath, 'GpLoaderTests-outside');
      CleanTestDirs(RootDir, OutsideDir);
      TDirectory.CreateDirectory(RootDir);
      TDirectory.CreateDirectory(OutsideDir);
      try
        HtmlPath := TPath.Combine(RootDir, 'page.html');
        OutsidePath := TPath.Combine(OutsideDir, 'secret.txt');
        CssPath := TPath.Combine(RootDir, 'style.css');
        TFile.WriteAllBytes(HtmlPath, TEncoding.UTF8.GetBytes('<!DOCTYPE html><p>hi</p>'));
        TFile.WriteAllText(OutsidePath, 'secret');
        TFile.WriteAllBytes(CssPath, TEncoding.UTF8.GetBytes('p{color:red}'));

        { Denied by default. }
        R := Loader.Load(FileUrl(HtmlPath));
        Check(not R.IsOk, 'file denied by default');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file denied code');

        Check(Loader.AddFileRoot(RootDir), 'add file root');
        CheckInt(Length(Loader.FileRoots), 1, 'file root count');
        CheckInt(Ord(Loader.FileAccessMode), Ord(gpFileAccessRoots), 'file mode roots');
        Check(not Loader.AddFileRoot('relative\root'), 'relative root rejected');
        Check(not Loader.AddFileRoot('\\server\share'), 'unc root rejected');
        CheckInt(Length(Loader.FileRoots), 1, 'file root count after rejects');

        R := Loader.Load(FileUrl(HtmlPath));
        Check(R.IsOk, 'file load ok');
        if R.IsOk then
        begin
          Res := R.Value;
          CheckInt(Ord(Res.Source), Ord(grsFile), 'file source');
          CheckInt(Res.StatusCode, 200, 'file status');
          CheckStr(Res.Essence, 'text/html', 'file extension mime');
          Check(Res.TryDecodeText(Text), 'file decode');
          CheckStr(Text, '<!DOCTYPE html><p>hi</p>', 'file text');
        end;

        R := Loader.Load(FileUrl(CssPath));
        Check(R.IsOk, 'file css load ok');
        if R.IsOk then
          CheckStr(R.Value.Essence, 'text/css', 'file css mime');

        R := Loader.Load(FileUrl(OutsidePath));
        Check(not R.IsOk, 'file outside root denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file outside root code');

        R := Loader.Load(FileUrl(TPath.Combine(RootDir, '..\GpLoaderTests-outside\secret.txt')));
        Check(not R.IsOk, 'file traversal denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file traversal code');

        R := Loader.Load(FileUrl(RootDir));
        Check(not R.IsOk, 'file directory rejected');
        CheckInt(R.Error.Code, GpLoadNotFound, 'file directory code');

        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'missing.txt')));
        Check(not R.IsOk, 'file missing error');
        CheckInt(R.Error.Code, GpLoadNotFound, 'file missing code');

        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'CON')));
        Check(not R.IsOk, 'file device name denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file device name code');

        R := Loader.Load(FileUrl(HtmlPath + ':stream'));
        Check(not R.IsOk, 'file alternate data stream denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file ads code');

        Loader.MaxResourceBytes := 4;
        R := Loader.Load(FileUrl(HtmlPath));
        Check(not R.IsOk, 'file too large');
        CheckInt(R.Error.Code, GpLoadTooLarge, 'file too large code');
        Loader.MaxResourceBytes := CDefaultLoadMaxResourceBytes;

        { Unknown extension: sniff. }
        TFile.WriteAllBytes(TPath.Combine(RootDir, 'blob.dat'),
          TEncoding.UTF8.GetBytes('<!DOCTYPE html><p>sniff</p>'));
        TFile.WriteAllBytes(TPath.Combine(RootDir, 'raw.dat'),
          TEncoding.UTF8.GetBytes('plain words'));
        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'blob.dat')));
        Check(R.IsOk, 'file sniff load ok');
        if R.IsOk then
          CheckStr(R.Value.Essence, 'text/html', 'file sniffed html');
        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'raw.dat')));
        Check(R.IsOk, 'file unknown load ok');
        if R.IsOk then
          { §7.1: text with no binary data bytes is text/plain. }
          CheckStr(R.Value.Essence, 'text/plain', 'file unknown mime');

        { ---------- lexical path checks ---------- }
        Check(TGpLoader.IsSafeFilePath(HtmlPath), 'safe path absolute');
        Check(not TGpLoader.IsSafeFilePath(''), 'safe path empty');
        Check(not TGpLoader.IsSafeFilePath('relative\file.txt'), 'safe path relative');
        Check(not TGpLoader.IsSafeFilePath('\\server\share\file.txt'), 'safe path unc');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\..\x.txt'), 'safe path traversal');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\CON.txt'), 'safe path device');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\com1'), 'safe path com1');
        Check(not TGpLoader.IsSafeFilePath(HtmlPath + ':stream'), 'safe path ads');
        Check(not TGpLoader.IsSafeFilePath('C:'), 'safe path bare drive');

        { Trailing dot/space segments: Win32 trims them per component, so
          '.. ' would traverse even though GetFullPath keeps it under
          the root. Both spellings must be forbidden. }
        R := Loader.Load(FileUrl(RootDir + '\.. \GpLoaderTests-outside\secret.txt'));
        Check(not R.IsOk, 'file dotdot-space traversal denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file dotdot-space code');
        R := Loader.Load(FileUrl(RootDir + '\...\GpLoaderTests-outside\secret.txt'));
        Check(not R.IsOk, 'file dotdotdot traversal denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'file dotdotdot code');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\.. \x.txt'), 'safe path dotdot-space');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\file.txt.'), 'safe path trailing dot');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\file.txt '), 'safe path trailing space');
        Check(not TGpLoader.IsSafeFilePath(RootDir + '\.\file.txt'), 'safe path dot segment');

        { Canonical (symlink/junction-resolved) paths. }
        CheckStr(TGpLoader.CanonicalPath(RootDir + '\missing-xyz.txt'), '', 'canonical missing empty');
        Check(TGpLoader.CanonicalPath(HtmlPath) <> '', 'canonical existing resolves');
        Check(MakeJunction(TPath.Combine(RootDir, 'linkout'), OutsideDir), 'junction out created');
        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'linkout\secret.txt')));
        Check(not R.IsOk, 'junction escape denied');
        CheckInt(R.Error.Code, GpLoadForbidden, 'junction escape code');
        TDirectory.CreateDirectory(TPath.Combine(RootDir, 'in-sub'));
        TFile.WriteAllText(TPath.Combine(RootDir, 'in-sub\inner.txt'), 'inner');
        Check(MakeJunction(TPath.Combine(RootDir, 'linkin'), TPath.Combine(RootDir, 'in-sub')), 'junction in created');
        R := Loader.Load(FileUrl(TPath.Combine(RootDir, 'linkin\inner.txt')));
        Check(R.IsOk, 'junction inside root allowed');
        if R.IsOk then
        begin
          Check(R.Value.TryDecodeText(Text), 'junction inside decode');
          CheckStr(Text, 'inner', 'junction inside text');
        end;

        { FileRoots returns a copy: mutating it must not affect the loader. }
        RootsCopy := Loader.FileRoots;
        Check(Length(RootsCopy) > 0, 'file roots copy present');
        RootsCopy[0] := 'X:\bogus';
        Check(not SameText(Loader.FileRoots[0], 'X:\bogus'), 'file roots copy isolated');

        { ---------- parallel ---------- }
        Shared.ResetStats;
        Shared.Mode := mmOk;
        Shared.DelayMs := 200;
        Shared.ContentType := 'text/plain';
        Shared.BodyText := 'p';
        Urls := TArray<string>.Create('http://example.test/p1',
          'http://example.test/p2', 'http://example.test/p3',
          'http://example.test/p4', 'http://example.test/p5',
          'http://example.test/p6');
        Watch := TStopwatch.StartNew;
        Results := Loader.LoadMany(Urls, nil, 3);
        Watch.Stop;
        CheckInt(Length(Results), 6, 'parallel result count');
        AllOk := True;
        for I := 0 to High(Results) do
          if not Results[I].IsOk then
            AllOk := False;
        Check(AllOk, 'parallel all ok');
        Check(Shared.MaxActive >= 2, 'parallel observed concurrency');
        Check(Shared.MaxActive <= 3, 'parallel bounded concurrency');
        CheckInt(Shared.Instances, 3, 'parallel sink instances');
        Check(Watch.ElapsedMilliseconds < 1000, 'parallel faster than serial');

        { Mixed sources in one parallel batch. }
        Shared.DelayMs := 0;
        Urls := TArray<string>.Create('data:text/plain,a', FileUrl(HtmlPath),
          'http://example.test/mix');
        Results := Loader.LoadMany(Urls, nil, 0);
        CheckInt(Length(Results), 3, 'mixed result count');
        Check(Results[0].IsOk and (Results[0].Value.Source = grsData), 'mixed data source');
        Check(Results[1].IsOk and (Results[1].Value.Source = grsFile), 'mixed file source');
        Check(Results[2].IsOk and (Results[2].Value.Source = grsNetwork), 'mixed net source');

        { ---------- cancellation ---------- }
        Shared.ResetStats;
        Shared.Mode := mmBlock;
        Cancel := TGpCancellation.Create;
        try
          CancelThread := TCancelAfterDelay.Create(Cancel, 150);
          Watch := TStopwatch.StartNew;
          CancelThread.Start;
          try
            Urls := TArray<string>.Create('http://example.test/c1',
              'http://example.test/c2', 'http://example.test/c3',
              'http://example.test/c4');
            Results := Loader.LoadMany(Urls, Cancel, 2);
            Watch.Stop;
          finally
            CancelThread.WaitFor;
            CancelThread.Free;
          end;
          CheckInt(Length(Results), 4, 'cancelled result count');
          Check(AllCancelled(Results), 'cancelled all results');
          Check(Watch.ElapsedMilliseconds < 5000, 'cancellation no hang');
        finally
          Cancel.Free;
        end;

        { Pre-cancelled: no sink call, returns promptly. }
        Shared.ResetStats;
        PreCancelled := TGpCancellation.Create;
        try
          PreCancelled.Cancel;
          Watch := TStopwatch.StartNew;
          Urls := TArray<string>.Create('http://example.test/x1',
            'http://example.test/x2');
          Results := Loader.LoadMany(Urls, PreCancelled, 2);
          Watch.Stop;
          CheckInt(Shared.Calls, 0, 'pre-cancelled no sink calls');
          Check(AllCancelled(Results), 'pre-cancelled results');
          Check(Watch.ElapsedMilliseconds < 1000, 'pre-cancelled no hang');

          R := Loader.Load('data:text/plain,x', PreCancelled);
          Check(not R.IsOk, 'single pre-cancelled error');
          CheckInt(R.Error.Code, GpLoadCancelled, 'single pre-cancelled code');
        finally
          PreCancelled.Free;
        end;

        { ---------- about: / blob: / javascript: / invalid ---------- }
        Shared.Mode := mmOk;
        Shared.DelayMs := 0;
        Shared.ContentType := 'text/plain';
        Shared.BodyText := 'mock body';
        Shared.SetCookie := '';
        Shared.CacheMaxAge := 0;
        Shared.CacheControlRaw := '';
        Shared.RedirectTo := '';
        Shared.BodyBytes := nil;
        R := Loader.Load('about:blank');
        Check(R.IsOk, 'about blank ok');
        if R.IsOk then
        begin
          CheckInt(Ord(R.Value.Source), Ord(grsAbout), 'about blank source');
          CheckStr(R.Value.Essence, 'text/html', 'about blank mime');
          CheckInt(Length(R.Value.Body), 0, 'about blank empty');
          Check(R.Value.IsHtml, 'about blank is html');
        end;
        R := Loader.Load('about:config');
        CheckInt(R.Error.Code, GpLoadUnsupportedScheme, 'about config unsupported');
        R := Loader.Load('javascript:alert(1)');
        CheckInt(R.Error.Code, GpLoadUnsupportedScheme, 'javascript unsupported');
        R := Loader.Load('');
        CheckInt(R.Error.Code, GpLoadInvalidUrl, 'empty url invalid');
        R := Loader.Load('data:text/plain');
        CheckInt(R.Error.Code, GpLoadProtocolError, 'malformed data url protocol error');

        BlobUrl := Loader.CreateBlob(TEncoding.UTF8.GetBytes('blobby'), 'text/plain');
        Check(BlobUrl <> '', 'blob url created');
        R := Loader.Load(BlobUrl);
        Check(R.IsOk, 'blob load ok');
        if R.IsOk then
        begin
          CheckInt(Ord(R.Value.Source), Ord(grsBlob), 'blob source');
          CheckStr(R.Value.Essence, 'text/plain', 'blob mime');
          Check(R.Value.TryDecodeText(Text), 'blob decode');
          CheckStr(Text, 'blobby', 'blob text');
        end;
        Check(Loader.RevokeBlob(BlobUrl), 'blob revoke');
        R := Loader.Load(BlobUrl);
        CheckInt(R.Error.Code, GpLoadNotFound, 'revoked blob not found');
        Check(not Loader.RevokeBlob(BlobUrl), 'revoke unknown blob false');
        { Blob without a MIME type is sniffed on load. }
        BlobUrl := Loader.CreateBlob(TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), '');
        R := Loader.Load(BlobUrl);
        Check(R.IsOk and (R.Value.Essence = 'image/png'), 'blob sniffed png');
        Check(Loader.RevokeBlob(BlobUrl), 'blob sniff revoke');

        { ---------- charset: BOM and prescan ---------- }
        Shared.ContentType := 'text/html';
        Shared.BodyBytes := TBytes.Create($EF, $BB, $BF) +
          TEncoding.UTF8.GetBytes('<meta charset="windows-1252"><p>h' + #$E9 + 'llo</p>');
        R := Loader.Load('http://example.test/bom');
        Check(R.IsOk, 'bom load ok');
        if R.IsOk then
        begin
          CheckStr(R.Value.Charset, 'utf-8', 'bom charset wins');
          Check(R.Value.TryDecodeText(Text), 'bom decode');
          CheckStr(Text, '<meta charset="windows-1252"><p>h' + #$E9 + 'llo</p>', 'bom text');
        end;
        Shared.BodyBytes := TEncoding.UTF8.GetBytes('<meta charset="iso-8859-1"><p>caf') +
          TBytes.Create($E9) + TEncoding.UTF8.GetBytes('</p>');
        R := Loader.Load('http://example.test/meta1');
        Check(R.IsOk, 'meta load ok');
        if R.IsOk then
        begin
          CheckStr(R.Value.Charset, 'iso-8859-1', 'meta charset prescan');
          Check(R.Value.TryDecodeText(Text), 'meta decode');
          CheckStr(Text, '<meta charset="iso-8859-1"><p>caf' + #$E9 + '</p>', 'meta text');
        end;
        Shared.BodyText := '<!-- <meta charset="iso-8859-1"> --><meta charset="utf-8"><p>x</p>';
        Shared.BodyBytes := nil;
        R := Loader.Load('http://example.test/meta2');
        Check(R.IsOk and (R.Value.Charset = 'utf-8'), 'meta in comment skipped');
        Shared.BodyText := StringOfChar('a', 1100) + '<meta charset="iso-8859-1">';
        R := Loader.Load('http://example.test/meta3');
        Check(R.IsOk and (R.Value.Charset = 'windows-1252'), 'meta beyond 1024 ignored');
        Shared.ContentType := 'text/html; charset=utf-8';
        Shared.BodyText := '<meta charset="iso-8859-1"><p>x</p>';
        R := Loader.Load('http://example.test/meta4');
        Check(R.IsOk and (R.Value.Charset = 'utf-8'), 'charset param wins over meta');
        Shared.ContentType := 'application/xml';
        Shared.BodyBytes := TEncoding.UTF8.GetBytes('<?xml version="1.0" encoding="iso-8859-1"?><x>caf') +
          TBytes.Create($E9) + TEncoding.UTF8.GetBytes('</x>');
        R := Loader.Load('http://example.test/xmlmeta');
        Check(R.IsOk and (R.Value.Charset = 'iso-8859-1'), 'xml encoding prescan');
        Shared.BodyBytes := nil;
        Shared.ContentType := 'text/plain';
        Shared.BodyText := 'mock body';

        { ---------- shared cookies ---------- }
        Loader.CookieJar.Clear;
        Shared.SetCookie := 'sid=abc; Path=/';
        R := Loader.Load('http://example.test/cookie1');
        Check(R.IsOk, 'cookie first load');
        Check(Loader.CookieJar.Count >= 1, 'cookie stored in shared jar');
        Shared.SetCookie := '';
        R := Loader.Load('http://example.test/cookie2');
        Check(R.IsOk, 'cookie second load');
        Check(Pos('sid=abc', Shared.LastCookieHeader) > 0, 'cookie sent on later load');
        Loader.CookieJar.Clear;
        R := Loader.Load('http://example.test/cookie3');
        Check(R.IsOk and (Shared.LastCookieHeader = ''), 'cleared jar sends no cookie');
        { Parallel workers share the thread-safe jar. }
        Shared.SetCookie := 'par=1; Path=/';
        Urls := TArray<string>.Create('http://example.test/par1',
          'http://example.test/par2', 'http://example.test/par3',
          'http://example.test/par4', 'http://example.test/par5',
          'http://example.test/par6');
        Results := Loader.LoadMany(Urls, nil, 3);
        AllOk := True;
        for I := 0 to High(Results) do
          if not Results[I].IsOk then
            AllOk := False;
        Check(AllOk, 'parallel cookie loads ok');
        Check(Loader.CookieJar.Count >= 1, 'parallel cookie stored');
        Shared.SetCookie := '';

        { Cookie accept policy: rejected cookies are not stored. }
        Loader.CookieJar.Clear;
        Loader.CookieAcceptProc := function(const ACookie: TGpCookie; const AUrl: TGpUrl): Boolean
          begin
            Result := ACookie.Name <> 'blocked';
          end;
        Shared.SetCookie := 'blocked=1; Path=/';
        R := Loader.Load('http://example.test/policy1');
        Check(R.IsOk, 'cookie policy load');
        CheckInt(Loader.CookieJar.Count, 0, 'rejected cookie not stored');
        Shared.SetCookie := 'allowed=1; Path=/';
        R := Loader.Load('http://example.test/policy2');
        Check(R.IsOk, 'cookie policy allowed load');
        Check(Loader.CookieJar.Count >= 1, 'allowed cookie stored');
        Loader.CookieAcceptProc := nil;
        Loader.CookieJar.Clear;
        { Cookies disabled: nothing persists between loads. }
        Loader.CookiesEnabled := False;
        Shared.SetCookie := 'off=1; Path=/';
        R := Loader.Load('http://example.test/policy3');
        Check(R.IsOk, 'cookies disabled load');
        CheckInt(Loader.CookieJar.Count, 0, 'disabled cookies not stored');
        Shared.SetCookie := '';
        R := Loader.Load('http://example.test/policy4');
        Check(R.IsOk and (Shared.LastCookieHeader = ''), 'disabled cookies not sent');
        Loader.CookiesEnabled := True;

        { ---------- shared cache ---------- }
        Shared.CacheMaxAge := 60;
        Shared.BodyText := 'cached-body';
        Shared.ResetStats;
        R := Loader.Load('http://example.test/cacheme');
        Check(R.IsOk, 'cache first load');
        CheckInt(Shared.Calls, 1, 'cache first call count');
        R := Loader.Load('http://example.test/cacheme');
        Check(R.IsOk, 'cache second load');
        CheckInt(Shared.Calls, 1, 'cache hit skips sink');
        Check(Loader.Cache.Count >= 1, 'cache shared count');
        Shared.CacheControlRaw := 'no-store';
        Shared.CacheMaxAge := 0;
        R := Loader.Load('http://example.test/nostore');
        Check(R.IsOk, 'no-store first');
        var CallsAfterNoStore1 := Shared.Calls;
        R := Loader.Load('http://example.test/nostore');
        Check(R.IsOk, 'no-store second');
        CheckInt(Shared.Calls, CallsAfterNoStore1 + 1, 'no-store not cached');
        Shared.CacheControlRaw := '';
        Loader.Cache.Clear;
        R := Loader.Load('http://example.test/cacheme');
        Check(R.IsOk, 'cache after clear load');
        CheckInt(Shared.Calls, CallsAfterNoStore1 + 2, 'cleared cache misses');
        { Vary responses are never cached (conservative correctness). }
        Shared.CacheMaxAge := 60;
        Shared.VaryValue := 'Accept-Language';
        R := Loader.Load('http://example.test/varyme');
        Check(R.IsOk, 'vary first load');
        var CallsAfterVary1 := Shared.Calls;
        R := Loader.Load('http://example.test/varyme');
        Check(R.IsOk, 'vary second load');
        CheckInt(Shared.Calls, CallsAfterVary1 + 1, 'vary response not cached');
        Shared.VaryValue := '';
        { Set-Cookie responses are not cached (but the cookie is stored). }
        Shared.SetCookie := 'vc=1; Path=/';
        R := Loader.Load('http://example.test/cookcache');
        Check(R.IsOk, 'cookcache first load');
        var CallsAfterCook1 := Shared.Calls;
        R := Loader.Load('http://example.test/cookcache');
        Check(R.IsOk, 'cookcache second load');
        CheckInt(Shared.Calls, CallsAfterCook1 + 1, 'set-cookie response not cached');
        Shared.SetCookie := '';
        Shared.CacheMaxAge := 0;
        Loader.CookieJar.Clear;

        { ---------- redirects and loader redirect policy ---------- }
        Shared.RedirectTo := '/final';
        Shared.BodyText := 'final-body';
        Shared.CacheMaxAge := 0;
        R := Loader.Load('http://example.test/redir');
        Check(R.IsOk, 'redirect load ok');
        if R.IsOk then
        begin
          CheckStr(R.Value.FinalUrl.Serialize, 'http://example.test/final', 'redirect final url');
          Check(R.Value.TryDecodeText(Text), 'redirect decode');
          CheckStr(Text, 'final-body', 'redirect body');
        end;
        Loader.MaxRedirects := 0;
        R := Loader.Load('http://example.test/redir');
        CheckInt(R.Error.Code, GpLoadTooManyRedirects, 'loader max redirects 0');
        CheckInt(R.Error.NetCode, GpNetTooManyRedirects, 'redirect net code kept');
        Loader.MaxRedirects := CDefaultMaxRedirects;

        { ---------- oversize over http ---------- }
        Loader.MaxResourceBytes := 4;
        R := Loader.Load('http://example.test/big1');
        CheckInt(R.Error.Code, GpLoadTooLarge, 'http too large');
        Loader.MaxResourceBytes := CDefaultLoadMaxResourceBytes;
        Shared.RedirectTo := '';

        { ---------- LoadChunked ---------- }
        ChunkAccum := nil;
        ChunkCount := 0;
        R := Loader.LoadChunked('data:text/plain,' + StringOfChar('a', 1000), nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
            var OldLen := Length(ChunkAccum);
            SetLength(ChunkAccum, OldLen + Length(AChunk));
            Move(AChunk[0], ChunkAccum[OldLen], Length(AChunk));
          end, 100);
        Check(R.IsOk, 'chunked data ok');
        CheckInt(ChunkCount, 10, 'chunked data count');
        CheckInt(Length(ChunkAccum), 1000, 'chunked data length');
        Check((Length(ChunkAccum) > 0) and (ChunkAccum[0] = Ord('a')) and
          (ChunkAccum[High(ChunkAccum)] = Ord('a')), 'chunked data content');
        ChunkAccum := nil;
        ChunkCount := 0;
        R := Loader.LoadChunked(FileUrl(HtmlPath), nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
            var OldLenF := Length(ChunkAccum);
            SetLength(ChunkAccum, OldLenF + Length(AChunk));
            Move(AChunk[0], ChunkAccum[OldLenF], Length(AChunk));
          end, 5);
        Check(R.IsOk, 'chunked file ok');
        CheckStr(TEncoding.UTF8.GetString(ChunkAccum), '<!DOCTYPE html><p>hi</p>', 'chunked file content');
        Check(ChunkCount >= 4, 'chunked file slices');
        Shared.BodyText := 'mock body';
        ChunkAccum := nil;
        ChunkCount := 0;
        R := Loader.LoadChunked('http://example.test/chunkhttp', nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
            var OldLenH := Length(ChunkAccum);
            SetLength(ChunkAccum, OldLenH + Length(AChunk));
            Move(AChunk[0], ChunkAccum[OldLenH], Length(AChunk));
          end, 3);
        Check(R.IsOk, 'chunked http ok');
        CheckStr(TEncoding.UTF8.GetString(ChunkAccum), 'mock body', 'chunked http content');
        { Sink streaming engaged: with AChunkSize=0 the caller sees the
          transport slices themselves (mock delivers 7-byte slices). }
        ChunkAccum := nil;
        ChunkCount := 0;
        R := Loader.LoadChunked('http://example.test/streamed', nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
            var OldLenS := Length(ChunkAccum);
            SetLength(ChunkAccum, OldLenS + Length(AChunk));
            Move(AChunk[0], ChunkAccum[OldLenS], Length(AChunk));
          end, 0);
        Check(R.IsOk, 'streamed http ok');
        CheckInt(ChunkCount, 2, 'streamed transport slices');
        CheckStr(TEncoding.UTF8.GetString(ChunkAccum), 'mock body', 'streamed http content');
        { Cancellation mid-stream (user cancels inside first chunk). }
        ChunkCancel := TGpCancellation.Create;
        try
          ChunkCount := 0;
          R := Loader.LoadChunked('http://example.test/streamed', ChunkCancel,
            procedure(const AChunk: TBytes)
            begin
              Inc(ChunkCount);
              ChunkCancel.Cancel;
            end, 0);
          CheckInt(R.Error.Code, GpLoadCancelled, 'streamed cancel code');
          CheckInt(ChunkCount, 1, 'streamed stopped at cancel');
        finally
          ChunkCancel.Free;
        end;
        { Size cap during streaming: first 7-byte slice already exceeds it,
          nothing reaches the caller's callback. }
        Loader.MaxResourceBytes := 4;
        ChunkCount := 0;
        R := Loader.LoadChunked('http://example.test/streamed', nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
          end, 0);
        CheckInt(R.Error.Code, GpLoadTooLarge, 'streamed cap code');
        CheckInt(ChunkCount, 0, 'streamed cap delivers nothing');
        Loader.MaxResourceBytes := CDefaultLoadMaxResourceBytes;
        { Redirect hop bodies are not delivered when streaming. }
        Shared.BodyText := 'final-body';
        Shared.RedirectTo := '/final';
        ChunkAccum := nil;
        ChunkCount := 0;
        R := Loader.LoadChunked('http://example.test/redir', nil,
          procedure(const AChunk: TBytes)
          begin
            Inc(ChunkCount);
            var OldLenR := Length(ChunkAccum);
            SetLength(ChunkAccum, OldLenR + Length(AChunk));
            Move(AChunk[0], ChunkAccum[OldLenR], Length(AChunk));
          end, 3);
        Check(R.IsOk, 'streamed redirect ok');
        CheckStr(TEncoding.UTF8.GetString(ChunkAccum), 'final-body', 'streamed redirect body only');
        Shared.RedirectTo := '';
        Shared.BodyText := 'mock body';
        { Cancellation during delivery stops with GpLoadCancelled. }
        ChunkCancel := TGpCancellation.Create;
        try
          ChunkCount := 0;
          R := Loader.LoadChunked('data:text/plain,' + StringOfChar('b', 1000), ChunkCancel,
            procedure(const AChunk: TBytes)
            begin
              Inc(ChunkCount);
              ChunkCancel.Cancel;
            end, 10);
          CheckInt(R.Error.Code, GpLoadCancelled, 'chunked cancel during delivery');
          CheckInt(ChunkCount, 1, 'chunked stopped at cancel');
        finally
          ChunkCancel.Free;
        end;
        R := Loader.LoadChunked('data:text/plain,x');
        Check(R.IsOk, 'chunked without callback ok');

        { ---------- ClearFileRoots ---------- }
        Loader.ClearFileRoots;
        CheckInt(Ord(Loader.FileAccessMode), Ord(gpFileAccessDeny), 'clear roots denies');
        R := Loader.Load(FileUrl(HtmlPath));
        CheckInt(R.Error.Code, GpLoadForbidden, 'cleared roots forbid file');

        { ---------- drive-letter root (53 fix) ---------- }
        // 'C:' canonicalizes drive-relative; the loader resolves 'C:\'.
        Check(Loader.AddFileRoot(ExtractFileDrive(RootDir) + '\'), 'add drive root');
        R := Loader.Load(FileUrl(HtmlPath));
        Check(R.IsOk, 'file under drive root loads');
        Loader.ClearFileRoots;
      finally
        CleanTestDirs(RootDir, OutsideDir);
      end;
    finally
      Loader.Free;
    end;
  finally
    SinkFactory := nil;
    Shared.Free;
  end;

  Writeln('GpLoaderTests: all checks passed');
end.
