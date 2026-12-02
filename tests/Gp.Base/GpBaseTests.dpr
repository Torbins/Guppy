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
  E: TGpError;
  O: TGpOption<Integer>;

begin
  ReportMemoryLeaksOnShutdown := True;
  Check(GpStatusOk = TGpStatus(0), 'GpStatusOk');
  Check(GpOk = GpStatusOk, 'GpOk');
  Check(not GpFailed(GpStatusOk), 'not GpFailed ok');
  Check(GpFailed(GpStatusError), 'GpFailed error');

  E := TGpError.Create(GpStatusInvalidArgument, 'bad');
  Check(E.Code = GpStatusInvalidArgument, 'TGpError.Code');
  Check(E.Message = 'bad', 'TGpError.Message');

  S := TGpResult<string, TGpError>.Ok('ok');
  Check(S.IsOk, 'string result ok');
  Check(not S.IsError, 'string result not error');
  Check(S.Value = 'ok', 'string result value');
  Check(S.ValueOr('x') = 'ok', 'string result ValueOr ok');

  N := TGpResult<Integer, TGpError>.Err(E);
  Check(N.IsError, 'int result error');
  Check(not N.IsOk, 'int result not ok');
  Check(N.Error.Code = GpStatusInvalidArgument, 'int result error code');
  Check(N.ValueOr(42) = 42, 'int result ValueOr error');

  O := TGpOption<Integer>.Some(7);
  Check(O.IsSome and not O.IsNone, 'option some');
  Check(O.Value = 7, 'option value');
  Check(O.ValueOr(3) = 7, 'option ValueOr some');

  O := TGpOption<Integer>.None;
  Check(O.IsNone and not O.IsSome, 'option none');
  Check(O.ValueOr(3) = 3, 'option ValueOr none');

  Writeln('GpBaseTests PASS');
end.
