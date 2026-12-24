{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpUrlSearchParamsTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function Joined(const AValues: TArray<string>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AValues) do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + AValues[I];
  end;
end;

procedure TestParse;
var
  P: TGpUrlSearchParams;
begin
  P := TGpUrlSearchParams.Create(
    '?a=1&a=2&a&a=&a=1&b=c=d&empty&also=&x+y=z+w&pct=%26%3D%20&unicode=%E4%B8%AD&raw=' +
    string(#$4E2D) + '&bad=%GG&badutf=%FF&&');
  try
    Check(P.Count = 14, 'parse count');
    Check(P.Get('a') = '1', 'Get returns first');
    Check(Joined(P.GetAll('a')) = '1,2,,,1', 'GetAll preserves order + valueless');
    Check(P.Has('a'), 'Has name');
    Check(P.Has('a', '2'), 'Has name + value');
    Check(not P.Has('a', '9'), 'Has name + value false');
    Check(not P.Has('missing'), 'Has missing');
    Check(P.Get('missing') = '', 'Get missing empty');
    Check(P.Get('empty') = '', 'valueless empty value');
    Check(P.Has('empty'), 'valueless Has');
    Check(P.Get('also') = '', 'explicit empty value');
    Check(P.Get('b') = 'c=d', 'first equals splits name/value');
    Check(P.Get('x y') = 'z w', 'plus decodes as space');
    Check(P.Get('pct') = '&= ', 'percent decoding');
    Check(P.Get('unicode') = string(#$4E2D), 'UTF-8 percent decoding');
    Check(P.Get('raw') = string(#$4E2D), 'raw Unicode value');
    Check(P.Get('bad') = '%GG', 'invalid percent sequence remains literal');
    Check(P.Get('badutf') = string(#$FFFD), 'invalid UTF-8 replacement');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('');
  try
    Check(P.Count = 0, 'empty query');
    Check(P.Serialize = '', 'empty serialize');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('?');
  try
    Check(P.Count = 0, 'question-only query');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('a=%EF%BB%BF');
  try
    Check(P.Get('a') = string(#$FEFF), 'leading BOM in value preserved');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('a=%C3%28&b=%C3&c=%F5&d=%80');
  try
    Check(P.Get('a') = string(#$FFFD) + '(', 'invalid UTF-8 reprocess invalid byte');
    Check(P.Get('b') = string(#$FFFD), 'truncated UTF-8 replacement');
    Check(P.Get('c') = string(#$FFFD), 'invalid UTF-8 lead replacement');
    Check(P.Get('d') = string(#$FFFD), 'invalid UTF-8 continuation replacement');
  finally
    P.Free;
  end;
end;

procedure TestSerialize;
var
  P: TGpUrlSearchParams;
begin
  P := TGpUrlSearchParams.Create;
  try
    P.Append('a b', 'c d');
    P.Append('*', '*');
    P.Append('-._', '-._');
    P.Append('~', '~');
    P.Append('!', '!');
    P.Append(string(#$00E4), string(#$00E9));
    Check(P.Serialize =
      'a+b=c+d&*=*&-._=-._&%7E=%7E&%21=%21&%C3%A4=%C3%A9',
      'form-urlencoded serialization');
    Check(P.ToString = P.Serialize, 'ToString');
  finally
    P.Free;
  end;
end;

procedure TestMutation;
var
  P: TGpUrlSearchParams;
begin
  P := TGpUrlSearchParams.Create('a=1&b=x&a=2&a=3&b=y');
  try
    P.&Set('a', '9');
    Check(Joined(P.GetAll('a')) = '9', 'Set removes duplicates');
    Check(P.Serialize = 'a=9&b=x&b=y', 'Set preserves first name position + order');
    P.&Set('b', 'z');
    Check(Joined(P.GetAll('b')) = 'z', 'Set replaces value + removes duplicate');
    P.&Set('c', '3');
    Check(P.Serialize.EndsWith('&c=3'), 'Set appends missing name');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('a=1&a=2&a=1&b=x&a=1');
  try
    P.Delete('a', '1');
    Check(Joined(P.GetAll('a')) = '2', 'Delete name + value');
    P.Delete('a');
    Check(not P.Has('a'), 'Delete name');
    Check(P.Serialize = 'b=x', 'Delete preserves remaining order');
    P.Delete('missing');
    P.Delete('b', 'y');
    Check(P.Serialize = 'b=x', 'Delete miss no-op');
  finally
    P.Free;
  end;
end;

procedure TestSortAndIteration;
var
  P: TGpUrlSearchParams;
  Seen: TArray<string>;
  Pair: TGpUrlSearchParam;
begin
  P := TGpUrlSearchParams.Create('b=1&a=1&a=2&c=3&a=0&a=3&B=4');
  try
    P.Sort;
    Check(P.Serialize =
      'B=4&a=1&a=2&a=0&a=3&b=1&c=3',
      'stable name sort + UTF-16 ordinal order');
  finally
    P.Free;
  end;

  P := TGpUrlSearchParams.Create('a=1&b=x&a=2&c=3');
  try
    Seen := nil;
    for Pair in P do
    begin
      SetLength(Seen, Length(Seen) + 1);
      Seen[High(Seen)] := Pair.Name + '=' + Pair.Value;
    end;
    Check(Joined(Seen) = 'a=1,b=x,a=2,c=3', 'for-in name/value iteration');
  finally
    P.Free;
  end;
end;

procedure TestRoundTrip;
var
  P, Q: TGpUrlSearchParams;
begin
  P := TGpUrlSearchParams.Create;
  Q := nil;
  try
    P.Append('a b', 'c d');
    P.Append('a b', '&=');
    P.Append(string(#$4E2D), string(#$00E9));
    P.Append('', '');
    Q := TGpUrlSearchParams.Create(P.Serialize);
    Check(Q.Serialize = P.Serialize, 'serialize/parse round trip');
    Check(Joined(Q.GetAll('a b')) = 'c d,&=', 'round trip repeated name');
    Check(Q.Get(string(#$4E2D)) = string(#$00E9), 'round trip Unicode');
    Check(Q.Has(''), 'round trip empty name');
  finally
    P.Free;
    Q.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestParse;
  TestSerialize;
  TestMutation;
  TestSortAndIteration;
  TestRoundTrip;
  Writeln('GpUrlSearchParamsTests PASS');
end.
