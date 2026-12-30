{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Image.Vcl;

interface

uses
  System.Classes, System.SysUtils, System.Types, Winapi.Windows, Vcl.Graphics;

type
  TGpSvgGraphic = class(TGraphic)
  private
    FSource: TBytes;
    FBitmap: TBitmap;
    FWidth, FHeight: Integer;
    function Rasterize(AWidth, AHeight: Integer): TBitmap;
  protected
    procedure AssignTo(Dest: TPersistent); override;
    procedure Draw(ACanvas: TCanvas; const Rect: TRect); override;
    procedure DrawTransparent(ACanvas: TCanvas; const Rect: TRect; Opacity: Byte); override;
    function GetEmpty: Boolean; override;
    function GetHeight: Integer; override;
    function GetTransparent: Boolean; override;
    function GetWidth: Integer; override;
    function GetSupportsPartialTransparency: Boolean; override;
    procedure SetHeight(Value: Integer); override;
    procedure SetWidth(Value: Integer); override;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    class function CanLoadFromStream(Stream: TStream): Boolean; override;
    procedure LoadFromStream(Stream: TStream); override;
    procedure SaveToStream(Stream: TStream); override;
    procedure LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE); override;
    procedure SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE); override;
    procedure SetSize(AWidth, AHeight: Integer); override;
  end;

implementation

uses
  Gp.RendererSoft, Gp.Svg.Image;

constructor TGpSvgGraphic.Create;
begin
  inherited;
  FWidth := GpSvgDefaultSize;
  FHeight := GpSvgDefaultSize;
end;

destructor TGpSvgGraphic.Destroy;
begin
  FBitmap.Free;
  inherited;
end;

procedure TGpSvgGraphic.Assign(Source: TPersistent);
begin
  if Source = Self then
    Exit;
  if Source is TGpSvgGraphic then
  begin
    var Svg := TGpSvgGraphic(Source);
    FreeAndNil(FBitmap);
    FSource := Svg.FSource;
    FWidth := Svg.FWidth;
    FHeight := Svg.FHeight;
    Changed(Self);
  end
  else
    inherited;
end;

procedure TGpSvgGraphic.AssignTo(Dest: TPersistent);
begin
  if Dest is TBitmap then
  begin
    var Bitmap := TBitmap(Dest);
    if Empty then
      Bitmap.Assign(nil)
    else if Bitmap.Empty then
      Bitmap.Assign(Rasterize(Width, Height))
    else
      Bitmap.Assign(Rasterize(Bitmap.Width, Bitmap.Height));
  end
  else
    inherited;
end;

function TGpSvgGraphic.Rasterize(AWidth, AHeight: Integer): TBitmap;
begin
  if (FBitmap <> nil) and (FBitmap.Width = AWidth) and (FBitmap.Height = AHeight) then
    Exit(FBitmap);
  var Doc := GpParseSvgImage(FSource);
  try
    var Image: TGpCanvas;
    if not GpRenderSvgImage(Doc, AWidth, AHeight, Image) then
      raise EInvalidGraphic.Create('Cannot rasterize SVG at the requested size');
    var Bitmap := TBitmap.Create;
    try
      Bitmap.PixelFormat := pf32bit;
      Bitmap.SetSize(AWidth, AHeight);
      for var Y := 0 to AHeight - 1 do
      begin
        var Dest: PRGBQuad := Bitmap.ScanLine[Y];
        for var X := 0 to AWidth - 1 do
        begin
          var Color := Image.Pixel(X, Y);
          Dest.rgbBlue := Color.B;
          Dest.rgbGreen := Color.G;
          Dest.rgbRed := Color.R;
          Dest.rgbReserved := Color.A;
          Inc(Dest);
        end;
      end;
      Bitmap.AlphaFormat := afPremultiplied; // TBitmap converts the straight-alpha scanlines.
      FBitmap.Free;
      FBitmap := Bitmap;
      Bitmap := nil;
    finally
      Bitmap.Free;
    end;
    Result := FBitmap;
  finally
    Doc.Free;
  end;
end;

procedure TGpSvgGraphic.Draw(ACanvas: TCanvas; const Rect: TRect);
begin
  if not Empty and not Rect.IsEmpty then
    ACanvas.StretchDraw(Rect, Rasterize(Rect.Width, Rect.Height));
end;

procedure TGpSvgGraphic.DrawTransparent(ACanvas: TCanvas; const Rect: TRect; Opacity: Byte);
begin
  if not Empty and not Rect.IsEmpty then
    ACanvas.Draw(Rect.Left, Rect.Top, Rasterize(Rect.Width, Rect.Height), Opacity);
end;

function TGpSvgGraphic.GetEmpty: Boolean;
begin
  Result := Length(FSource) = 0;
end;

function TGpSvgGraphic.GetHeight: Integer;
begin
  Result := FHeight;
end;

function TGpSvgGraphic.GetTransparent: Boolean;
begin
  Result := not Empty;
end;

function TGpSvgGraphic.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TGpSvgGraphic.GetSupportsPartialTransparency: Boolean;
begin
  Result := True;
end;

procedure TGpSvgGraphic.SetHeight(Value: Integer);
begin
  SetSize(FWidth, Value);
end;

procedure TGpSvgGraphic.SetWidth(Value: Integer);
begin
  SetSize(Value, FHeight);
end;

procedure TGpSvgGraphic.SetSize(AWidth, AHeight: Integer);
begin
  if (AWidth <= 0) or (AHeight <= 0) then
    raise EInvalidGraphic.Create('SVG dimensions must be positive');
  if (FWidth <> AWidth) or (FHeight <> AHeight) then
  begin
    FWidth := AWidth;
    FHeight := AHeight;
    Changed(Self);
  end;
end;

class function TGpSvgGraphic.CanLoadFromStream(Stream: TStream): Boolean;
begin
  Result := GpIsSvgImageStream(Stream);
end;

procedure TGpSvgGraphic.LoadFromStream(Stream: TStream);
begin
  var Position := Stream.Position;
  var Bytes: TBytes;
  try
    if not GpReadSvgImage(Stream, Bytes) then
      raise EInvalidGraphic.Create('Invalid SVG image');
    var Doc := GpParseSvgImage(Bytes);
    if Doc = nil then
      raise EInvalidGraphic.Create('Invalid SVG image');
    Doc.Free;
  except
    Stream.Position := Position;
    raise;
  end;
  FreeAndNil(FBitmap);
  FSource := Bytes;
  Changed(Self);
end;

procedure TGpSvgGraphic.SaveToStream(Stream: TStream);
begin
  if not Empty then
    Stream.WriteBuffer(FSource[0], Length(FSource));
end;

procedure TGpSvgGraphic.LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE);
begin
  raise EInvalidGraphic.Create('SVG clipboard format is not supported');
end;

procedure TGpSvgGraphic.SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE);
begin
  if Empty then
    raise EInvalidGraphic.Create('Empty SVG image');
  Rasterize(Width, Height).SaveToClipboardFormat(AFormat, AData, APalette);
end;

initialization
  System.Classes.RegisterClass(TGpSvgGraphic);
  TPicture.RegisterFileFormat('svg', 'Scalable Vector Graphics', TGpSvgGraphic);

finalization
  TPicture.UnregisterGraphicClass(TGpSvgGraphic);
  System.Classes.UnRegisterClass(TGpSvgGraphic);

end.
