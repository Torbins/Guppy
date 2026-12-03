{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLengthTests;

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
  A, B, C: TGpLength;
  Raised: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;

  A := TGpLength.Px(10);
  Check(A.LengthUnit = gpLenPx, 'px unit');
  CheckD(A.Value, 10.0, 'px value');
  Check(not A.IsZero, 'not zero');
  Check(TGpLength.Zero.IsZero, 'zero');

  Check(TGpLength.Em(2).LengthUnit = gpLenEm, 'em');
  Check(TGpLength.Rem(1).LengthUnit = gpLenRem, 'rem');
  Check(TGpLength.Percent(50).LengthUnit = gpLenPercent, 'percent');
  Check(TGpLength.Number(1.5).LengthUnit = gpLenNumber, 'number');
  Check(TGpLength.Auto.IsAuto, 'auto');
  Check(TGpLength.Create(1, gpLenVw).LengthUnit = gpLenVw, 'vw');
  Check(TGpLength.Create(1, gpLenCm).LengthUnit = gpLenCm, 'cm');

  // operators, same unit
  B := TGpLength.Px(5);
  Check(A + B = TGpLength.Px(15), 'add px');
  Check(A - B = TGpLength.Px(5), 'sub px');
  Check(A * 2 = TGpLength.Px(20), 'mul scalar');
  Check(A / 2 = TGpLength.Px(5), 'div scalar');
  Check(-A = TGpLength.Px(-10), 'neg');
  CheckD((A * 1.5).Value, 15.0, 'mul value');
  C := TGpLength.Px(10);
  Check(A = C, 'eq'); Check(not (A <> C), 'neq'); Check(A <> B, 'neq diff');

  // incompatible units raise
  Raised := False;
  try
    C := TGpLength.Px(1) + TGpLength.Em(1);
  except
    on EConvertError do Raised := True;
  end;
  Check(Raised, 'add incompatible raises');

  // absolute vs relative classification
  Check(TGpLength.Px(1).IsAbsolute, 'px absolute');
  Check(TGpLength.Create(1, gpLenIn).IsAbsolute, 'in absolute');
  Check(not TGpLength.Px(1).IsRelative, 'px not relative');
  Check(TGpLength.Em(1).IsRelative, 'em relative');
  Check(TGpLength.Percent(1).IsRelative, 'percent relative');
  Check(TGpLength.Create(1, gpLenVw).IsRelative, 'vw relative');
  Check(not TGpLength.Px(1).IsAuto, 'px not auto');

  Writeln('PASS');
end.
