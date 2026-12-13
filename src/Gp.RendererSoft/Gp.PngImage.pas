{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.PngImage;

// Gp.PngImage - framework-free proxy class for PNG image output.
// Keeps the web engine independent of VCL/FMX: a registered backend class
// (see Gp.PngImage.Vcl for TPngImage-based backend) takes precedence, and
// the base class itself encodes headlessly in core (40.b: System.ZLib
// deflate + CRC32, filter-0 rows) so no backend needs to be linked.
// API mirrors the subset of Vcl.Imaging.pngimage.TPngImage used for output.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.ZLib;

type
  TGpPngImage = class;

  TGpPngImageClass = class of TGpPngImage;

  TGpPngImage = class
  private
    FWidth: Integer;
    FHeight: Integer;
    FPixels: TArray<Byte>; // RGB8, Width*Height*3, top-down scanlines
  public
    constructor CreateBlank(const AWidth, AHeight: Integer); virtual; // 8-bit RGB (COLOR_RGB)
    // factory: instantiates the registered backend class (PngImageClass)
    class function CreateRgb8(const AWidth, AHeight: Integer): TGpPngImage; static;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    procedure SetPixelRgb(const X, Y: Integer; const R, G, B: Byte);
    function ScanlineRgb(const Y: Integer): PByte; // Width*3 bytes, RGB order
    // write PNG stream; backend overrides. Base encodes in core (40.b).
    procedure SaveToStream(const AStream: TStream); virtual;
    function SaveToRawByteString: RawByteString;
    // registered backend; default TGpPngImage (no encoder); set by backend unit initialization
    class var PngImageClass: TGpPngImageClass;
  end;

implementation

constructor TGpPngImage.CreateBlank(const AWidth, AHeight: Integer);
begin
  inherited Create;
  FWidth := AWidth;
  FHeight := AHeight;
  if FWidth < 0 then FWidth := 0;
  if FHeight < 0 then FHeight := 0;
  SetLength(FPixels, FWidth * FHeight * 3);
end;

class function TGpPngImage.CreateRgb8(const AWidth, AHeight: Integer): TGpPngImage;
var
  Cls: TGpPngImageClass;
begin
  Cls := PngImageClass;
  if Cls = nil then Cls := TGpPngImage;
  Result := Cls.CreateBlank(AWidth, AHeight);
end;

procedure TGpPngImage.SetPixelRgb(const X, Y: Integer; const R, G, B: Byte);
var
  Off: Integer;
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  Off := (Y * FWidth + X) * 3;
  FPixels[Off] := R;
  FPixels[Off + 1] := G;
  FPixels[Off + 2] := B;
end;

function TGpPngImage.ScanlineRgb(const Y: Integer): PByte;
begin
  if (Y < 0) or (Y >= FHeight) or (FWidth = 0) then
    Result := nil
  else
    Result := @FPixels[Y * FWidth * 3];
end;

procedure WriteBe32(const AStream: TStream; const AValue: Cardinal);
var
  B: array[0..3] of Byte;
begin
  B[0] := Byte(AValue shr 24);
  B[1] := Byte(AValue shr 16);
  B[2] := Byte(AValue shr 8);
  B[3] := Byte(AValue);
  AStream.WriteBuffer(B, 4);
end;

procedure TGpPngImage.SaveToStream(const AStream: TStream);
// 40.b core encoder (documented choice: System.ZLib deflate + CRC32 —
// the same zlib the core PNG decoder inflates with; no extra dependency).
// RGB8, non-interlaced, filter type 0 on every row (staged simplicity).
var
  Raw, Compressed: TBytes;
  MS: TMemoryStream;
  ZS: TZCompressionStream;
  Y: Integer;
  Line: PByte;

  procedure WriteChunk(const AType: string; const AData: TBytes; const ALen: Integer);
  var
    Crc: UInt32;
    I: Integer;
  begin
    WriteBe32(AStream, Cardinal(ALen));
    Crc := crc32(0, nil, 0);
    for I := 1 to 4 do
    begin
      var TB := Byte(Ord(AType[I]));
      AStream.WriteBuffer(TB, 1);
      Crc := crc32(Crc, @TB, 1);
    end;
    if ALen > 0 then
    begin
      AStream.WriteBuffer(AData[0], ALen);
      Crc := crc32(Crc, @AData[0], Cardinal(ALen));
    end;
    WriteBe32(AStream, Crc);
  end;

begin
  if (FWidth <= 0) or (FHeight <= 0) or (AStream = nil) then Exit;
  // raw scanlines: filter byte 0 + RGB per row
  SetLength(Raw, FHeight * (1 + FWidth * 3));
  for Y := 0 to FHeight - 1 do
  begin
    Raw[Y * (1 + FWidth * 3)] := 0;
    Line := ScanlineRgb(Y);
    if Line <> nil then
      Move(Line^, Raw[Y * (1 + FWidth * 3) + 1], FWidth * 3);
  end;
  MS := TMemoryStream.Create;
  try
    ZS := TZCompressionStream.Create(MS);
    try
      ZS.WriteBuffer(Raw[0], Length(Raw));
    finally
      ZS.Free;
    end;
    SetLength(Compressed, Integer(MS.Size));
    if MS.Size > 0 then
      Move(MS.Memory^, Compressed[0], Integer(MS.Size));
  finally
    MS.Free;
  end;
  AStream.WriteBuffer(TBytes.Create($89, $50, $4E, $47, $0D, $0A, $1A, $0A)[0], 8);
  SetLength(Raw, 13);
  Raw[0] := Byte((FWidth shr 24) and $FF);
  Raw[1] := Byte((FWidth shr 16) and $FF);
  Raw[2] := Byte((FWidth shr 8) and $FF);
  Raw[3] := Byte(FWidth and $FF);
  Raw[4] := Byte((FHeight shr 24) and $FF);
  Raw[5] := Byte((FHeight shr 16) and $FF);
  Raw[6] := Byte((FHeight shr 8) and $FF);
  Raw[7] := Byte(FHeight and $FF);
  Raw[8] := 8;  // bit depth
  Raw[9] := 2;  // color type RGB
  Raw[10] := 0; // compression
  Raw[11] := 0; // filter
  Raw[12] := 0; // interlace
  WriteChunk('IHDR', Raw, 13);
  WriteChunk('IDAT', Compressed, Length(Compressed));
  WriteChunk('IEND', Raw, 0);
end;

function TGpPngImage.SaveToRawByteString: RawByteString;
var
  Stream: TMemoryStream;
  Size: NativeInt;
begin
  Result := '';
  try
    Stream := TMemoryStream.Create;
    try
      SaveToStream(Stream);
      Size := Stream.Size;
      if Size > 0 then
      begin
        SetLength(Result, Integer(Size));
        Move(Stream.Memory^, Result[1], Size);
      end;
    finally
      Stream.Free;
    end;
  except
    // no exceptions across boundaries; empty output on encoder failure
    Result := '';
  end;
end;

initialization
  TGpPngImage.PngImageClass := TGpPngImage;

end.
