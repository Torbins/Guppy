{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Image;

interface

uses
  System.Classes, System.SysUtils, Gp.Dom, Gp.RendererSoft;

const
  GpSvgDefaultSize = 256;

function GpReadSvgImage(const AStream: TStream; out ABytes: TBytes): Boolean;
function GpParseSvgImage(const ABytes: TBytes): TGpDocument;
function GpIsSvgImageStream(const AStream: TStream): Boolean;
function GpRenderSvgImage(const ADocument: TGpDocument; AWidth, AHeight: Integer;
  out ACanvas: TGpCanvas): Boolean;

implementation

uses
  Gp.Layout, Gp.Loader, Gp.MimeType, Gp.Render, Gp.Svg.Resource, Gp.Types, Gp.Url;

function GpReadSvgImage(const AStream: TStream; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  Result := False;
  if AStream = nil then
    Exit;
  var Remaining := AStream.Size - AStream.Position;
  if (Remaining <= 0) or (Remaining > 8 * 1024 * 1024) then
    Exit;
  SetLength(ABytes, Integer(Remaining));
  AStream.ReadBuffer(ABytes[0], Integer(Remaining));
  Result := True;
end;

function GpParseSvgImage(const ABytes: TBytes): TGpDocument;
begin
  var Resource := Default(TGpResource);
  Resource.Body := ABytes;
  TGpMimeType.TryParse('image/svg+xml', Resource.MimeType);
  TGpUrl.TryParse('about:blank', Resource.FinalUrl);
  Result := TGpSvgResourceLoader.ParseSvgResource(Resource);
end;

function GpIsSvgImageStream(const AStream: TStream): Boolean;
begin
  if AStream = nil then
    Exit(False);
  var Position := AStream.Position;
  try
    // The VCL tries registered probes even for unrelated image formats.
    var First: Byte;
    if AStream.Read(First, SizeOf(First)) = 0 then
      Exit(False);
    if First in [$EF, $FE, $FF] then
    begin
      var Next: Byte;
      if (AStream.Read(Next, SizeOf(Next)) = 0) or
        not (((First = $EF) and (Next = $BB)) or ((First = $FE) and (Next = $FF)) or
          ((First = $FF) and (Next = $FE))) then
        Exit(False);
    end
    else if not (First in [0, 9, 10, 13, 32, Ord('<')]) then
      Exit(False);
    AStream.Position := Position;
    var Bytes: TBytes;
    if not GpReadSvgImage(AStream, Bytes) then
      Exit(False);
    var Doc := GpParseSvgImage(Bytes);
    Result := Doc <> nil;
    Doc.Free;
  finally
    AStream.Position := Position;
  end;
end;

function GpRenderSvgImage(const ADocument: TGpDocument; AWidth, AHeight: Integer;
  out ACanvas: TGpCanvas): Boolean;
begin
  Result := False;
  if (ADocument = nil) or (AWidth <= 0) or (AHeight <= 0) or
    (Int64(AWidth) * AHeight > 16 * 1024 * 1024) then
    Exit;
  var Box := TGpLayout.BuildSvgImage(ADocument, AWidth, AHeight);
  try
    ACanvas := TGpRendererSoft.Render(TGpRender.BuildDisplayList(Box),
      AWidth, AHeight, TGpRgba.Create(0, 0, 0, 0));
    Result := True;
  finally
    Box.Free;
  end;
end;

end.
