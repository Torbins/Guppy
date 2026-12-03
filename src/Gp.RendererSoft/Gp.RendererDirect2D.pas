{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererDirect2D;

// Gp.RendererDirect2D - optional output-only Direct2D sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a Vcl.Direct2D.TDirect2DCanvas using
// Direct2D canvas primitives; uses Gp.Color, existing VCL Direct2D bindings (Vcl.Direct2D /
// Winapi.D2D1), no hand-written D2D bindings. Output only; not engine.
// FMX already exposes Direct2D via FMX.Canvas.D2D + FMX framework backend selection.
// Staged: clear color + gpRenderBackground fills only.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Types, Winapi.D2D1, Vcl.Direct2D, Vcl.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererDirect2D = record
  public
    // render display list onto an existing TDirect2DCanvas; false on failure / D2D unsupported
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: Vcl.Direct2D.TDirect2DCanvas;
      const AClear: TGpRgba): Boolean; static;
    // render display list into an existing VCL bitmap via offscreen Direct2D canvas; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
    // true if Direct2D is available on this system
    class function Supported: Boolean; static;
  end;

implementation

function D2DColor(const AColor: TGpRgba): TD2D1ColorF;
begin
  Result := D2D1ColorF(AColor.R / 255.0, AColor.G / 255.0, AColor.B / 255.0, AColor.A / 255.0);
end;

class function TGpRendererDirect2D.Supported: Boolean;
begin
  Result := Vcl.Direct2D.TDirect2DCanvas.Supported;
end;

class function TGpRendererDirect2D.RenderToCanvas(const ADisplayList: TGpDisplayList;
  const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  R: TD2D1RectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    ACanvas.BeginDraw;
    try
      if Assigned(ACanvas.RenderTarget) then
        ACanvas.RenderTarget.Clear(D2DColor(AClear));
      // staged paint order: display-list order; background fills only
      for I := 0 to ADisplayList.Count - 1 do
      begin
        It := ADisplayList.Item(I);
        if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
        begin
          R.left := It.Rect.Left; R.top := It.Rect.Top;
          R.right := It.Rect.Left + It.Rect.Width; R.bottom := It.Rect.Top + It.Rect.Height;
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := Vcl.Graphics.TColor(Col.R or (Col.G shl 8) or (Col.B shl 16));
          ACanvas.FillRectangle(R);
        end;
      end;
      Result := True;
    finally
      ACanvas.EndDraw;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererDirect2D.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
var
  D2D: Vcl.Direct2D.TDirect2DCanvas;
  W, H: Integer;
  Sub: TRect;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  try
    ABitmap.PixelFormat := pf32bit;
    ABitmap.SetSize(W, H);
    Sub := TRect.Create(0, 0, W, H);
    D2D := Vcl.Direct2D.TDirect2DCanvas.Create(ABitmap.Canvas.Handle, Sub);
    try
      Result := RenderToCanvas(ADisplayList, D2D, AClear);
    finally
      D2D.Free;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

end.
