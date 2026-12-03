{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpGeometryTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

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
  if Abs(A - B) > 1E-9 then
  begin
    Writeln('FAIL ', Name, ' got ', A, ' want ', B);
    Halt(1);
  end;
end;

var
  P, P2: TGpPointF;
  R, R2: TGpRectF;
  I, I2: TGpInsets;

begin
  ReportMemoryLeaksOnShutdown := True;

  // TGpPointF
  P := TGpPointF.Create(1.5, -2.25);
  CheckD(P.X, 1.5, 'pointf x'); CheckD(P.Y, -2.25, 'pointf y');
  P2 := TGpPointF.Create(0.5, 0.75);
  Check(P + P2 = TGpPointF.Create(2.0, -1.5), 'pointf add');
  Check(P - P2 = TGpPointF.Create(1.0, -3.0), 'pointf sub');
  Check(P = TGpPointF.Create(1.5, -2.25), 'pointf eq');
  Check(P <> P2, 'pointf neq');

  // TGpRectF
  R := TGpRectF.Create(1.0, 2.0, 10.0, 4.0);
  CheckD(R.Left, 1.0, 'rectf left'); CheckD(R.Top, 2.0, 'rectf top');
  CheckD(R.Width, 10.0, 'rectf width'); CheckD(R.Height, 4.0, 'rectf height');
  CheckD(R.Right, 11.0, 'rectf right'); CheckD(R.Bottom, 6.0, 'rectf bottom');
  Check(not R.IsEmpty, 'rectf not empty');
  Check(TGpRectF.Create(0, 0, 0, 5).IsEmpty, 'rectf empty width');
  Check(TGpRectF.Create(0, 0, 5, -1).IsEmpty, 'rectf empty height');
  Check(R.Contains(1.0, 2.0), 'rectf contains tl');
  Check(R.Contains(5.5, 3.5), 'rectf contains inside');
  Check(not R.Contains(11.0, 2.0), 'rectf excludes right edge');
  Check(not R.Contains(0.0, 2.0), 'rectf excludes left-1');
  Check(R.ContainsPoint(TGpPointF.Create(5.5, 3.5)), 'rectf contains point');
  CheckD(R.Offset(1.0, 1.0).Left, 2.0, 'rectf offset left');
  CheckD(R.Offset(1.0, 1.0).Top, 3.0, 'rectf offset top');
  CheckD(R.Offset(1.0, 1.0).Width, 10.0, 'rectf offset keeps width');
  CheckD(R.Inflate(1.0, 2.0).Left, 0.0, 'rectf inflate left');
  CheckD(R.Inflate(1.0, 2.0).Width, 12.0, 'rectf inflate width');
  CheckD(R.Inflate(1.0, 2.0).Height, 8.0, 'rectf inflate height');
  Check(R = TGpRectF.Create(1.0, 2.0, 10.0, 4.0), 'rectf eq');
  Check(R <> TGpRectF.Create(1.0, 2.0, 10.0, 4.1), 'rectf neq');

  // TGpInsets
  I := TGpInsets.Create(1.0, 2.0, 3.0, 4.0);
  CheckD(I.Left, 1.0, 'insets left'); CheckD(I.Top, 2.0, 'insets top');
  CheckD(I.Right, 3.0, 'insets right'); CheckD(I.Bottom, 4.0, 'insets bottom');
  Check(not I.IsEmpty, 'insets not empty');
  Check(TGpInsets.Create(0, 0, 0, 0).IsEmpty, 'insets empty');
  Check(TGpInsets.CreateSymmetric(5.0, 7.0) = TGpInsets.Create(5.0, 7.0, 5.0, 7.0), 'insets symmetric');
  Check(TGpInsets.CreateAll(3.0) = TGpInsets.Create(3.0, 3.0, 3.0, 3.0), 'insets all');
  I2 := TGpInsets.Create(1.0, 2.0, 3.0, 4.0);
  Check(I = I2, 'insets eq'); Check(not (I <> I2), 'insets neq');

  // fractional values preserved
  R2 := TGpRectF.Create(0.25, 0.5, 100.125, 50.5);
  CheckD(R2.Left, 0.25, 'rectf frac left'); CheckD(R2.Width, 100.125, 'rectf frac width');

  Writeln('PASS');
end.
