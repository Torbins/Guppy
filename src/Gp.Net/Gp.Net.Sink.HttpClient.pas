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
  System.SysUtils, System.Classes, System.Net.HttpClient, System.Net.URLClient,
  Gp.Base, Gp.Url, Gp.Net;

type
  { Default http:/https: transport for TGpHttpClient. }
  TGpHttpSinkHttpClient = class(TInterfacedObject, IGpHttpSink)
  strict private
    FClient: THTTPClient;
  public
    constructor Create;
    destructor Destroy; override;
    function Send(const ARequest: TGpRequest; const ACancellation: TGpCancellation)
      : TGpResult<TGpResponse, TGpNetError>;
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

function TGpHttpSinkHttpClient.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Req: IHTTPRequest;
  Resp: IHTTPResponse;
  Stream: TBytesStream;
  I: Integer;
  H: TGpHeader;
  Reply: TGpResponse;
begin
  Result := Default(TGpResult<TGpResponse, TGpNetError>);
  Stream := nil;
  try
    try
      Req := FClient.GetRequest(HttpMethodToStr(ARequest.Method), ARequest.Url.Serialize);

      { Apply a per-request timeout. }
      if ARequest.TimeoutMs > 0 then
      begin
        FClient.ConnectionTimeout := ARequest.TimeoutMs;
        FClient.ResponseTimeout := ARequest.TimeoutMs;
      end
      else
      begin
        FClient.ConnectionTimeout := CDefaultConnectTimeoutMs;
        FClient.ResponseTimeout := CDefaultResponseTimeoutMs;
      end;

      { Custom headers. }
      for I := 0 to ARequest.Headers.Count - 1 do
      begin
        H := ARequest.Headers.Items(I);
        Req.AddHeader(H.Name, H.Value);
      end;

      { Request body. }
      if Length(ARequest.Body) > 0 then
        Stream := TBytesStream.Create(ARequest.Body);

      Resp := FClient.Execute(Req, Stream);
    except
      on E: Exception do
        Exit(TGpResult<TGpResponse, TGpNetError>.Err(
          TGpNetError.Create(GpNetConnectionFailed, E.Message)));
    end;
  finally
    Stream.Free;
  end;

  { Build the response value. }
  Reply := Default(TGpResponse);
  Reply.StatusCode := Resp.StatusCode;
  Reply.StatusText := Resp.StatusText;
  Reply.Url := ARequest.Url;
  Reply.Headers := Default(TGpHeaders);
  for I := 0 to Length(Resp.Headers) - 1 do
    Reply.Headers.Add(Resp.Headers[I].Name, Resp.Headers[I].Value);
  Reply.Body := ReadStreamToBytes(Resp.ContentStream);

  Result := TGpResult<TGpResponse, TGpNetError>.Ok(Reply);
end;

end.
