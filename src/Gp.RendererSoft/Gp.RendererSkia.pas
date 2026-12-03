{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererSkia;

// Gp.RendererSkia - optional output-only Skia4Delphi sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a System.Skia.ISkCanvas; uses Gp.Color, existing
// VCL Skia4Delphi bindings (Vcl.Skia / System.Skia, Skia.Package.VCL).
// FMX also provides Skia (FMX.Skia + Skia.Package.FMX + backend selection).
// Output only; not engine. Staged: clear color + gpRenderBackground fills only.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Types, System.UITypes, System.Skia, Vcl.Skia, Vcl.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererSkiaDelphi = record
  public
    // render display list onto an existing Skia canvas; false on failure
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: System.Skia.ISkCanvas;
      const AClear: TGpRgba): Boolean; static;
    // render display list into an existing VCL bitmap via Vcl.Skia.SkiaDraw; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
  end;

implementation

function SkColor(const AColor: TGpRgba): TAlphaColor;
begin
  Result := TAlphaColor((AColor.A shl 24) or (AColor.R shl 16) or (AColor.G shl 8) or AColor.B);
end;

class function TGpRendererSkiaDelphi.RenderToCanvas(const ADisplayList: TGpDisplayList;
  const ACanvas: System.Skia.ISkCanvas; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  Paint: System.Skia.ISkPaint;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    ACanvas.Clear(SkColor(AClear));
    Paint := System.Skia.TSkPaint.Create;
    Paint.Style := System.Skia.TSkPaintStyle.Fill;
    Paint.AntiAlias := False;
    // staged paint order: display-list order; background fills only
    for I := 0 to ADisplayList.Count - 1 do
    begin
      It := ADisplayList.Item(I);
      if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
      begin
        Paint.Color := SkColor(Col);
        ACanvas.DrawRect(TRectF.Create(It.Rect.Left, It.Rect.Top,
          It.Rect.Left + It.Rect.Width, It.Rect.Top + It.Rect.Height), Paint);
      end;
    end;
    Result := True;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererSkiaDelphi.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
var
  W, H: Integer;
  DL: TGpDisplayList;
  Clr: TGpRgba;
  Drawn: Boolean;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  DL := ADisplayList; Clr := AClear; Drawn := False;
  try
    ABitmap.PixelFormat := pf32bit;
    ABitmap.SetSize(W, H);
    Vcl.Skia.SkiaDraw(ABitmap,
      procedure(const ACanvas: System.Skia.ISkCanvas)
      begin
        Drawn := RenderToCanvas(DL, ACanvas, Clr);
      end, True);
    Result := Drawn;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

end.
