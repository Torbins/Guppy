{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// GpForwardingStreamTests: regression test for the https: load failure
// ("TGpForwardingStream is sequential write-only"). The WinHTTP transport
// behind TGpHttpSinkHttpClient seeks and resizes the destination stream,
// so the capture stream must be seekable; chunks must reflect appends
// only and survive truncation.

program GpForwardingStreamTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Net in '..\..\src\Gp.Net\Gp.Net.pas',
  Gp.Net.Sink.HttpClient in '..\..\src\Gp.Net\Gp.Net.Sink.HttpClient.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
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

procedure CheckInt(const Got, Want: Int64; const Name: string);
begin
  if Got <> Want then
  begin
    Writeln('FAIL ', Name, ' got ', Got, ' want ', Want);
    Halt(1);
  end;
end;

procedure FillBuf(const AText: string; var ABuf: array of Byte);
var
  I: Integer;
begin
  for I := 1 to Length(AText) do
    ABuf[I - 1] := Byte(Ord(AText[I]));
end;

function TextOf(const ABody: TBytes): string;
var
  I: Integer;
begin
  SetLength(Result, Length(ABody));
  for I := 0 to Length(ABody) - 1 do
    Result[I + 1] := Char(ABody[I]);
end;

var
  Stream: TGpForwardingStream;
  Buf: array[0..15] of Byte;
begin
  ReportMemoryLeaksOnShutdown := True;

  { Appends record chunks; Seek(0) + rewind is accepted (was EStreamError). }
  Stream := TGpForwardingStream.Create(nil);
  try
    FillBuf(' world', Buf);
    CheckInt(Stream.Write(Buf, 5), 5, 'write first five bytes');
    CheckInt(Stream.Seek(0, soBeginning), 0, 'rewind to 0');
    CheckInt(Stream.Write(Buf, 6), 6, 'write at position 0 overwrites');
    CheckInt(Stream.Total, 6, 'overwrite does not grow');
    CheckInt(Stream.Chunks.Count, 1, 'overwrite is not a new chunk');
    Stream.Position := 0;
    CheckInt(Stream.Read(Buf, 6), 6, 'read back');
  finally
    Stream.Free;
  end;

  { SetSize pre-sizing then sequential writes; SetSize truncate drops
    tail chunks and trims a partial chunk. }
  Stream := TGpForwardingStream.Create(nil);
  try
    Stream.SetSize(10);
    CheckInt(Stream.Size, 10, 'pre-sized');
    FillBuf('abcdefghij', Buf);
    CheckInt(Stream.Write(Buf, 10), 10, 'write into pre-sized');
    CheckInt(Stream.Chunks.Count, 1, 'one chunk after write');
    Stream.SetSize(4);
    CheckInt(Stream.Size, 4, 'truncated size');
    CheckInt(Stream.Chunks.Count, 1, 'partial chunk kept');
    CheckStr(TextOf(Stream.Chunks[0]), 'abcd', 'partial chunk trimmed');
    Stream.SetSize(0);
    CheckInt(Stream.Size, 0, 'cleared');
    CheckInt(Stream.Chunks.Count, 0, 'all chunks dropped on clear');
  finally
    Stream.Free;
  end;

  { NativeInt Write overload and soEnd seek. }
  Stream := TGpForwardingStream.Create(nil);
  try
    FillBuf('abc', Buf);
    CheckInt(Stream.Write(Buf, NativeInt(3)), 3, 'NativeInt write');
    CheckInt(Stream.Seek(-1, soEnd), 2, 'seek -1 from end');
    CheckInt(Stream.Read(Buf, 1), 1, 'read last byte');
    CheckInt(Buf[0], Ord('c'), 'last byte value');
  finally
    Stream.Free;
  end;

  Writeln('GpForwardingStreamTests: all checks passed');
end.
