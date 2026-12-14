{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Stream;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections,
  Gp.Base, Gp.TextEncoding, Gp.Task;

type
  { Abstract readable/writable seekable byte stream. Concrete implementations
    are TGpMemoryStream (growable buffer) and TGpBytesStream (read-only view). }
  TGpStream = class abstract
  public
    function Read(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; virtual; abstract;
    function Write(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; virtual; abstract;
    function Seek(const AOffset: Int64; const AOrigin: TSeekOrigin): Int64; virtual; abstract;
    function GetPosition: Int64; virtual; abstract;
    procedure SetPosition(const AValue: Int64); virtual; abstract;
    function GetSize: Int64; virtual; abstract;
    procedure SetSize(const AValue: Int64); virtual; abstract;
    property Position: Int64 read GetPosition write SetPosition;
    property Size: Int64 read GetSize write SetSize;
    { Single-byte I/O. }
    function ReadByte(out AByte: Byte): Boolean; virtual;
    procedure WriteByte(const AByte: Byte); virtual;
    { Block I/O. }
    function ReadBytes(out ABuffer: TBytes; ACount: Integer): Integer; virtual;
    function ReadAll: TBytes; virtual;
    function CopyTo(const ADest: TGpStream; ACount: Int64 = -1): Int64; virtual;
    { String I/O, encoded/decoded with AEncoding. }
    function ReadString(const AByteCount: Integer; const AEncoding: TGpTextEncoding): string; virtual;
    function WriteString(const AValue: string; const AEncoding: TGpTextEncoding): Integer; virtual;
  end;

  { Growable in-memory stream. }
  TGpMemoryStream = class(TGpStream)
  strict private
    FBuffer: TBytes;
    FPosition: Int64;
    FSize: Int64;
    procedure EnsureCapacity(const ANeeded: Int64);
  public
    constructor Create; overload;
    constructor Create(const ABytes: TBytes); overload;
    destructor Destroy; override;
    function Read(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; override;
    function Write(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; override;
    function Seek(const AOffset: Int64; const AOrigin: TSeekOrigin): Int64; override;
    function GetPosition: Int64; override;
    procedure SetPosition(const AValue: Int64); override;
    function GetSize: Int64; override;
    procedure SetSize(const AValue: Int64); override;
    function ToBytes: TBytes;
    property Buffer: TBytes read FBuffer;
  end;

  { Read-only view over an existing TBytes buffer (does not own it). }
  TGpBytesStream = class(TGpStream)
  strict private
    FBuffer: TBytes;
    FPosition: Int64;
  public
    constructor Create(const ABytes: TBytes);
    function Read(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; override;
    function Write(const ABuffer: TBytes; AOffset, ACount: Integer): Integer; override;
    function Seek(const AOffset: Int64; const AOrigin: TSeekOrigin): Int64; override;
    function GetPosition: Int64; override;
    procedure SetPosition(const AValue: Int64); override;
    function GetSize: Int64; override;
    procedure SetSize(const AValue: Int64); override;
  end;

  { Byte reader: primitive (LE/BE) + string I/O over a TGpStream. Non-owning. }
  TGpByteReader = record
  strict private
    FStream: TGpStream;
  public
    constructor Create(const AStream: TGpStream);
    property Stream: TGpStream read FStream;
    function ReadByte(out AByte: Byte): Boolean;
    function ReadBytes(out ABuffer: TBytes; ACount: Integer): Integer;
    function ReadUInt8(out AValue: Byte): Boolean;
    function ReadUInt16LE(out AValue: Word): Boolean;
    function ReadUInt16BE(out AValue: Word): Boolean;
    function ReadUInt32LE(out AValue: Cardinal): Boolean;
    function ReadUInt32BE(out AValue: Cardinal): Boolean;
    function ReadInt32LE(out AValue: Integer): Boolean;
    function ReadInt32BE(out AValue: Integer): Boolean;
    function ReadString(const AByteCount: Integer; const AEncoding: TGpTextEncoding): string;
    function ReadLine(out ALine: string): Boolean;  // up to LF; trailing CR stripped
    function ReadAll: TBytes;
    function EndOfStream: Boolean;
  end;

  { Byte writer: primitive (LE/BE) + string I/O over a TGpStream. Non-owning. }
  TGpByteWriter = record
  strict private
    FStream: TGpStream;
  public
    constructor Create(const AStream: TGpStream);
    property Stream: TGpStream read FStream;
    function WriteByte(const AByte: Byte): Boolean;
    function WriteBytes(const ABuffer: TBytes; ACount: Integer = -1): Boolean;
    function WriteUInt8(const AValue: Byte): Boolean;
    function WriteUInt16LE(const AValue: Word): Boolean;
    function WriteUInt16BE(const AValue: Word): Boolean;
    function WriteUInt32LE(const AValue: Cardinal): Boolean;
    function WriteUInt32BE(const AValue: Cardinal): Boolean;
    function WriteInt32LE(const AValue: Integer): Boolean;
    function WriteInt32BE(const AValue: Integer): Boolean;
    function WriteString(const AValue: string; const AEncoding: TGpTextEncoding): Boolean;
  end;

  { Async read/write over a TGpStream on a background thread.
    The destructor waits for in-flight operations (pumping the
    main-thread queue when destroyed there), so the wrapped stream
    must be freed only after this TGpAsyncStream. Cancelling via the
    returned promise does not stop already-running work; it runs to
    completion against the still-live stream. }
  TGpAsyncStream = class
  strict private
    FStream: TGpStream;
    FPending: TList<TEvent>;
    FLock: TCriticalSection;
    function RunOp(const ABuffer: TBytes; AOffset, ACount: Integer;
      const AIsWrite: Boolean): TGpPromise<Integer>;
    procedure PrunePending;
  public
    constructor Create(const AStream: TGpStream);
    destructor Destroy; override;
    property Stream: TGpStream read FStream;
    function ReadAsync(const ABuffer: TBytes; AOffset, ACount: Integer): TGpPromise<Integer>;
    function WriteAsync(const ABuffer: TBytes; AOffset, ACount: Integer): TGpPromise<Integer>;
  end;

  { Incremental text decoder over a byte stream (uses TGpTextDecoder, step 8.c).
    Feeds the stream in fixed-size chunks and returns decoded text. }
  TGpStreamingTextDecoder = class
  strict private
    FDecoder: TGpTextDecoder;
    FReader: TGpByteReader;
    FChunkSize: Integer;
  public
    constructor Create(const AEncoding: TGpTextEncoding; const AStream: TGpStream;
      const AChunkSize: Integer = 4096; const AMode: TGpTextDecodeMode = gpDecodeReplacement);
    destructor Destroy; override;
    function ReadChunk(out AText: string): Boolean;  // False at end of stream (AText holds final Finish text)
    function ReadAll: string;
    property Decoder: TGpTextDecoder read FDecoder;
    property ChunkSize: Integer read FChunkSize write FChunkSize;
    function GetHasError: Boolean; inline;
    property HasError: Boolean read GetHasError;
  end;

implementation

const
  CDefaultChunkSize = 4096;

{ TGpStream }

function TGpStream.ReadByte(out AByte: Byte): Boolean;
var
  Buf: TBytes;
  ARead: Integer;
begin
  SetLength(Buf, 1);
  ARead := Read(Buf, 0, 1);
  if ARead = 1 then
  begin
    AByte := Buf[0];
    Result := True;
  end
  else
    Result := False;
end;

procedure TGpStream.WriteByte(const AByte: Byte);
var
  Buf: TBytes;
begin
  SetLength(Buf, 1);
  Buf[0] := AByte;
  Write(Buf, 0, 1);
end;

function TGpStream.ReadBytes(out ABuffer: TBytes; ACount: Integer): Integer;
begin
  SetLength(ABuffer, ACount);
  Result := Read(ABuffer, 0, ACount);
  if Result < ACount then
    SetLength(ABuffer, Result);
end;

function TGpStream.ReadAll: TBytes;
var
  Chunk: TBytes;
  ARead: Integer;
  Total: Integer;
begin
  SetLength(Result, 0);
  Total := 0;
  SetLength(Chunk, CDefaultChunkSize);
  while True do
  begin
    ARead := Read(Chunk, 0, Length(Chunk));
    if ARead = 0 then
      Break;
    if Total + ARead > Length(Result) then
      SetLength(Result, Total + ARead);
    Move(Chunk[0], Result[Total], ARead);
    Inc(Total, ARead);
  end;
  SetLength(Result, Total);
end;

function TGpStream.CopyTo(const ADest: TGpStream; ACount: Int64 = -1): Int64;
var
  Chunk: TBytes;
  ARead: Integer;
  Copied: Int64;
  ToRead: Integer;
begin
  Result := 0;
  if ADest = nil then
    Exit;
  SetLength(Chunk, CDefaultChunkSize);
  Copied := 0;
  while True do
  begin
    if ACount >= 0 then
    begin
      ToRead := CDefaultChunkSize;
      if Copied + ToRead > ACount then
        ToRead := Integer(ACount - Copied);
      if ToRead <= 0 then
        Break;
    end
    else
      ToRead := Length(Chunk);
    ARead := Read(Chunk, 0, ToRead);
    if ARead = 0 then
      Break;
    ADest.Write(Chunk, 0, ARead);
    Inc(Copied, ARead);
    Result := Copied;
  end;
end;

function TGpStream.ReadString(const AByteCount: Integer;
  const AEncoding: TGpTextEncoding): string;
var
  Buf: TBytes;
  ARead: Integer;
  Value: string;
begin
  Result := '';
  if AByteCount <= 0 then
    Exit;
  SetLength(Buf, AByteCount);
  ARead := Read(Buf, 0, AByteCount);
  if ARead = 0 then
    Exit;
  if AEncoding.TryDecode(Copy(Buf, 0, ARead), Value, gpDecodeReplacement) then
    Result := Value;
end;

function TGpStream.WriteString(const AValue: string;
  const AEncoding: TGpTextEncoding): Integer;
var
  Buf: TBytes;
begin
  Buf := AEncoding.Encode(AValue);
  Result := Write(Buf, 0, Length(Buf));
end;

{ TGpMemoryStream }

constructor TGpMemoryStream.Create;
begin
  inherited Create;
  FBuffer := nil;
  FPosition := 0;
  FSize := 0;
end;

constructor TGpMemoryStream.Create(const ABytes: TBytes);
begin
  inherited Create;
  FBuffer := nil;
  FPosition := 0;
  FSize := 0;
  if Length(ABytes) > 0 then
  begin
    FBuffer := Copy(ABytes, 0, Length(ABytes));
    FSize := Length(ABytes);
    FPosition := 0;
  end;
end;

destructor TGpMemoryStream.Destroy;
begin
  FBuffer := nil;
  inherited;
end;

procedure TGpMemoryStream.EnsureCapacity(const ANeeded: Int64);
var
  NewCap: Int64;
begin
  if Length(FBuffer) >= ANeeded then
    Exit;
  NewCap := Length(FBuffer);
  if NewCap = 0 then
    NewCap := 16;
  while NewCap < ANeeded do
    NewCap := NewCap * 2;
  SetLength(FBuffer, NewCap);
end;

function TGpMemoryStream.Read(const ABuffer: TBytes; AOffset, ACount: Integer): Integer;
var
  Available: Int64;
  ToRead: Int64;
begin
  Result := 0;
  if (ACount <= 0) or (FPosition >= FSize) then
    Exit;
  Available := FSize - FPosition;
  ToRead := ACount;
  if ToRead > Available then
    ToRead := Available;
  if ToRead > 0 then
  begin
    Move(FBuffer[FPosition], ABuffer[AOffset], ToRead);
    FPosition := FPosition + ToRead;
    Result := ToRead;
  end;
end;

function TGpMemoryStream.Write(const ABuffer: TBytes; AOffset, ACount: Integer): Integer;
var
  Needed: Int64;
begin
  Result := 0;
  if ACount <= 0 then
    Exit;
  Needed := FPosition + ACount;
  EnsureCapacity(Needed);
  Move(ABuffer[AOffset], FBuffer[FPosition], ACount);
  FPosition := FPosition + ACount;
  if FPosition > FSize then
    FSize := FPosition;
  Result := ACount;
end;

function TGpMemoryStream.Seek(const AOffset: Int64; const AOrigin: TSeekOrigin): Int64;
var
  NewPos: Int64;
begin
  case AOrigin of
    soBeginning: NewPos := AOffset;
    soCurrent: NewPos := FPosition + AOffset;
    soEnd: NewPos := FSize + AOffset;
  else
    NewPos := FPosition;
  end;
  if NewPos < 0 then
    NewPos := 0;
  FPosition := NewPos;
  Result := FPosition;
end;

function TGpMemoryStream.GetPosition: Int64;
begin
  Result := FPosition;
end;

procedure TGpMemoryStream.SetPosition(const AValue: Int64);
begin
  if AValue < 0 then
    FPosition := 0
  else
    FPosition := AValue;
end;

function TGpMemoryStream.GetSize: Int64;
begin
  Result := FSize;
end;

procedure TGpMemoryStream.SetSize(const AValue: Int64);
begin
  if AValue < 0 then
    Exit;
  EnsureCapacity(AValue);
  FSize := AValue;
  if FPosition > FSize then
    FPosition := FSize;
end;

function TGpMemoryStream.ToBytes: TBytes;
begin
  Result := Copy(FBuffer, 0, FSize);
end;

{ TGpBytesStream }

constructor TGpBytesStream.Create(const ABytes: TBytes);
begin
  inherited Create;
  FBuffer := ABytes;
  FPosition := 0;
end;

function TGpBytesStream.Read(const ABuffer: TBytes; AOffset, ACount: Integer): Integer;
var
  Available: Int64;
  ToRead: Int64;
begin
  Result := 0;
  if (ACount <= 0) or (FPosition >= Length(FBuffer)) then
    Exit;
  Available := Length(FBuffer) - FPosition;
  ToRead := ACount;
  if ToRead > Available then
    ToRead := Available;
  if ToRead > 0 then
  begin
    Move(FBuffer[FPosition], ABuffer[AOffset], ToRead);
    FPosition := FPosition + ToRead;
    Result := ToRead;
  end;
end;

function TGpBytesStream.Write(const ABuffer: TBytes; AOffset, ACount: Integer): Integer;
begin
  Result := 0;  // read-only
end;

function TGpBytesStream.Seek(const AOffset: Int64; const AOrigin: TSeekOrigin): Int64;
var
  NewPos: Int64;
begin
  case AOrigin of
    soBeginning: NewPos := AOffset;
    soCurrent: NewPos := FPosition + AOffset;
    soEnd: NewPos := Length(FBuffer) + AOffset;
  else
    NewPos := FPosition;
  end;
  if NewPos < 0 then
    NewPos := 0;
  if NewPos > Length(FBuffer) then
    NewPos := Length(FBuffer);
  FPosition := NewPos;
  Result := FPosition;
end;

function TGpBytesStream.GetPosition: Int64;
begin
  Result := FPosition;
end;

procedure TGpBytesStream.SetPosition(const AValue: Int64);
begin
  if AValue < 0 then
    FPosition := 0
  else if AValue > Length(FBuffer) then
    FPosition := Length(FBuffer)
  else
    FPosition := AValue;
end;

function TGpBytesStream.GetSize: Int64;
begin
  Result := Length(FBuffer);
end;

procedure TGpBytesStream.SetSize(const AValue: Int64);
begin
  // read-only
end;

{ TGpByteReader }

constructor TGpByteReader.Create(const AStream: TGpStream);
begin
  FStream := AStream;
end;

function TGpByteReader.ReadByte(out AByte: Byte): Boolean;
begin
  Result := FStream.ReadByte(AByte);
end;

function TGpByteReader.ReadBytes(out ABuffer: TBytes; ACount: Integer): Integer;
begin
  Result := FStream.ReadBytes(ABuffer, ACount);
end;

function TGpByteReader.ReadUInt8(out AValue: Byte): Boolean;
begin
  Result := ReadByte(AValue);
end;

function TGpByteReader.ReadUInt16LE(out AValue: Word): Boolean;
var
  Buf: TBytes;
  Read: Integer;
begin
  Result := False;
  SetLength(Buf, 2);
  Read := FStream.Read(Buf, 0, 2);
  if Read < 2 then
    Exit;
  AValue := Word(Buf[0]) or (Word(Buf[1]) shl 8);
  Result := True;
end;

function TGpByteReader.ReadUInt16BE(out AValue: Word): Boolean;
var
  Buf: TBytes;
  Read: Integer;
begin
  Result := False;
  SetLength(Buf, 2);
  Read := FStream.Read(Buf, 0, 2);
  if Read < 2 then
    Exit;
  AValue := (Word(Buf[0]) shl 8) or Word(Buf[1]);
  Result := True;
end;

function TGpByteReader.ReadUInt32LE(out AValue: Cardinal): Boolean;
var
  Buf: TBytes;
  Read: Integer;
begin
  Result := False;
  SetLength(Buf, 4);
  Read := FStream.Read(Buf, 0, 4);
  if Read < 4 then
    Exit;
  AValue := Cardinal(Buf[0]) or (Cardinal(Buf[1]) shl 8) or
    (Cardinal(Buf[2]) shl 16) or (Cardinal(Buf[3]) shl 24);
  Result := True;
end;

function TGpByteReader.ReadUInt32BE(out AValue: Cardinal): Boolean;
var
  Buf: TBytes;
  Read: Integer;
begin
  Result := False;
  SetLength(Buf, 4);
  Read := FStream.Read(Buf, 0, 4);
  if Read < 4 then
    Exit;
  AValue := (Cardinal(Buf[0]) shl 24) or (Cardinal(Buf[1]) shl 16) or
    (Cardinal(Buf[2]) shl 8) or Cardinal(Buf[3]);
  Result := True;
end;

function TGpByteReader.ReadInt32LE(out AValue: Integer): Boolean;
var
  U: Cardinal;
begin
  Result := ReadUInt32LE(U);
  if Result then
    AValue := Integer(U);
end;

function TGpByteReader.ReadInt32BE(out AValue: Integer): Boolean;
var
  U: Cardinal;
begin
  Result := ReadUInt32BE(U);
  if Result then
    AValue := Integer(U);
end;

function TGpByteReader.ReadString(const AByteCount: Integer;
  const AEncoding: TGpTextEncoding): string;
begin
  Result := FStream.ReadString(AByteCount, AEncoding);
end;

function TGpByteReader.ReadLine(out ALine: string): Boolean;
var
  B: Byte;
  SB: TBytes;
begin
  Result := False;
  ALine := '';
  SetLength(SB, 0);
  while FStream.ReadByte(B) do
  begin
    if B = Ord(#10) then
    begin
      Result := True;
      Break;
    end;
    if B <> Ord(#13) then
    begin
      SetLength(SB, Length(SB) + 1);
      SB[High(SB)] := B;
    end;
  end;
  TGpTextEncoding.Utf8.TryDecode(SB, ALine, gpDecodeReplacement);
end;

function TGpByteReader.ReadAll: TBytes;
begin
  Result := FStream.ReadAll;
end;

function TGpByteReader.EndOfStream: Boolean;
begin
  Result := FStream.Position >= FStream.Size;
end;

{ TGpByteWriter }

constructor TGpByteWriter.Create(const AStream: TGpStream);
begin
  FStream := AStream;
end;

function TGpByteWriter.WriteByte(const AByte: Byte): Boolean;
begin
  FStream.WriteByte(AByte);
  Result := True;
end;

function TGpByteWriter.WriteBytes(const ABuffer: TBytes; ACount: Integer = -1): Boolean;
var
  Count: Integer;
begin
  if ACount < 0 then
    Count := Length(ABuffer)
  else
    Count := ACount;
  FStream.Write(ABuffer, 0, Count);
  Result := True;
end;

function TGpByteWriter.WriteUInt8(const AValue: Byte): Boolean;
begin
  Result := WriteByte(AValue);
end;

function TGpByteWriter.WriteUInt16LE(const AValue: Word): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 2);
  Buf[0] := Byte(AValue and $FF);
  Buf[1] := Byte((AValue shr 8) and $FF);
  FStream.Write(Buf, 0, 2);
  Result := True;
end;

function TGpByteWriter.WriteUInt16BE(const AValue: Word): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 2);
  Buf[0] := Byte((AValue shr 8) and $FF);
  Buf[1] := Byte(AValue and $FF);
  FStream.Write(Buf, 0, 2);
  Result := True;
end;

function TGpByteWriter.WriteUInt32LE(const AValue: Cardinal): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 4);
  Buf[0] := Byte(AValue and $FF);
  Buf[1] := Byte((AValue shr 8) and $FF);
  Buf[2] := Byte((AValue shr 16) and $FF);
  Buf[3] := Byte((AValue shr 24) and $FF);
  FStream.Write(Buf, 0, 4);
  Result := True;
end;

function TGpByteWriter.WriteUInt32BE(const AValue: Cardinal): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 4);
  Buf[0] := Byte((AValue shr 24) and $FF);
  Buf[1] := Byte((AValue shr 16) and $FF);
  Buf[2] := Byte((AValue shr 8) and $FF);
  Buf[3] := Byte(AValue and $FF);
  FStream.Write(Buf, 0, 4);
  Result := True;
end;

function TGpByteWriter.WriteInt32LE(const AValue: Integer): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 4);
  Buf[0] := Byte(AValue and $FF);
  Buf[1] := Byte((AValue shr 8) and $FF);
  Buf[2] := Byte((AValue shr 16) and $FF);
  Buf[3] := Byte((AValue shr 24) and $FF);
  FStream.Write(Buf, 0, 4);
  Result := True;
end;

function TGpByteWriter.WriteInt32BE(const AValue: Integer): Boolean;
var
  Buf: TBytes;
begin
  SetLength(Buf, 4);
  Buf[0] := Byte((AValue shr 24) and $FF);
  Buf[1] := Byte((AValue shr 16) and $FF);
  Buf[2] := Byte((AValue shr 8) and $FF);
  Buf[3] := Byte(AValue and $FF);
  FStream.Write(Buf, 0, 4);
  Result := True;
end;

function TGpByteWriter.WriteString(const AValue: string;
  const AEncoding: TGpTextEncoding): Boolean;
var
  W: Integer;
begin
  W := FStream.WriteString(AValue, AEncoding);
  Result := W >= 0;
end;

{ TGpAsyncStream }

constructor TGpAsyncStream.Create(const AStream: TGpStream);
begin
  inherited Create;
  FStream := AStream;
  FPending := TList<TEvent>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpAsyncStream.Destroy;
var
  Done: TEvent;
  I: Integer;
  IsMain: Boolean;
begin
  IsMain := TThread.CurrentThread.ThreadID = MainThreadID;
  for I := 0 to FPending.Count - 1 do
  begin
    Done := FPending[I];
    // Wait for the worker to leave the stream. Pumping the main
    // queue lets the queued completion run (it is cancellation-
    // checked, so a promise freed by the caller stays safe) instead
    // of stranding it (and its captures) in the thread queue.
    while Done.WaitFor(5) = wrTimeout do
      if IsMain then
        CheckSynchronize(5);
  end;
  if IsMain then
    CheckSynchronize(0);
  for I := 0 to FPending.Count - 1 do
    FPending[I].Free;
  FPending.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TGpAsyncStream.PrunePending;
var
  I: Integer;
begin
  FLock.Enter;
  try
    for I := FPending.Count - 1 downto 0 do
      if FPending[I].WaitFor(0) = wrSignaled then
      begin
        FPending[I].Free;
        FPending.Delete(I);
      end;
  finally
    FLock.Leave;
  end;
end;

function TGpAsyncStream.RunOp(const ABuffer: TBytes; AOffset, ACount: Integer;
  const AIsWrite: Boolean): TGpPromise<Integer>;
var
  Promise: TGpPromise<Integer>;
  Cancellation: IGpPromiseCancellation;
  Done: TEvent;
  Stream: TGpStream;
begin
  Promise := TGpPromise<Integer>.Create;
  Cancellation := Promise.Cancellation;
  Result := Promise;
  Done := TEvent.Create(nil, True, False, '');
  PrunePending;
  FLock.Enter;
  try
    FPending.Add(Done);
  finally
    FLock.Leave;
  end;
  Stream := FStream;
  TThread.CreateAnonymousThread(
    procedure
    var
      R: TGpResult<Integer, TGpError>;
    begin
      try
        if Cancellation.IsCancelled then
          Exit;
        try
          if AIsWrite then
            R := TGpResult<Integer, TGpError>.Ok(Stream.Write(ABuffer, AOffset, ACount))
          else
            R := TGpResult<Integer, TGpError>.Ok(Stream.Read(ABuffer, AOffset, ACount));
        except
          on E: Exception do
            R := TGpResult<Integer, TGpError>.Err(
              TGpError.Create(GpStatusError, E.ClassName + ': ' + E.Message));
        end;
        try
          TThread.Queue(nil,
            procedure
            begin
              if Cancellation.IsCancelled then
                Exit;
              try
                Promise.Complete(R); // no exception crosses thread
              except
              end;
            end);
        except
        end;
      finally
        Done.SetEvent;
      end;
    end).Start;
end;

function TGpAsyncStream.ReadAsync(const ABuffer: TBytes; AOffset, ACount: Integer): TGpPromise<Integer>;
begin
  Result := RunOp(ABuffer, AOffset, ACount, False);
end;

function TGpAsyncStream.WriteAsync(const ABuffer: TBytes; AOffset, ACount: Integer): TGpPromise<Integer>;
begin
  Result := RunOp(ABuffer, AOffset, ACount, True);
end;

{ TGpStreamingTextDecoder }

constructor TGpStreamingTextDecoder.Create(const AEncoding: TGpTextEncoding;
  const AStream: TGpStream; const AChunkSize: Integer; const AMode: TGpTextDecodeMode);
begin
  inherited Create;
  FDecoder := TGpTextDecoder.Create(AEncoding, AMode);
  FReader := TGpByteReader.Create(AStream);
  if AChunkSize > 0 then
    FChunkSize := AChunkSize
  else
    FChunkSize := CDefaultChunkSize;
end;

destructor TGpStreamingTextDecoder.Destroy;
begin
  FDecoder.Free;
  inherited;
end;

function TGpStreamingTextDecoder.ReadChunk(out AText: string): Boolean;
var
  Chunk: TBytes;
  ARead: Integer;
begin
  Result := False;
  AText := '';
  SetLength(Chunk, FChunkSize);
  ARead := FReader.Stream.Read(Chunk, 0, Length(Chunk));
  if ARead = 0 then
  begin
    AText := FDecoder.Finish;
    Result := False;
    Exit;
  end;
  AText := FDecoder.Feed(Copy(Chunk, 0, ARead));
  Result := True;
end;

function TGpStreamingTextDecoder.ReadAll: string;
var
  Chunk: string;
  More: Boolean;
begin
  Result := '';
  repeat
    More := ReadChunk(Chunk);
    Result := Result + Chunk;
  until not More;
end;

function TGpStreamingTextDecoder.GetHasError: Boolean;
begin
  Result := FDecoder.HasError;
end;

end.
