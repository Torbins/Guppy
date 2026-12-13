{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Image.Fmx;

// Gp.Image.Fmx - FMX image decoder sink for the engine (39.c).
// Linking this unit registers TGpFmxImageSink as TGpImageDecoder.Sink:
// FMX.Graphics.TBitmap.LoadFromStream sniffs the stream and decodes
// PNG/JPEG/GIF/BMP... via the registered FMX bitmap codecs (on Windows
// the WIC codecs from FMX.Canvas.D2D, the default Win64 FMX canvas).
// Alpha comes from the decoded bitmap. Output only; not engine core.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, Gp.Types, Gp.Render;

type
  TGpFmxImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

implementation

uses
  System.UITypes, FMX.Types, FMX.Graphics;

var
  // held through an interface ref only (see Gp.Image.Vcl)
  GImageSink: IGpImageSink;

function TGpFmxImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  MS: TBytesStream;
  Bmp: FMX.Graphics.TBitmap;
  Data: TBitmapData;
  X, Y: Integer;
  C: TAlphaColor;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  if Length(ABytes) = 0 then Exit;
  MS := TBytesStream.Create(ABytes);
  try
    Bmp := FMX.Graphics.TBitmap.Create;
    try
      try
        Bmp.LoadFromStream(MS);
      except
        Exit; // unknown/corrupt format: decode failure (no exception escapes)
      end;
      if (Bmp.Width <= 0) or (Bmp.Height <= 0) then Exit;
      if not Bmp.Map(TMapAccess.ReadWrite, Data) then Exit;
      try
        AWidth := Bmp.Width;
        AHeight := Bmp.Height;
        SetLength(APixels, AWidth * AHeight);
        for Y := 0 to AHeight - 1 do
          for X := 0 to AWidth - 1 do
          begin
            C := Data.GetPixel(X, Y);
            // TAlphaColor packs $AARRGGBB (named colors in System.UITypes)
            APixels[Y * AWidth + X] := TGpRgba.Create(
              Byte((C shr 16) and $FF), Byte((C shr 8) and $FF),
              Byte(C and $FF), Byte((C shr 24) and $FF));
          end;
        Result := True;
      finally
        Bmp.Unmap(Data);
      end;
    finally
      Bmp.Free;
    end;
  finally
    MS.Free;
  end;
end;

initialization
  GImageSink := TGpFmxImageSink.Create;
  TGpImageDecoder.Sink := GImageSink;

finalization
  if TGpImageDecoder.Sink is TGpFmxImageSink then
    TGpImageDecoder.Sink := nil;
  GImageSink := nil;

end.
