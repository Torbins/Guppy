{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpColorTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckD(const A, B: Double; const Name: string);
begin
  if Abs(A - B) > 1E-6 then
  begin
    Writeln('FAIL ', Name, ' got ', A, ' want ', B);
    Halt(1);
  end;
end;

var
  C, C2: TGpColor;
  Rgba: TGpRgba;

begin
  ReportMemoryLeaksOnShutdown := True;

  C := TGpColor.Create(0.1, 0.2, 0.3);
  CheckD(C.A, 1.0, 'default alpha');
  C := TGpColor.Create(0.1, 0.2, 0.3, 0.5);
  CheckD(C.R, 0.1, 'r'); CheckD(C.G, 0.2, 'g'); CheckD(C.B, 0.3, 'b'); CheckD(C.A, 0.5, 'a');
  Check(TGpColor.FromRgba8(255, 0, 0, 255) = TGpColor.Create(1, 0, 0, 1), 'from rgba8');
  CheckD(TGpColor.FromRgba8(0, 0, 0, 128).A, 128.0 / 255.0, 'alpha8');
  Check(TGpColor.Transparent.IsTransparent, 'transparent');
  Check(TGpColor.Black = TGpColor.Create(0, 0, 0, 1), 'black');
  Check(TGpColor.White = TGpColor.Create(1, 1, 1, 1), 'white');
  Check(TGpColor.Black <> TGpColor.White, 'neq');

  // ToRgba byte conversion + clamping
  Check(TGpColor.Create(1, 0, 0, 1).ToRgba = TGpRgba.Create(255, 0, 0), 'torgba red');
  Check(TGpColor.Create(2, -1, 0.5, 1).ToRgba = TGpRgba.Create(255, 0, 128), 'torgba clamp');
  Check(TGpColor.White.ToRgba = TGpRgba.Create(255, 255, 255), 'torgba white');

  // serialize
  Check(TGpColor.Create(1, 0, 0, 1).ToCssString = 'rgb(255,0,0)', 'serialize opaque');
  Check(TGpColor.Create(0, 0, 0, 1).ToCssString = 'rgb(0,0,0)', 'serialize black');
  Check(TGpColor.Create(1, 0, 0, 0.5).ToCssString = 'rgba(255,0,0,0.5)', 'serialize alpha');
  Check(TGpColor.Create(1, 1, 1, 0).ToCssString = 'rgba(255,255,255,0)', 'serialize transparent');

  // parse CSS color subset -> TGpColor
  Check(TGpColor.TryParseCssColor('red', C) and (C = TGpColor.Create(1, 0, 0, 1)), 'parse red');
  Check(TGpColor.TryParseCssColor('white', C) and (C = TGpColor.White), 'parse white');
  Check(TGpColor.TryParseCssColor('black', C) and (C = TGpColor.Black), 'parse black');
  Check(TGpColor.TryParseCssColor('green', C) and (C.ToRgba.R = 0), 'parse green');
  Check(TGpColor.TryParseCssColor('blue', C) and (C.B = 1), 'parse blue');
  Check(TGpColor.TryParseCssColor('yellow', C) and (C.R = 1) and (C.G = 1), 'parse yellow');
  Check(TGpColor.TryParseCssColor('#f00', C) and (C = TGpColor.Create(1, 0, 0, 1)), 'parse #rgb');
  Check(TGpColor.TryParseCssColor('#ff0000', C) and (C = TGpColor.Create(1, 0, 0, 1)), 'parse #rrggbb');
  Check(TGpColor.TryParseCssColor('rgb(0,0,255)', C) and (C.B = 1), 'parse rgb()');
  Check(TGpColor.TryParseCssColor('rgb(10, 20, 30)', C) and (Round(C.R * 255) = 10), 'parse rgb spaces');
  Check(TGpColor.TryParseCssColor('transparent', C) and C.IsTransparent, 'transparent parses (33.b)');
  Check(not TGpColor.TryParseCssColor('', C), 'empty false');
  Check(not TGpColor.TryParseCssColor('currentcolor', C), 'currentcolor false');
  Check(not TGpColor.TryParseCssColor('notacolor', C), 'unknown false');

  // parse -> byte TGpRgba (moved-out TryParseCssColor)
  Check(TGpColor.TryParseCssColorRgba('red', Rgba) and (Rgba.R = 255) and (Rgba.G = 0), 'rgba parse red');
  Check(TGpColor.TryParseCssColorRgba('#00ff00', Rgba) and (Rgba.G = 255), 'rgba parse hex');
  Check(TGpColor.TryParseCssColorRgba('rgb(0,0,255)', Rgba) and (Rgba.B = 255), 'rgba parse rgb');
  Check(TGpColor.TryParseCssColorRgba('transparent', Rgba) and (Rgba.A = 0), 'rgba transparent parses (33.b)');

  // round trip
  Check(TGpColor.TryParseCssColor('rgb(10,20,30)', C2) and (C2.ToCssString = 'rgb(10,20,30)'), 'round trip');

  Writeln('PASS');
end.
