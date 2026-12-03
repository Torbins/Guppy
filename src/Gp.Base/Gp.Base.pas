{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Base;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

const
  GpBaseUnitVersion = 1;

type
  TGpStatus = type Integer;

const
  GpStatusOk = TGpStatus(0);
  GpStatusError = TGpStatus(1);
  GpStatusNotImplemented = TGpStatus(2);
  GpStatusInvalidArgument = TGpStatus(3);

type
  TGpResultKind = (gpResultOk, gpResultError);

  TGpError = record
    Code: TGpStatus;
    Message: string;
    class function Create(const ACode: TGpStatus; const AMessage: string): TGpError; static; inline;
  end;

  TGpResult<T, E> = record
  private
    FKind: TGpResultKind;
    FValue: T;
    FError: E;
  public
    class function Ok(const AValue: T): TGpResult<T, E>; static; inline;
    class function Err(const AError: E): TGpResult<T, E>; static; inline;
    function IsOk: Boolean; inline;
    function IsError: Boolean; inline;
    function Value: T; inline;
    function Error: E; inline;
    function ValueOr(const ADefault: T): T; inline;
  end;

  TGpOptionKind = (gpNone, gpSome);

  TGpOption<T> = record
  private
    FKind: TGpOptionKind;
    FValue: T;
  public
    class function Some(const AValue: T): TGpOption<T>; static; inline;
    class function None: TGpOption<T>; static; inline;
    function IsSome: Boolean; inline;
    function IsNone: Boolean; inline;
    function Value: T; inline;
    function ValueOr(const ADefault: T): T; inline;
  end;

function GpOk: TGpStatus; inline;

function GpFailed(const AStatus: TGpStatus): Boolean; inline;

type
  TGpTryFunc<T> = reference to function: T;

  { Boundary helper: runs AFunc, captures any exception as TGpError. }
  TGpTry = record
  public
    class function Capture<T>(AFunc: TGpTryFunc<T>): TGpResult<T, TGpError>; static;
  end;

implementation

uses
  System.SysUtils;

class function TGpError.Create(const ACode: TGpStatus; const AMessage: string): TGpError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
end;

class function TGpResult<T, E>.Ok(const AValue: T): TGpResult<T, E>;
begin
  Result.FKind := gpResultOk;
  Result.FValue := AValue;
end;

class function TGpResult<T, E>.Err(const AError: E): TGpResult<T, E>;
begin
  Result.FKind := gpResultError;
  Result.FError := AError;
end;

function TGpResult<T, E>.IsOk: Boolean;
begin
  Result := FKind = gpResultOk;
end;

function TGpResult<T, E>.IsError: Boolean;
begin
  Result := FKind = gpResultError;
end;

function TGpResult<T, E>.Value: T;
begin
  Result := FValue;
end;

function TGpResult<T, E>.Error: E;
begin
  Result := FError;
end;

function TGpResult<T, E>.ValueOr(const ADefault: T): T;
begin
  if IsOk then
    Result := FValue
  else
    Result := ADefault;
end;

class function TGpOption<T>.Some(const AValue: T): TGpOption<T>;
begin
  Result.FKind := gpSome;
  Result.FValue := AValue;
end;

class function TGpOption<T>.None: TGpOption<T>;
begin
  Result.FKind := gpNone;
end;

function TGpOption<T>.IsSome: Boolean;
begin
  Result := FKind = gpSome;
end;

function TGpOption<T>.IsNone: Boolean;
begin
  Result := FKind = gpNone;
end;

function TGpOption<T>.Value: T;
begin
  Result := FValue;
end;

function TGpOption<T>.ValueOr(const ADefault: T): T;
begin
  if IsSome then
    Result := FValue
  else
    Result := ADefault;
end;

function GpOk: TGpStatus;
begin
  Result := GpStatusOk;
end;

function GpFailed(const AStatus: TGpStatus): Boolean;
begin
  Result := AStatus <> GpStatusOk;
end;

class function TGpTry.Capture<T>(AFunc: TGpTryFunc<T>): TGpResult<T, TGpError>;
begin
  try
    Result := TGpResult<T, TGpError>.Ok(AFunc());
  except
    on E: Exception do
      Result := TGpResult<T, TGpError>.Err(
        TGpError.Create(GpStatusError, E.ClassName + ': ' + E.Message));
  end;
end;

end.

