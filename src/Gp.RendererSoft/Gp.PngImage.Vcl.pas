{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.PngImage.Vcl;

// Gp.PngImage.Vcl - VCL backend for the Gp.PngImage proxy class.
// Implements PNG encoding with Vcl.Imaging.pngimage.TPngImage.
// Use this unit in VCL applications; FMX apps can register another backend.
// Linking this unit sets TGpPngImage.PngImageClass := TGpVclPngImage.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Classes, Gp.PngImage;

type
  TGpVclPngImage = class(TGpPngImage)
  public
    procedure SaveToStream(const AStream: TStream); override;
  end;

implementation

uses
  Vcl.Imaging.pngimage;

procedure TGpVclPngImage.SaveToStream(const AStream: TStream);
var
  Png: TPngImage;
  Src: PByte;
  Dst: pRGBLine;
  X, Y: Integer;
begin
  Png := TPngImage.CreateBlank(COLOR_RGB, 8, Width, Height);
  try
    for Y := 0 to Height - 1 do
    begin
      Src := ScanlineRgb(Y);
      Dst := pRGBLine(Png.Scanline[Y]);
      for X := 0 to Width - 1 do
      begin
        Dst^[X].rgbtRed := Src[X * 3];
        Dst^[X].rgbtGreen := Src[X * 3 + 1];
        Dst^[X].rgbtBlue := Src[X * 3 + 2];
      end;
    end;
    Png.SaveToStream(AStream);
  finally
    Png.Free;
  end;
end;

initialization
  TGpPngImage.PngImageClass := TGpVclPngImage;

end.
