{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpWptUrlTests;

// WHATWG URL conformance baseline (PLAN 16.a / R8): data/url/urltestdata.json
// against Gp.Url. Fails only on regressions vs expectations/url.txt.
// Adapter (URL API getter -> TGpUrl), documented because adapter faults look
// like engine faults:
//   href=Serialize  protocol=Scheme+':'  username=User  password=Password
//   hostname=Host (IPv6 bracketed)  port='' when absent or default
//   host=hostname[+':'+port]  pathname=Path (Opaque if cannot-be-a-base and Path='')
//   search/hash='' when empty, else '?'/'#'+raw  origin=OriginString
// base=null -> TGpUrl.TryParse(input); else TryParse(base) + TryResolve.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  System.IOUtils,
  System.JSON,
  Gp.Conformance in 'Gp.Conformance.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

function StrField(const O: TJSONObject; const AName: string; out AValue: string): Boolean;
var
  V: TJSONValue;
begin
  AValue := '';
  V := O.GetValue(AName);
  Result := (V <> nil) and (V is TJSONString);
  if Result then
    AValue := TJSONString(V).Value;
end;

function Getter(const U: TGpUrl; const AName: string): string;
var
  Port: string;
begin
  Port := '';
  if U.HasPort and (U.Port <> TGpUrl.DefaultPort(U.Scheme)) then
    Port := IntToStr(U.Port);
  if AName = 'href' then Exit(U.Serialize);
  if AName = 'protocol' then Exit(U.Scheme + ':');
  if AName = 'username' then Exit(U.User);
  if AName = 'password' then Exit(U.Password);
  if AName = 'port' then Exit(Port);
  if (AName = 'hostname') or (AName = 'host') then
  begin
    Result := U.Host;
    if U.IsIPv6 and not Result.StartsWith('[') then
      Result := '[' + Result + ']';
    if (AName = 'host') and (Port <> '') then
      Result := Result + ':' + Port;
    Exit;
  end;
  if AName = 'pathname' then
  begin
    Result := U.Path;
    if U.CannotBeABase and (Result = '') then
      Result := U.Opaque;
    Exit;
  end;
  if AName = 'search' then
  begin
    Result := '';
    if U.HasQuery and (U.Query <> '') then
      Result := '?' + U.Query;
    Exit;
  end;
  if AName = 'hash' then
  begin
    Result := '';
    if U.HasFragment and (U.Fragment <> '') then
      Result := '#' + U.Fragment;
    Exit;
  end;
  if AName = 'origin' then Exit(U.OriginString);
  Result := '<unknown field ' + AName + '>';
end;

const
  Fields: array[0..10] of string = ('href', 'origin', 'protocol', 'username', 'password',
    'host', 'hostname', 'port', 'pathname', 'search', 'hash');

procedure RunCase(Conf: TGpConformance; const AKey: string; const O: TJSONObject);
var
  Input, Base, Want, Got, Desc: string;
  HasBase, ExpectFailure, Ok: Boolean;
  B, U: TGpUrl;
  FailV: TJSONValue;
begin
  StrField(O, 'input', Input);
  HasBase := StrField(O, 'base', Base);
  FailV := O.GetValue('failure');
  ExpectFailure := (FailV <> nil) and (FailV is TJSONBool) and TJSONBool(FailV).AsBoolean;
  Desc := Input;
  if HasBase then
    Desc := Desc + '  base=' + Base;
  try
    if HasBase then
      Ok := TGpUrl.TryParse(Base, B) and TGpUrl.TryResolve(B, Input, U)
    else
      Ok := TGpUrl.TryParse(Input, U);
  except
    on E: Exception do
    begin
      Conf.AddResult(AKey, Desc, gpConfFail, 'exception ' + E.ClassName + ': ' + E.Message);
      Exit;
    end;
  end;

  if ExpectFailure then
  begin
    if Ok then
      Conf.AddResult(AKey, Desc, gpConfFail, 'expected failure, parsed as ' + U.Serialize)
    else
      Conf.AddResult(AKey, Desc, gpConfPass);
    Exit;
  end;
  if not Ok then
  begin
    Conf.AddResult(AKey, Desc, gpConfFail, 'parse failed');
    Exit;
  end;
  for var F in Fields do
    if StrField(O, F, Want) then
    begin
      try
        Got := Getter(U, F);
      except
        on E: Exception do
          Got := '<exception ' + E.ClassName + '>';
      end;
      if Got <> Want then
      begin
        Conf.AddResult(AKey, Desc, gpConfFail, F + ': got "' + Got + '" want "' + Want + '"');
        Exit;
      end;
    end;
  Conf.AddResult(AKey, Desc, gpConfPass);
end;

var
  Opts: TGpConfOptions;
  Conf: TGpConformance;
  DataFile: string;
  Root: TJSONValue;
  N: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Opts := TGpConfOptions.FromCommandLine;
  DataFile := TPath.Combine(TGpConformance.FindRoot(Opts.Root), 'data\url\urltestdata.json');
  if not TFile.Exists(DataFile) then
  begin
    Writeln('data file not found: ', DataFile);
    ExitCode := 2;
    Exit;
  end;
  Root := TJSONObject.ParseJSONValue(TGpConformance.ReadUtf8File(DataFile));
  Conf := TGpConformance.Create('GpWptUrlTests', 'url.txt', Opts);
  try
    if not (Root is TJSONArray) then
    begin
      Writeln('unexpected JSON shape in ', DataFile);
      ExitCode := 2;
      Exit;
    end;
    N := 0;
    for var V in TJSONArray(Root) do
      if V is TJSONObject then // string entries are comments
      begin
        Inc(N);
        RunCase(Conf, 'url#' + IntToStr(N), TJSONObject(V));
      end;
    ExitCode := Conf.Finish;
  finally
    Conf.Free;
    Root.Free;
  end;
end.
