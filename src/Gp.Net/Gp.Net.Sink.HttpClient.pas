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
  System.SysUtils, System.Classes, System.Diagnostics, System.Net.HttpClient, System.Net.URLClient,
  Gp.Base, Gp.Url, Gp.Net;

type
  { Default http:/https: transport for TGpHttpClient. }
  TGpHttpSinkHttpClient = class(TInterfacedObject, IGpHttpSink)
  strict private
    FClient: THTTPClient;
    function GetValidateServerCertificateCallback: TValidateCertificateCallback;
    procedure SetValidateServerCertificateCallback(const AValue: TValidateCertificateCallback);
  public
    constructor Create;
    destructor Destroy; override;
    function Send(const ARequest: TGpRequest; const ACancellation: TGpCancellation)
      : TGpResult<TGpResponse, TGpNetError>;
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

implementation

uses
  Gp.TextEncoding;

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

function TGpHttpSinkHttpClient.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Req: IHTTPRequest;
  Resp: IHTTPResponse;
  RequestStream: TBytesStream;
  ResponseStream: TMemoryStream;
  Monitor: TCancellationMonitor;
  I: Integer;
  H: TGpHeader;
  Reply: TGpResponse;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  RequestStream := nil;
  ResponseStream := TMemoryStream.Create;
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

      Resp := FClient.Execute(Req, ResponseStream);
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
    Reply.Body := ReadStreamToBytes(ResponseStream);
    if Length(Reply.Body) = 0 then
      Reply.Body := ReadStreamToBytes(Resp.ContentStream);

    Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
  finally
    if Monitor <> nil then
    begin
      Monitor.Terminate;
      Monitor.WaitFor;
      Monitor.Free;
    end;
    RequestStream.Free;
    ResponseStream.Free;
  end;
end;

end.
