{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererFmx;

// Gp.RendererFmx - optional output-only FMX sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a FMX.Graphics.TCanvas using FMX canvas
// primitives (Clear + FillRect; BeginScene/EndScene); the FMX framework chooses
// the actual rendering technology (Direct2D / GPU / Skia / software). No engine
// pixel copying. Staged: clear color + gpRenderBackground fills only.
// Engine units stay framework-free; only this unit uses Gp.Color, FMX.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.UITypes, System.Types, FMX.Types, FMX.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererFmx = record
  public
    // render display list onto an FMX canvas; framework picks rendering backend; false on failure
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
      const AWidth, AHeight: Integer; const AClear: TGpRgba): Boolean; static;
    // render display list into an existing FMX bitmap (its canvas); width/height set; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: FMX.Graphics.TBitmap): Boolean; static;
    // render display list into a newly created FMX bitmap; nil on failure (caller owns; Free)
    class function CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): FMX.Graphics.TBitmap; static;
  end;

implementation

function FmxColor(const AColor: TGpRgba): TAlphaColor;
begin
  Result := TAlphaColor($FF000000 or AColor.R or (AColor.G shl 8) or (AColor.B shl 16));
end;

class function TGpRendererFmx.RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
  const AWidth, AHeight: Integer; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  R: TRectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    if not ACanvas.BeginScene then Exit;
    try
      ACanvas.Clear(FmxColor(AClear));
      // staged paint order: display-list order; background fills only
      for I := 0 to ADisplayList.Count - 1 do
      begin
        It := ADisplayList.Item(I);
        if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
        begin
          R := RectF(It.Rect.Left, It.Rect.Top, It.Rect.Left + It.Rect.Width, It.Rect.Top + It.Rect.Height);
          ACanvas.Fill.Kind := TBrushKind.Solid;
          ACanvas.Fill.Color := FmxColor(Col);
          ACanvas.FillRect(R, 1.0);
        end;
      end;
      Result := True;
    finally
      ACanvas.EndScene;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererFmx.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: FMX.Graphics.TBitmap): Boolean;
var
  W, H: Integer;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  try
    ABitmap.SetSize(W, H);
    Result := RenderToCanvas(ADisplayList, ABitmap.Canvas, W, H, AClear);
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererFmx.CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): FMX.Graphics.TBitmap;
begin
  Result := FMX.Graphics.TBitmap.Create;
  try
    if not RenderToBitmap(ADisplayList, AWidth, AHeight, AClear, Result) then
    begin
      Result.Free;
      Result := nil;
    end;
  except
    Result.Free;
    Result := nil;
  end;
end;

end.
