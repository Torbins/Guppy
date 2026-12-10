{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpBaseTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  S: TGpResult<string, TGpError>;
  N: TGpResult<Integer, TGpError>;
  StrErr: TGpResult<Integer, string>;
  E: TGpError;
  O: TGpOption<Integer>;
  OS: TGpOption<string>;

begin
  ReportMemoryLeaksOnShutdown := True;
  Check(GpStatusOk = TGpStatus(0), 'GpStatusOk');
  Check(GpOk = GpStatusOk, 'GpOk');
  Check(not GpFailed(GpStatusOk), 'not GpFailed ok');
  Check(GpFailed(GpStatusError), 'GpFailed error');
  Check(GpFailed(GpStatusNotImplemented), 'GpFailed not implemented');
  Check(GpFailed(GpStatusInvalidArgument), 'GpFailed invalid argument');

  E := TGpError.Create(GpStatusInvalidArgument, 'bad');
  Check(E.Code = GpStatusInvalidArgument, 'TGpError.Code');
  Check(E.Message = 'bad', 'TGpError.Message');

  S := TGpResult<string, TGpError>.Ok('ok');
  Check(S.IsOk, 'string result ok');
  Check(not S.IsError, 'string result not error');
  Check(S.Value = 'ok', 'string result value');
  Check(S.ValueOr('x') = 'ok', 'string result ValueOr ok');
  S := TGpResult<string, TGpError>.Err(E);
  Check(S.IsError and not S.IsOk, 'string result reused ok -> error');
  Check(S.ValueOr('fallback') = 'fallback', 'string result reused ValueOr error');
  Check(S.Error.Code = GpStatusInvalidArgument, 'string result reused error');
  S := TGpResult<string, TGpError>.Ok('next');
  Check(S.IsOk and (S.Value = 'next'), 'string result reused error -> ok');
  Check(S.ValueOr('x') = 'next', 'string result reused ValueOr ok');

  N := TGpResult<Integer, TGpError>.Err(E);
  Check(N.IsError, 'int result error');
  Check(not N.IsOk, 'int result not ok');
  Check(N.Error.Code = GpStatusInvalidArgument, 'int result error code');
  Check(N.ValueOr(42) = 42, 'int result ValueOr error');
  N := TGpResult<Integer, TGpError>.Ok(9);
  Check(N.IsOk and (N.Value = 9), 'int result reused error -> ok');

  StrErr := TGpResult<Integer, string>.Err('bad');
  Check(StrErr.IsError, 'custom error kind');
  Check(StrErr.Error = 'bad', 'custom error value');
  Check(StrErr.ValueOr(42) = 42, 'custom error ValueOr');
  StrErr := TGpResult<Integer, string>.Ok(7);
  Check(StrErr.IsOk and (StrErr.Value = 7), 'custom error reused -> ok');

  O := TGpOption<Integer>.Some(7);
  Check(O.IsSome and not O.IsNone, 'option some');
  Check(O.Value = 7, 'option value');
  Check(O.ValueOr(3) = 7, 'option ValueOr some');

  O := TGpOption<Integer>.None;
  Check(O.IsNone and not O.IsSome, 'option none');
  Check(O.ValueOr(3) = 3, 'option ValueOr none');
  O := TGpOption<Integer>.Some(9);
  Check(O.IsSome and (O.Value = 9), 'option reused none -> some');

  OS := TGpOption<string>.Some('x');
  Check(OS.IsSome and (OS.Value = 'x'), 'string option some');
  OS := TGpOption<string>.None;
  Check(OS.IsNone and (OS.ValueOr('fallback') = 'fallback'), 'string option none');

  Writeln('GpBaseTests PASS');
end.
