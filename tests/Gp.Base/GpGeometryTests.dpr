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
  M, M2, M3, MInv: TGpMatrix;
  PM: TGpPointF;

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

  // TGpMatrix (2D affine; x'=A*x+C*y+E, y'=B*x+D*y+F)
  M := TGpMatrix.Identity;
  PM := TGpPointF.Create(3.5, -2.25);
  Check(M.TransformPoint(PM) = PM, 'matrix identity point');
  Check(M.TransformVector(PM) = PM, 'matrix identity vector');
  Check(M.IsIdentity, 'matrix identity');
  Check(M = TGpMatrix.Create(1, 0, 0, 1, 0, 0), 'matrix identity components');
  Check(M <> TGpMatrix.Translation(1, 0), 'matrix inequality');

  M := TGpMatrix.Create(1, 2, 3, 4, 5, 6);
  CheckD(M.TransformPoint(TGpPointF.Create(7, 8)).X, 36, 'matrix transform x');   // 1*7 + 3*8 + 5
  CheckD(M.TransformPoint(TGpPointF.Create(7, 8)).Y, 52, 'matrix transform y');   // 2*7 + 4*8 + 6
  CheckD(M.TransformVector(TGpPointF.Create(7, 8)).X, 31, 'matrix vector x');     // no translation
  CheckD(M.TransformVector(TGpPointF.Create(7, 8)).Y, 46, 'matrix vector y');

  M := TGpMatrix.Translation(10, 20);
  Check(M.TransformPoint(TGpPointF.Create(1, 2)) = TGpPointF.Create(11, 22), 'matrix translation');
  M := TGpMatrix.Scaling(2, 3);
  Check(M.TransformPoint(TGpPointF.Create(4, 5)) = TGpPointF.Create(8, 15), 'matrix scaling');
  M := TGpMatrix.Scaling(4);
  Check(M.TransformPoint(TGpPointF.Create(2, 3)) = TGpPointF.Create(8, 12), 'matrix uniform scaling');
  M := TGpMatrix.Rotation(PI / 2);
  PM := M.TransformPoint(TGpPointF.Create(1, 0));
  CheckD(PM.X, 0, 'matrix rotation x');
  CheckD(PM.Y, 1, 'matrix rotation y');

  M := TGpMatrix.Translation(10, 20);
  M2 := TGpMatrix.Scaling(2, 3);
  M3 := M * M2;   // scale first, then translate
  Check(M3.TransformPoint(TGpPointF.Create(1, 1)) = TGpPointF.Create(12, 23), 'matrix multiply translate*scale');
  M3 := M2 * M;   // translate first, then scale
  Check(M3.TransformPoint(TGpPointF.Create(1, 1)) = TGpPointF.Create(22, 63), 'matrix multiply scale*translate');

  M := TGpMatrix.Create(1, 2, 3, 4, 5, 6);   // determinant -2
  Check(M.TryInverse(MInv), 'matrix inverse');
  PM := TGpPointF.Create(7, 8);
  CheckD((M * MInv).TransformPoint(PM).X, PM.X, 'matrix inverse left x');
  CheckD((M * MInv).TransformPoint(PM).Y, PM.Y, 'matrix inverse left y');
  CheckD((MInv * M).TransformPoint(PM).X, PM.X, 'matrix inverse right x');
  CheckD((MInv * M).TransformPoint(PM).Y, PM.Y, 'matrix inverse right y');
  Check(not TGpMatrix.Create(1, 2, 2, 4, 0, 0).TryInverse(MInv), 'matrix singular inverse');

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
