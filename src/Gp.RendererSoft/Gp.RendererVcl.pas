{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererVcl;

// Gp.RendererVcl - optional output-only VCL sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list with Gp.RendererSoft.TGpRendererSoft
// (all 39.a-c kinds included via the software renderer), then blits pixels
// into a Vcl.Graphics.TBitmap. Output only; not engine.
// Engine units stay VCL-free; only this unit uses VCL.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Vcl.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererVcl = record
  public
    // render display list into an existing bitmap; pf24bit; width/height set; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
    // render display list into a newly created bitmap; nil on failure (caller owns; Free)
    class function CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): Vcl.Graphics.TBitmap; static;
  end;

implementation

class function TGpRendererVcl.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
var
  Canvas: TGpCanvas;
  X, Y: Integer;
  Px: TGpRgba;
  W, H: Integer;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  try
    Canvas := TGpRendererSoft.Render(ADisplayList, W, H, AClear);
    ABitmap.PixelFormat := pf24bit;
    ABitmap.SetSize(W, H);
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        Px := Canvas.Pixel(X, Y);
        ABitmap.Canvas.Pixels[X, Y] := TColor(Px.R or (Px.G shl 8) or (Px.B shl 16));
      end;
    Result := True;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererVcl.CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): Vcl.Graphics.TBitmap;
begin
  Result := Vcl.Graphics.TBitmap.Create;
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
