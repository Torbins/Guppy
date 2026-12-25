{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Net.Sink.HttpClient - System.Net.HttpClient transport sink (step 19).
// Used by TGpHttpClient for http:/https:. Not Gecko netwerk.

unit Gp.Net.Sink.HttpClient;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Diagnostics, System.Generics.Collections,
  System.Net.HttpClient, System.Net.URLClient,
  Gp.Base, Gp.Url, Gp.Net;

type
  { Default http:/https: transport for TGpHttpClient. }
  TGpHttpSinkHttpClient = class(TInterfacedObject, IGpHttpSink, IGpHttpStreamSink)
  strict private
    FClient: THTTPClient;
    function GetValidateServerCertificateCallback: TValidateCertificateCallback;
    procedure SetValidateServerCertificateCallback(const AValue: TValidateCertificateCallback);
    function ExecuteCore(const ARequest: TGpRequest; const ACancellation: TGpCancellation;
      const AStream: TStream; out AContentBody: TBytes): TGpResult<TGpResponse, TGpNetError>;
  public
    constructor Create;
    destructor Destroy; override;
    function Send(const ARequest: TGpRequest; const ACancellation: TGpCancellation)
      : TGpResult<TGpResponse, TGpNetError>;
    function SendStreaming(const ARequest: TGpRequest; const ACancellation: TGpCancellation;
      const AOnChunk: TGpNetChunkProc): TGpResult<TGpResponse, TGpNetError>;
    property ValidateServerCertificateCallback: TValidateCertificateCallback
      read GetValidateServerCertificateCallback write SetValidateServerCertificateCallback;
  end;

  TCancellationMonitor = class(TThread)
  strict private
    FRequest: IHTTPRequest;
    FCancellation: TGpCancellation;
    FTimeoutMs: Integer;
    FStopwatch: TStopwatch;
    FTimedOut: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const ARequest: IHTTPRequest; const ACancellation: TGpCancellation;
      const ATimeoutMs: Integer);
    function TimedOut: Boolean;
  end;

  { Capture stream: THTTPClient writes the response body here
    incrementally during Execute. Each appended Write is stored as one
    chunk for streaming replay; a cancelled token aborts the download
    by raising. Backed by a TMemoryStream because the WinHTTP transport
    also seeks (rewinds to 0) and resizes (pre-sizes / truncates) the
    destination stream - a strictly sequential stream fails every real
    https: load (e.g. https://google.com) with EStreamError. }
  TGpForwardingStream = class(TStream)
  strict private
    FCancellation: TGpCancellation;
    FData: TMemoryStream;
    FChunks: TList<TBytes>;
    { High-water mark of bytes actually written; a pre-sized stream has
      Size > FWritten until the transport writes over the padding. }
    FWritten: Int64;
  public
    constructor Create(const ACancellation: TGpCancellation);
    destructor Destroy; override;
    function Write(const ABuffer; ACount: Longint): Longint; override;
    function Write(const ABuffer; ACount: NativeInt): NativeInt; override;
    function Read(var ABuffer; ACount: Longint): Longint; override;
    function Read(var ABuffer; ACount: NativeInt): NativeInt; override;
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
    procedure SetSize(const ANewSize: Int64); override;
    function GetSize: Int64; override;
    function GetTotal: Int64;
    property Chunks: TList<TBytes> read FChunks;
    property Total: Int64 read GetTotal;
  end;

implementation

uses
  System.NetConsts,
  Gp.TextEncoding;

constructor TGpForwardingStream.Create(const ACancellation: TGpCancellation);
begin
  inherited Create;
  FCancellation := ACancellation;
  FData := TMemoryStream.Create;
  FChunks := TList<TBytes>.Create;
end;

destructor TGpForwardingStream.Destroy;
begin
  FChunks.Free;
  FData.Free;
  inherited;
end;

function TGpForwardingStream.Write(const ABuffer; ACount: Longint): Longint;
var
  Chunk: TBytes;
begin
  if (FCancellation <> nil) and FCancellation.IsCancelled then
    raise Exception.Create('Request cancelled');
  { Only appends count as new chunks; an overwrite of already-written
    bytes (the transport re-writing after a rewind) must not replay
    the same bytes twice. }
  if (ACount > 0) and (FData.Position = FWritten) then
  begin
    SetLength(Chunk, ACount);
    Move(ABuffer, Chunk[0], ACount);
    FChunks.Add(Chunk);
  end;
  Result := FData.Write(ABuffer, ACount);
  if FData.Position > FWritten then
    FWritten := FData.Position;
end;

function TGpForwardingStream.Write(const ABuffer; ACount: NativeInt): NativeInt;
begin
  Result := Write(ABuffer, Longint(ACount));
end;

function TGpForwardingStream.Read(var ABuffer; ACount: Longint): Longint;
begin
  Result := FData.Read(ABuffer, ACount);
end;

function TGpForwardingStream.Read(var ABuffer; ACount: NativeInt): NativeInt;
begin
  Result := FData.Read(ABuffer, ACount);
end;

function TGpForwardingStream.Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64;
begin
  Result := FData.Seek(AOffset, AOrigin);
end;

procedure TGpForwardingStream.SetSize(const ANewSize: Int64);
begin
  { Truncating drops the bytes it removes, and with them any chunk
    fully beyond the new size; growing only pre-sizes. }
  if ANewSize < FData.Size then
  begin
    while (FChunks.Count > 0) and (FData.Size - Length(FChunks[FChunks.Count - 1]) >= ANewSize) do
      FChunks.Delete(FChunks.Count - 1);
    if (FChunks.Count > 0) and (FData.Size - Length(FChunks[FChunks.Count - 1]) < ANewSize) then
    begin
      { Partially retained chunk: trim it to the surviving prefix. }
      var Keep := ANewSize - (FData.Size - Length(FChunks[FChunks.Count - 1]));
      if Keep <= 0 then
        FChunks.Delete(FChunks.Count - 1)
      else if Keep < Length(FChunks[FChunks.Count - 1]) then
      begin
        var Last := FChunks[FChunks.Count - 1];
        SetLength(Last, Integer(Keep));
        FChunks[FChunks.Count - 1] := Last;
      end;
    end;
  end;
  FData.SetSize(ANewSize);
  if FWritten > ANewSize then
    FWritten := ANewSize;
end;

function TGpForwardingStream.GetSize: Int64;
begin
  Result := FData.Size;
end;

function TGpForwardingStream.GetTotal: Int64;
begin
  Result := FData.Size;
end;

const
  CDefaultConnectTimeoutMs = 10000;
  CDefaultResponseTimeoutMs = 30000;

function HttpMethodToStr(const AMethod: TGpHttpMethod): string;
begin
  case AMethod of
    hmGet: Result := 'GET';
    hmHead: Result := 'HEAD';
    hmPost: Result := 'POST';
    hmPut: Result := 'PUT';
    hmDelete: Result := 'DELETE';
    hmOptions: Result := 'OPTIONS';
    hmPatch: Result := 'PATCH';
  else
    Result := 'GET';
  end;
end;

function ReadStreamToBytes(const AStream: TStream): TBytes;
var
  MS: TMemoryStream;
begin
  Result := nil;
  if AStream = nil then
    Exit;
  AStream.Position := 0;
  MS := TMemoryStream.Create;
  try
    MS.CopyFrom(AStream, 0);
    SetLength(Result, MS.Size);
    if MS.Size > 0 then
      Move(MS.Memory^, Result[0], MS.Size);
  finally
    MS.Free;
  end;
end;

function ContainsText(const AText, AFragment: string): Boolean;
begin
  Result := Pos(LowerCase(AFragment), LowerCase(AText)) > 0;
end;

function IsTimeoutMessage(const AMessage: string): Boolean;
begin
  Result :=
    ContainsText(AMessage, 'timeout') or
    ContainsText(AMessage, 'timed out') or
    ContainsText(AMessage, '12002');
end;

function IsCancelledMessage(const AMessage: string): Boolean;
begin
  Result :=
    ContainsText(AMessage, 'cancel') or
    ContainsText(AMessage, 'canceled') or
    ContainsText(AMessage, 'cancelled') or
    ContainsText(AMessage, '12017');
end;

function ErrorCodeForException(const E: Exception; const ACancellation: TGpCancellation): Integer;
begin
  if (ACancellation <> nil) and ACancellation.IsCancelled then
    Result := GpNetCancelled
  else if IsCancelledMessage(E.Message) then
    Result := GpNetCancelled
  else if IsTimeoutMessage(E.Message) then
    Result := GpNetTimeout
  else
    Result := GpNetConnectionFailed;
end;

{ TCancellationMonitor }

constructor TCancellationMonitor.Create(const ARequest: IHTTPRequest;
  const ACancellation: TGpCancellation; const ATimeoutMs: Integer);
begin
  inherited Create(True);
  FRequest := ARequest;
  FCancellation := ACancellation;
  FTimeoutMs := ATimeoutMs;
  FStopwatch := TStopwatch.StartNew;
  FTimedOut := False;
end;

function TCancellationMonitor.TimedOut: Boolean;
begin
  Result := FTimedOut;
end;

procedure TCancellationMonitor.Execute;
begin
  try
    while not Terminated do
    begin
      if (FCancellation <> nil) and FCancellation.IsCancelled then
      begin
        FRequest.Cancel;
        Exit;
      end;
      if (FTimeoutMs > 0) and (FStopwatch.ElapsedMilliseconds >= FTimeoutMs) then
      begin
        FTimedOut := True;
        FRequest.Cancel;
        Exit;
      end;
      Sleep(10);
    end;
  except
    { Cancellation must not throw across thread boundaries. }
  end;
end;

{ TGpHttpSinkHttpClient }

constructor TGpHttpSinkHttpClient.Create;
begin
  inherited Create;
  FClient := THTTPClient.Create;
  FClient.ConnectionTimeout := CDefaultConnectTimeoutMs;
  FClient.ResponseTimeout := CDefaultResponseTimeoutMs;
  { We follow redirects ourselves in TGpHttpClient. }
  FClient.HandleRedirects := False;
  FClient.AllowCookies := False;
  FClient.Accept := '*/*';
  FClient.UserAgent := 'GeckoPas';
end;

destructor TGpHttpSinkHttpClient.Destroy;
begin
  FClient.Free;
  inherited;
end;

function TGpHttpSinkHttpClient.GetValidateServerCertificateCallback: TValidateCertificateCallback;
begin
  Result := FClient.ValidateServerCertificateCallback;
end;

procedure TGpHttpSinkHttpClient.SetValidateServerCertificateCallback(
  const AValue: TValidateCertificateCallback);
begin
  FClient.ValidateServerCertificateCallback := AValue;
end;

function TGpHttpSinkHttpClient.ExecuteCore(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation; const AStream: TStream;
  out AContentBody: TBytes): TGpResult<TGpResponse, TGpNetError>;
var
  Req: IHTTPRequest;
  Resp: IHTTPResponse;
  RequestStream: TBytesStream;
  Monitor: TCancellationMonitor;
  I: Integer;
  H: TGpHeader;
  Reply: TGpResponse;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  AContentBody := nil;
  RequestStream := nil;
  Monitor := nil;
  try
    try
      if (ACancellation <> nil) and ACancellation.IsCancelled then
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetCancelled, 'Request cancelled')));

      Req := FClient.GetRequest(HttpMethodToStr(ARequest.Method), ARequest.Url.Serialize);

      { Apply a per-request timeout. }
      if ARequest.TimeoutMs > 0 then
      begin
        FClient.ConnectionTimeout := ARequest.TimeoutMs;
        FClient.ResponseTimeout := ARequest.TimeoutMs;
        FClient.SendTimeout := ARequest.TimeoutMs;
      end
      else
      begin
        FClient.ConnectionTimeout := CDefaultConnectTimeoutMs;
        FClient.ResponseTimeout := CDefaultResponseTimeoutMs;
        FClient.SendTimeout := CDefaultConnectTimeoutMs;
      end;

      { Custom headers. }
      for I := 0 to ARequest.Headers.Count - 1 do
      begin
        H := ARequest.Headers.Items(I);
        Req.AddHeader(H.Name, H.Value);
      end;

      { Request body. }
      if Length(ARequest.Body) > 0 then
      begin
        RequestStream := TBytesStream.Create(ARequest.Body);
        RequestStream.Position := 0;
        Req.SourceStream := RequestStream;
      end;

      if (ACancellation <> nil) or (ARequest.TimeoutMs > 0) then
      begin
        Monitor := TCancellationMonitor.Create(Req, ACancellation, ARequest.TimeoutMs);
        Monitor.Start;
      end;

      Resp := FClient.Execute(Req, AStream);
    except
      on E: Exception do
      begin
        if (ACancellation <> nil) and ACancellation.IsCancelled then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(
            TGpNetError.Create(GpNetCancelled, 'Request cancelled')));
        if (Monitor <> nil) and Monitor.TimedOut then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(
            TGpNetError.Create(GpNetTimeout, 'Request timed out')));
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(ErrorCodeForException(E, ACancellation), E.Message)));
      end;
    end;

    if (ACancellation <> nil) and ACancellation.IsCancelled then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetCancelled, 'Request cancelled')));
    if (Monitor <> nil) and Monitor.TimedOut then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetTimeout, 'Request timed out')));
    if Req.IsCancelled then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetCancelled, 'Request cancelled')));
    if Resp = nil then
      Exit(TGpResult<TGpResponse, TGpNetError>.Err(
        TGpNetError.Create(GpNetProtocolError, 'No response')));

    { Build the response value. }
    Reply := Default(TGpResponse);
    Reply.StatusCode := Resp.StatusCode;
    Reply.StatusText := Resp.StatusText;
    Reply.Url := ARequest.Url;
    Reply.Headers := Default(TGpHeaders);
    for I := 0 to Length(Resp.Headers) - 1 do
      Reply.Headers.Add(Resp.Headers[I].Name, Resp.Headers[I].Value);
    { Delphi moves Set-Cookie response headers into Resp.Cookies. }
    for I := 0 to Resp.Cookies.Count - 1 do
      Reply.Headers.Add('Set-Cookie', Resp.Cookies[I].GetServerCookie);
    { Body bytes go to AStream; capture any ContentStream fallback here
      (the caller decides which source wins, as Send historically did). }
    AContentBody := ReadStreamToBytes(Resp.ContentStream);

    Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
  finally
    if Monitor <> nil then
    begin
      Monitor.Terminate;
      Monitor.WaitFor;
      Monitor.Free;
    end;
    RequestStream.Free;
  end;
