{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTryTests;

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
  R: TGpResult<Integer, TGpError>;
  S: TGpResult<string, TGpError>;
  Failed: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;

  R := TGpTry.Capture<Integer>(function: Integer
    begin
      Result := 40 + 2;
    end);
  Check(R.IsOk, 'GpTry ok IsOk');
  Check(not R.IsError, 'GpTry ok not IsError');
  Check(R.Value = 42, 'GpTry ok value');

  S := TGpTry.Capture<string>(function: string
    begin
      Result := 'hello';
    end);
  Check(S.IsOk and (S.Value = 'hello'), 'GpTry string ok');

  R := TGpTry.Capture<Integer>(function: Integer
    begin
      raise Exception.Create('boom');
    end);
  Check(R.IsError, 'GpTry raise IsError');
  Check(not R.IsOk, 'GpTry raise not IsOk');
  Check(R.Error.Code = GpStatusError, 'GpTry raise code');
  Check(Pos('boom', R.Error.Message) > 0, 'GpTry raise message');
  Check(Pos('Exception', R.Error.Message) > 0, 'GpTry raise class');

  R := TGpTry.Capture<Integer>(function: Integer
    begin
      raise EArgumentException.Create('bad arg');
    end);
  Check(R.IsError and (Pos('EArgumentException', R.Error.Message) > 0),
    'GpTry derived exception class');

  Failed := False;
  try
    R := TGpTry.Capture<Integer>(function: Integer
      begin
        raise Exception.Create('inside');
      end);
  except
    Failed := True;
  end;
  Check(not Failed, 'GpTry no exception escapes');

  Writeln('PASS');
end.
