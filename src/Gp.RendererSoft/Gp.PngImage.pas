{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.PngImage;

// Gp.PngImage - framework-free proxy class for PNG image output.
// Keeps the web engine independent of VCL/FMX: actual PNG encoding is provided
// by a registered backend class (see Gp.PngImage.Vcl for TPngImage-based backend).
// API mirrors the subset of Vcl.Imaging.pngimage.TPngImage used for output.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes;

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
    // write PNG stream; backend overrides. Base raises ENotSupportedException.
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

procedure TGpPngImage.SaveToStream(const AStream: TStream);
begin
  raise ENotSupportedException.Create('Gp.PngImage: no PNG encoder backend registered');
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
