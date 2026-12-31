{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Image.Vcl;

// Gp.Image.Vcl - VCL image decoder sink for the engine (39.c).
// Linking this unit registers TGpVclImageSink as TGpImageDecoder.Sink:
// PNG (Vcl.Imaging.pngimage), JPEG (Vcl.Imaging.jpeg), GIF
// (Vcl.Imaging.GIFImg) and BMP (VCL TBitmap) decode to TGpRgba pixels
// for TGpRendererSoft.DecodeImageBytes. GIF alpha is taken from the
// composed VCL bitmap when present (staged; first frame only).
// Output only; not engine core (VCL-free units never see this).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, Gp.Types, Gp.Render;

type
  TGpVclImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

implementation

uses
  System.Math, Winapi.Windows, Vcl.Graphics, Vcl.Imaging.pngimage, Vcl.Imaging.jpeg, Vcl.Imaging.GIFImg,
  Gp.RendererSoft;

var
  // held through an interface ref only: Sink assignment shares it, and
  // finalization drops both refs without a double free
  GImageSink: IGpImageSink;

function BitmapToPixels(ABmp: Vcl.Graphics.TBitmap; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  X, Y: Integer;
  Line: PByte;
  Px: TGpRgba;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  if (ABmp = nil) or (ABmp.Width <= 0) or (ABmp.Height <= 0) then Exit;
  if Int64(ABmp.Width) * ABmp.Height > High(Integer) div SizeOf(TGpRgba) then Exit;
  // BI_RGB stores padding instead of alpha even in a 32-bit bitmap.
  var Was32 := ABmp.PixelFormat = pf32bit;
  var AlphaFormat := ABmp.AlphaFormat;
  if not Was32 then
    ABmp.PixelFormat := pf32bit;
  AWidth := ABmp.Width;
  AHeight := ABmp.Height;
  SetLength(APixels, AWidth * AHeight);
  for Y := 0 to AHeight - 1 do
  begin
    Line := ABmp.ScanLine[Y];
    for X := 0 to AWidth - 1 do
    begin
      // pf32bit scanlines are BGRA bytes
      Px := TGpRgba.Create(Line[X * 4 + 2], Line[X * 4 + 1], Line[X * 4], 255);
      if Was32 and (AlphaFormat <> afIgnored) then
        Px.A := Line[X * 4 + 3];
      if (AlphaFormat = afPremultiplied) and (Px.A > 0) and (Px.A < 255) then
      begin
        Px.R := Byte(Min(255, (Integer(Px.R) * 255 + Px.A div 2) div Px.A));
        Px.G := Byte(Min(255, (Integer(Px.G) * 255 + Px.A div 2) div Px.A));
        Px.B := Byte(Min(255, (Integer(Px.B) * 255 + Px.A div 2) div Px.A));
      end;
      APixels[Y * AWidth + X] := Px;
    end;
  end;
  Result := True;
end;

function TransparentGifToPixels(const AGif: TGIFImage; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  var Frame := AGif.Images[0];
  var Width := AGif.Width;
  var Height := AGif.Height;
  if (Width <= 0) or (Height <= 0) or (Int64(Width) * Height > High(Integer) div SizeOf(TGpRgba)) then Exit(False);
  var Pixels: TArray<TGpRgba>;
  SetLength(Pixels, Width * Height);
  var Palette := Frame.ActiveColorMap;
  if Palette = nil then Exit(False);
  var TransparentIndex := Frame.GraphicControlExtension.TransparentColorIndex;
  for var Y := 0 to Min(Frame.Height, Height - Frame.Top) - 1 do
    for var X := 0 to Min(Frame.Width, Width - Frame.Left) - 1 do
    begin
      var Index := Frame.Pixels[X, Y];
      if Index <> TransparentIndex then
      begin
        var Color := Palette.Colors[Index];
        Pixels[(Y + Frame.Top) * Width + X + Frame.Left] :=
          TGpRgba.Create(GetRValue(Color), GetGValue(Color), GetBValue(Color));
      end;
    end;
  AWidth := Width;
  AHeight := Height;
  APixels := Pixels;
  Result := True;
end;

function TGpVclImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  MS: TBytesStream;
  Bmp: Vcl.Graphics.TBitmap;
  Png: TPngImage;
  Jpg: TJPEGImage;
  Gif: TGIFImage;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  if Length(ABytes) = 0 then Exit;
  MS := TBytesStream.Create(ABytes);
  try
    Bmp := Vcl.Graphics.TBitmap.Create;
    try
      try
        if (Length(ABytes) >= 8) and (ABytes[0] = $89) and (ABytes[1] = $50) and
          (ABytes[2] = $4E) and (ABytes[3] = $47) then
        begin
          Png := TPngImage.Create;
          try
            Png.LoadFromStream(MS);
            // Assigning to TBitmap loses color-key transparency and composites partial alpha.
            if Png.TransparencyMode <> ptmNone then
              Exit(TGpRendererSoft.DecodePngBytes(ABytes, AWidth, AHeight, APixels));
            Bmp.Assign(Png);
          finally
            Png.Free;
          end;
        end
        else if (Length(ABytes) >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $D8) then
        begin
          Jpg := TJPEGImage.Create;
          try
            Jpg.LoadFromStream(MS);
            Bmp.Assign(Jpg); // TJPEGImage.Bitmap is protected; Assign draws it
          finally
            Jpg.Free;
          end;
        end
        else if (Length(ABytes) >= 4) and (ABytes[0] = Ord('G')) and (ABytes[1] = Ord('I')) and
          (ABytes[2] = Ord('F')) and (ABytes[3] = Ord('8')) then
        begin
          Gif := TGIFImage.Create;
          try
            Gif.LoadFromStream(MS);
            if (Gif.Images.Count > 0) and Gif.Images[0].Transparent then
              Exit(TransparentGifToPixels(Gif, AWidth, AHeight, APixels));
            Bmp.Assign(Gif.Bitmap);
          finally
            Gif.Free;
          end;
        end
        else if (Length(ABytes) >= 2) and (ABytes[0] = Ord('B')) and (ABytes[1] = Ord('M')) then
          Bmp.LoadFromStream(MS)
        else
          Exit;
        Result := BitmapToPixels(Bmp, AWidth, AHeight, APixels);
      except
        // corrupt/unsupported stream: decode failure (no exception escapes)
        Result := False;
      end;
    finally
      Bmp.Free;
    end;
  finally
    MS.Free;
  end;
end;

initialization
  GImageSink := TGpVclImageSink.Create;
  TGpImageDecoder.Sink := GImageSink;

finalization
  if TGpImageDecoder.Sink = GImageSink then
    TGpImageDecoder.Sink := nil;
  GImageSink := nil;

end.