end;

function TGpHttpSinkHttpClient.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  ResponseStream: TMemoryStream;
  ContentBody: TBytes;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  ResponseStream := TMemoryStream.Create;
  try
    Result := ExecuteCore(ARequest, ACancellation, ResponseStream, ContentBody);
    if Result.IsOk then
    begin
      var Reply := Result.Value;
      Reply.Body := ReadStreamToBytes(ResponseStream);
      if Length(Reply.Body) = 0 then
        Reply.Body := ContentBody;
      Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
    end;
  finally
    ResponseStream.Free;
  end;
end;

function TGpHttpSinkHttpClient.SendStreaming(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation; const AOnChunk: TGpNetChunkProc)
  : TGpResult<TGpResponse, TGpNetError>;
var
  Forwarding: TGpForwardingStream;
  ContentBody: TBytes;
  Chunk: TBytes;
  IsRedirect: Boolean;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  Forwarding := TGpForwardingStream.Create(ACancellation);
  try
    Result := ExecuteCore(ARequest, ACancellation, Forwarding, ContentBody);
    if not Result.IsOk then
      Exit;
    { The synchronous transport only reveals the status after the body
      download, so chunks are captured per hop and replayed here only
      for non-redirect responses (redirect bodies are drained silently,
      per the IGpHttpStreamSink contract). Cancellation is still prompt
      during download: the forwarding stream and the monitor abort it. }
    IsRedirect := (Result.Value.StatusCode = 301) or (Result.Value.StatusCode = 302) or
      (Result.Value.StatusCode = 303) or (Result.Value.StatusCode = 307) or
      (Result.Value.StatusCode = 308);
    if IsRedirect then
      Exit;
    if Assigned(AOnChunk) then
    begin
      if Forwarding.Total = 0 then
      begin
        if Length(ContentBody) > 0 then
          AOnChunk(ContentBody);
      end
      else
        for Chunk in Forwarding.Chunks do
        begin
          if (ACancellation <> nil) and ACancellation.IsCancelled then
            Exit(TGpResult<TGpResponse, TGpNetError>.Err(
              TGpNetError.Create(GpNetCancelled, 'Request cancelled')));
          AOnChunk(Chunk);
        end;
    end;
  finally
    Forwarding.Free;
  end;
end;

end.
