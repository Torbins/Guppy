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
  System.Generics.Collections, System.SyncObjs,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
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
  public
    Mode: TGpMockMode;
    DelayMs: Integer;
    StatusCode: Integer;
    NetCode: Integer;
    ContentType: string;
    BodyText: string;
    BodyBytes: TBytes;
    procedure ResetStats;
    procedure NoteInstance;
    procedure BeginCall;
    procedure EndCall;
    property Calls: Integer read FCalls;
    property MaxActive: Integer read FMaxActive;
    property Instances: Integer read FInstances;
  end;

  TGpMockSink = class(TInterfacedObject, IGpHttpSink)
  strict private
    FShared: TGpMockShared;
  public
    constructor Create(const AShared: TGpMockShared);
    function Send(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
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

procedure TGpMockShared.ResetStats;
begin
  FCalls := 0;
  FActive := 0;
  FMaxActive := 0;
  FInstances := 0;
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

function TGpMockSink.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Response: TGpResponse;
  Tries: Integer;
begin
  FShared.BeginCall;
  try
    if FShared.Mode = mmBlock then
    begin
      Tries := 0;
      while True do
      begin
        if (ACancellation <> nil) and ACancellation.IsCancelled then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(
            TGpNetError.Create(GpNetCancelled, 'mock cancelled')));
        Inc(Tries);
        if Tries > 2000 then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(
            TGpNetError.Create(GpNetTimeout, 'mock block limit')));
        Sleep(2);
      end;
    end;
    if FShared.DelayMs > 0 then
      Sleep(FShared.DelayMs);
    if FShared.Mode = mmNetError then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(FShared.NetCode, 'mock net error')));

    Response := Default(TGpResponse);
    Response.StatusCode := 200;
    Response.StatusText := 'OK';
    Response.Url := ARequest.Url;
    Response.Headers := Default(TGpHeaders);
    if FShared.ContentType <> '' then
      Response.Headers.Add('Content-Type', FShared.ContentType);
    if FShared.StatusCode <> 0 then
      Response.StatusCode := FShared.StatusCode;
    if Length(FShared.BodyBytes) > 0 then
      Response.Body := Copy(FShared.BodyBytes)
    else
      Response.Body := TEncoding.UTF8.GetBytes(FShared.BodyText);
    Response.Headers.Add('Content-Length', IntToStr(Length(Response.Body)));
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

      Shared.ContentType := 'text/plain; charset=iso-8859-1';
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
      if TDirectory.Exists(RootDir) then
        TDirectory.Delete(RootDir, True);
      if TDirectory.Exists(OutsideDir) then
        TDirectory.Delete(OutsideDir, True);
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
          CheckStr(R.Value.Essence, 'application/octet-stream', 'file unknown mime');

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
      finally
        if TDirectory.Exists(RootDir) then
          TDirectory.Delete(RootDir, True);
        if TDirectory.Exists(OutsideDir) then
          TDirectory.Delete(OutsideDir, True);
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
