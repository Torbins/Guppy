{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Image.Fmx;

interface

uses
  System.Classes, System.Types, FMX.Graphics, FMX.Surfaces;

type
  TGpSvgBitmapCodec = class(TCustomBitmapCodec)
  public
    class function GetImageSize(const AFileName: string): TPointF; override;
    class function IsValid(const AStream: TStream): Boolean; override;
    function LoadFromFile(const AFileName: string; const ABitmap: TBitmapSurface;
      const AMaxSizeLimit: Cardinal = 0): Boolean; override;
    function LoadThumbnailFromFile(const AFileName: string; const AFitWidth, AFitHeight: Single;
      const UseEmbedded: Boolean; const ABitmap: TBitmapSurface): Boolean; override;
    function LoadFromStream(const AStream: TStream; const ABitmap: TBitmapSurface;
      const AMaxSizeLimit: Cardinal = 0): Boolean; override;
    // Required by TCustomBitmapCodec even when registered as load-only.
    function SaveToFile(const AFileName: string; const ABitmap: TBitmapSurface;
      const ASaveParams: PBitmapCodecSaveParams = nil): Boolean; override;
    function SaveToStream(const AStream: TStream; const ABitmap: TBitmapSurface;
      const AExtension: string; const ASaveParams: PBitmapCodecSaveParams = nil): Boolean; override;
  end;

// FMX's built-in bitmap stream detector does not recognize SVG.
// A pre-sized bitmap supplies the raster dimensions.
function GpLoadSvgBitmap(const AStream: TStream; const ABitmap: TBitmap): Boolean;

implementation

uses
  System.Math, System.SysUtils, System.UIConsts, FMX.Types, FMX.Canvas.D2D,
  Gp.RendererSoft, Gp.Svg.Image;

var
  GRegistered: Boolean;

function LoadSvgSurface(const AStream: TStream; const ASurface: TBitmapSurface;
  AWidth, AHeight: Integer; AMaxSize: Cardinal): Boolean;
begin
  Result := False;
  if (AStream = nil) or (ASurface = nil) then
    Exit;
  if (AWidth <= 0) or (AHeight <= 0) then
  begin
    AWidth := GpSvgDefaultSize;
    AHeight := GpSvgDefaultSize;
  end;
  var LongSide := Max(AWidth, AHeight);
  if (AMaxSize > 0) and (Cardinal(LongSide) > AMaxSize) then
  begin
    AWidth := Max(1, Integer(Int64(AWidth) * AMaxSize div LongSide));
    AHeight := Max(1, Integer(Int64(AHeight) * AMaxSize div LongSide));
  end;
  var Position := AStream.Position;
  try
    var Bytes: TBytes;
    if not GpReadSvgImage(AStream, Bytes) then
      Exit;
    var Doc := GpParseSvgImage(Bytes);
    try
      var Image: TGpCanvas;
      if not GpRenderSvgImage(Doc, AWidth, AHeight, Image) then
        Exit;
      ASurface.SetSize(AWidth, AHeight, TPixelFormat.BGRA);
      for var Y := 0 to AHeight - 1 do
        for var X := 0 to AWidth - 1 do
        begin
          var Color := Image.Pixel(X, Y);
          var ARGB := (Cardinal(Color.A) shl 24) or (Cardinal(Color.R) shl 16) or
            (Cardinal(Color.G) shl 8) or Color.B;
          ASurface.Pixels[X, Y] := PremultiplyAlpha(ARGB);
        end;
      Result := True;
    finally
      Doc.Free;
    end;
  finally
    if not Result then
      AStream.Position := Position;
  end;
end;

function LoadSvgFile(const AFileName: string; const ASurface: TBitmapSurface;
  AWidth, AHeight: Integer; AMaxSize: Cardinal): Boolean;
begin
  try
    var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      Result := LoadSvgSurface(Stream, ASurface, AWidth, AHeight, AMaxSize);
    finally
      Stream.Free;
    end;
  except
    on E: EStreamError do
      Result := False;
  end;
end;

class function TGpSvgBitmapCodec.IsValid(const AStream: TStream): Boolean;
begin
  Result := GpIsSvgImageStream(AStream);
end;

class function TGpSvgBitmapCodec.GetImageSize(const AFileName: string): TPointF;
begin
  Result := TPointF.Zero;
  try
    var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      if IsValid(Stream) then
        Result := TPointF.Create(GpSvgDefaultSize, GpSvgDefaultSize);
    finally
      Stream.Free;
    end;
  except
    on E: EStreamError do
      Exit;
  end;
end;

function TGpSvgBitmapCodec.LoadFromFile(const AFileName: string; const ABitmap: TBitmapSurface;
  const AMaxSizeLimit: Cardinal): Boolean;
begin
  Result := (ABitmap <> nil) and LoadSvgFile(AFileName, ABitmap, ABitmap.Width, ABitmap.Height, AMaxSizeLimit);
end;

function TGpSvgBitmapCodec.LoadThumbnailFromFile(const AFileName: string; const AFitWidth, AFitHeight: Single;
  const UseEmbedded: Boolean; const ABitmap: TBitmapSurface): Boolean;
begin
  if IsNan(AFitWidth) or IsNan(AFitHeight) or (Abs(AFitWidth) > MaxInt) or (Abs(AFitHeight) > MaxInt) then
    Exit(False);
  Result := LoadSvgFile(AFileName, ABitmap, Round(AFitWidth), Round(AFitHeight), 0);
end;

function TGpSvgBitmapCodec.LoadFromStream(const AStream: TStream; const ABitmap: TBitmapSurface;
  const AMaxSizeLimit: Cardinal): Boolean;
begin
  Result := (ABitmap <> nil) and LoadSvgSurface(AStream, ABitmap, ABitmap.Width, ABitmap.Height, AMaxSizeLimit);
end;

function TGpSvgBitmapCodec.SaveToFile(const AFileName: string; const ABitmap: TBitmapSurface;
  const ASaveParams: PBitmapCodecSaveParams): Boolean;
begin
  Result := False;
end;

function TGpSvgBitmapCodec.SaveToStream(const AStream: TStream; const ABitmap: TBitmapSurface;
  const AExtension: string; const ASaveParams: PBitmapCodecSaveParams): Boolean;
begin
  Result := False;
end;

function GpLoadSvgBitmap(const AStream: TStream; const ABitmap: TBitmap): Boolean;
begin
  if ABitmap = nil then
    Exit(False);
  var Surface := TBitmapSurface.Create;
  try
    Result := LoadSvgSurface(AStream, Surface, ABitmap.Width, ABitmap.Height, 0);
    if Result then
      ABitmap.Assign(Surface);
  finally
    Surface.Free;
  end;
end;

initialization
  if not TBitmapCodecManager.CodecExists('.svg') then
  begin
    TBitmapCodecManager.RegisterBitmapCodecClass('.svg', 'Scalable Vector Graphics', False, TGpSvgBitmapCodec);
    GRegistered := True;
  end;

finalization
  if GRegistered then
    TBitmapCodecManager.UnregisterBitmapCodecClass('.svg');

end.
