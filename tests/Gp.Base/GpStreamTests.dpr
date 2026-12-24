{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpStreamTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Stream in '..\..\src\Gp.Base\Gp.Stream.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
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

procedure CheckStr(const Got, Want: string; const Name: string);
begin
  if Got <> Want then
  begin
    Writeln('FAIL ', Name, ' got "', Got, '" want "', Want, '"');
    Halt(1);
  end;
end;

function BytesEqual(const A, B: TBytes): Boolean;
var
  I: Integer;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

var
  S: TGpMemoryStream;
  R: TGpByteReader;
  W: TGpByteWriter;
  Buf: TBytes;
  U8: Byte;
  U16: Word;
  U32: Cardinal;
  I32: Integer;
  Dec: TGpStreamingTextDecoder;
  Chunk: string;
  More: Boolean;
  Async: TGpAsyncStream;
  Promise: TGpPromise<Integer>;
  StrValue: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  { ---------- TGpMemoryStream write/read/seek/size ---------- }
  S := TGpMemoryStream.Create;
  try
    W := TGpByteWriter.Create(S);
    try
      Check(W.WriteUInt32LE($12345678), 'write u32le');
      Check(W.WriteUInt16BE($ABCD), 'write u16be');
      Check(W.WriteByte($0A), 'write byte');
    finally
      W := Default(TGpByteWriter);
    end;
    CheckInt(S.Position, 7, 'position after writes');
    CheckInt(S.Size, 7, 'size after writes');

    S.Position := 0;
    R := TGpByteReader.Create(S);
    try
      Check(R.ReadUInt32LE(U32), 'read u32le');
      CheckInt(U32, $12345678, 'u32le value');
      Check(R.ReadUInt16BE(U16), 'read u16be');
      CheckInt(U16, $ABCD, 'u16be value');
      Check(R.ReadUInt8(U8), 'read u8');
      CheckInt(U8, $0A, 'u8 value');
      CheckInt(R.Stream.Position, 7, 'reader position');
    finally
      R := Default(TGpByteReader);
    end;

    { seek from end / current }
    CheckInt(S.Seek(-2, soEnd), 5, 'seek -2 from end');
    CheckInt(S.Position, 5, 'position after seek end');
    CheckInt(S.Seek(1, soCurrent), 6, 'seek +1 from current');
    CheckInt(S.Position, 6, 'position after seek current');
    CheckInt(S.Seek(0, soBeginning), 0, 'seek to beginning');
  finally
    S.Free;
  end;

  { ---------- TGpByteReader / Writer primitive round-trip ---------- }
  S := TGpMemoryStream.Create;
  try
    W := TGpByteWriter.Create(S);
    try
      Check(W.WriteUInt8($FF), 'write u8');
      Check(W.WriteUInt16LE($1234), 'write u16le');
      Check(W.WriteUInt16BE($5678), 'write u16be');
      Check(W.WriteUInt32LE($DEADBEEF), 'write u32le');
      Check(W.WriteUInt32BE($CAFEBABE), 'write u32be');
      Check(W.WriteInt32LE(-1), 'write i32le');
      Check(W.WriteInt32BE($11223344), 'write i32be');
    finally
      W := Default(TGpByteWriter);
    end;
    S.Position := 0;
    R := TGpByteReader.Create(S);
    try
      Check(R.ReadUInt8(U8), 'read u8');
      CheckInt(U8, $FF, 'u8 value');
      Check(R.ReadUInt16LE(U16), 'read u16le');
      CheckInt(U16, $1234, 'u16le value');
      Check(R.ReadUInt16BE(U16), 'read u16be');
      CheckInt(U16, $5678, 'u16be value');
      Check(R.ReadUInt32LE(U32), 'read u32le');
      CheckInt(U32, $DEADBEEF, 'u32le value');
      Check(R.ReadUInt32BE(U32), 'read u32be');
      CheckInt(U32, $CAFEBABE, 'u32be value');
      Check(R.ReadInt32LE(I32), 'read i32le');
      CheckInt(I32, -1, 'i32le value');
      Check(R.ReadInt32BE(I32), 'read i32be');
      CheckInt(I32, $11223344, 'i32be value');
      Check(R.EndOfStream, 'end of stream');
    finally
      R := Default(TGpByteReader);
    end;
  finally
    S.Free;
  end;

  { ---------- TGpBytesStream read-only ---------- }
  Buf := TBytes.Create($01, $02, $03, $04, $05);
  S := TGpMemoryStream.Create(Buf);
  try
    R := TGpByteReader.Create(S);
    try
      Check(R.ReadUInt8(U8), 'bytes stream read u8');
      CheckInt(U8, $01, 'bytes stream u8');
      CheckInt(S.Position, 1, 'bytes stream position');
      CheckInt(S.Size, 5, 'bytes stream size');
      { writes are ignored on the read-only view }
      W := TGpByteWriter.Create(S);
      try
        Check(W.WriteByte($99), 'bytes stream write (ignored)');
      finally
        W := Default(TGpByteWriter);
      end;
      CheckInt(S.Size, 5, 'bytes stream size unchanged after write');
    finally
      R := Default(TGpByteReader);
    end;
  finally
    S.Free;
  end;

  { ---------- TGpBytesStream: read-only view over a TBytes ---------- }
  var BS := TGpBytesStream.Create(TBytes.Create($01, $02, $03));
  try
    var ReadBuf: TBytes;
    SetLength(ReadBuf, 3);
    CheckInt(BS.Read(ReadBuf, 0, 3), 3, 'bytes view read count');
    CheckInt(ReadBuf[2], $03, 'bytes view read value');
    CheckInt(BS.Write(TBytes.Create($FF), 0, 1), 0, 'bytes view write returns 0');
    CheckInt(BS.Position, 3, 'bytes view write leaves position');
    CheckInt(BS.Size, 3, 'bytes view size');
  finally
    BS.Free;
  end;

  { ---------- ReadAll / CopyTo ---------- }
  S := TGpMemoryStream.Create;
  W := TGpByteWriter.Create(S);
  try
    Check(W.WriteString('hello world', TGpTextEncoding.Utf8), 'write string');
  finally
    W := Default(TGpByteWriter);
  end;
  S.Position := 0;
  Buf := S.ReadAll;
  Check(BytesEqual(Buf, TBytes.Create(104, 101, 108, 108, 111, 32, 119, 111, 114, 108, 100)), 'read all');

  { CopyTo }
  S.Position := 0;
  var Dest := TGpMemoryStream.Create;
  try
    CheckInt(S.CopyTo(Dest), 11, 'copy to');
    CheckInt(Dest.Size, 11, 'dest size after copy');
    Dest.Position := 0;
    StrValue := '';
    Check(TGpTextEncoding.Utf8.TryDecode(Dest.ReadAll, StrValue), 'copy to content decode');
    CheckStr(StrValue, 'hello world', 'copy to content');
  finally
    Dest.Free;
  end;
  S.Free;

  { ---------- String read/write round-trip ---------- }
  S := TGpMemoryStream.Create;
  try
    W := TGpByteWriter.Create(S);
    try
      Check(W.WriteString('caf' + #$E9, TGpTextEncoding.Utf8), 'write utf8 string');
    finally
      W := Default(TGpByteWriter);
    end;
    S.Position := 0;
    R := TGpByteReader.Create(S);
    try
      StrValue := R.ReadString(5, TGpTextEncoding.Utf8);
      CheckStr(StrValue, 'caf' + #$E9, 'read utf8 string');
    finally
      R := Default(TGpByteReader);
    end;
  finally
    S.Free;
  end;

  { ---------- ReadLine ---------- }
  S := TGpMemoryStream.Create;
  W := TGpByteWriter.Create(S);
  try
    Check(W.WriteString('line1' + #13 + #10 + 'line2' + #10, TGpTextEncoding.Utf8), 'write lines');
  finally
    W := Default(TGpByteWriter);
  end;
  S.Position := 0;
  R := TGpByteReader.Create(S);
  try
    Check(R.ReadLine(StrValue), 'read line 1');
    CheckStr(StrValue, 'line1', 'line 1');
    Check(R.ReadLine(StrValue), 'read line 2');
    CheckStr(StrValue, 'line2', 'line 2');
    Check(not R.ReadLine(StrValue), 'read line eof');
  finally
    R := Default(TGpByteReader);
  end;
  S.Free;

  { ---------- Incremental decoding: chunked ---------- }
  S := TGpMemoryStream.Create;
  W := TGpByteWriter.Create(S);
  try
    Check(W.WriteString('hello', TGpTextEncoding.Utf8), 'write hello');
  finally
    W := Default(TGpByteWriter);
  end;
  S.Position := 0;
  Dec := TGpStreamingTextDecoder.Create(TGpTextEncoding.Utf8, S, 1);
  try
    StrValue := '';
    More := True;
    while More do
    begin
      More := Dec.ReadChunk(Chunk);
      StrValue := StrValue + Chunk;
    end;
    CheckStr(StrValue, 'hello', 'incremental chunked (1 byte/chunk)');
  finally
    Dec.Free;
  end;
  S.Free;

  { ---------- Incremental decoding: split UTF-8 ---------- }
  { U+00E9 = UTF-8 bytes C3 A9, split across chunk boundary }
  S := TGpMemoryStream.Create(TBytes.Create($C3, $A9));
  Dec := TGpStreamingTextDecoder.Create(TGpTextEncoding.Utf8, S, 1);
  try
    StrValue := '';
    More := True;
    while More do
    begin
      More := Dec.ReadChunk(Chunk);
      StrValue := StrValue + Chunk;
    end;
    CheckStr(StrValue, #$E9, 'incremental split UTF-8 sequence');
  finally
    Dec.Free;
  end;
  S.Free;

  { ---------- Incremental decoding: huge ---------- }
  var Big := '';
  for var I := 0 to 9999 do
    Big := Big + 'abc';
  S := TGpMemoryStream.Create(TGpTextEncoding.Utf8.Encode(Big));
  Dec := TGpStreamingTextDecoder.Create(TGpTextEncoding.Utf8, S, 100);
  try
    StrValue := Dec.ReadAll;
    CheckStr(StrValue, Big, 'incremental huge read all');
  finally
    Dec.Free;
  end;
  S.Free;

  { ---------- TGpAsyncStream ---------- }
  S := TGpMemoryStream.Create;
  W := TGpByteWriter.Create(S);
  try
    Check(W.WriteUInt32LE($AABBCCDD), 'async write seed');
  finally
    W := Default(TGpByteWriter);
  end;
  S.Position := 0;
  Async := TGpAsyncStream.Create(S);
  try
    Buf := TBytes.Create(0, 0, 0, 0);
    Promise := Async.ReadAsync(Buf, 0, 4);
    { Async delivery uses TThread.Queue (main-thread message pump), which a
      console app does not run. Just verify the promise was handed back. }
    Check(Promise <> nil, 'async promise returned');
    Check(not Promise.IsResolved, 'async promise not resolved yet');
    Promise.Free;
  finally
    Async.Free;
    S.Free;
  end;

  Writeln('GpStreamTests: all checks passed');
end.
