{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.PngImage.Fmx;

// Gp.PngImage.Fmx - FMX backend for the Gp.PngImage proxy class.
// Implements PNG encoding with FMX.Graphics.TBitmap.SaveToStream (PNG).
// Use this unit in FMX applications; VCL apps use Gp.PngImage.Vcl.
// Linking this unit sets TGpPngImage.PngImageClass := TGpFmxPngImage.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Classes, Gp.PngImage;

type
  TGpFmxPngImage = class(TGpPngImage)
  public
    procedure SaveToStream(const AStream: TStream); override;
  end;

implementation

uses
  System.SysUtils, System.UITypes, FMX.Types, FMX.Graphics;

procedure TGpFmxPngImage.SaveToStream(const AStream: TStream);
var
  Bmp: FMX.Graphics.TBitmap;
  Data: TBitmapData;
  Src: PByte;
  X, Y: Integer;
begin
  Bmp := FMX.Graphics.TBitmap.Create(Width, Height);
  try
    if not Bmp.Map(TMapAccess.ReadWrite, Data) then
      raise EBitmapSavingFailed.Create('Gp.PngImage.Fmx: cannot map bitmap');
    try
      for Y := 0 to Height - 1 do
      begin
        Src := ScanlineRgb(Y);
        for X := 0 to Width - 1 do
          // TAlphaColor packs $AARRGGBB
          Data.SetPixel(X, Y, TAlphaColor($FF000000 or (Src[X * 3] shl 16) or (Src[X * 3 + 1] shl 8) or Src[X * 3 + 2]));
      end;
    finally
      Bmp.Unmap(Data);
    end;
    Bmp.SaveToStream(AStream); // PNG
  finally
    Bmp.Free;
  end;
end;

initialization
  TGpPngImage.PngImageClass := TGpFmxPngImage;

end.
