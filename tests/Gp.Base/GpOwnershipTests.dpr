{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpOwnershipTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

type
  TFoo = class
    Value: Integer;
    constructor Create(const AValue: Integer);
    destructor Destroy; override;
  end;

var
  LiveCount: Integer;

constructor TFoo.Create(const AValue: Integer);
begin
  inherited Create;
  Value := AValue;
  Inc(LiveCount);
end;

destructor TFoo.Destroy;
begin
  Dec(LiveCount);
  inherited Destroy;
end;

procedure TestOwnedScope;
var
  A, B: TGpOwned<TFoo>;
begin
  A.Take(TFoo.Create(1));
  Check((not A.IsEmpty) and (A.Get.Value = 1), 'owned take');
  Check(LiveCount = 1, 'owned live after take');

  B := A;   // move
  Check(A.IsEmpty, 'owned source empty after move');
  Check((not B.IsEmpty) and (B.Get.Value = 1), 'owned dest after move');
  Check(LiveCount = 1, 'owned no dup after move');
end;   // B finalized here

procedure TestOwnedMoveFreesDest;
var
  A, B: TGpOwned<TFoo>;
begin
  A.Take(TFoo.Create(1));
  B.Take(TFoo.Create(2));
  Check(LiveCount = 2, 'owned two before move');
  B := A;   // move into non-empty dest: frees B's 2, transfers A's 1
  Check((not B.IsEmpty) and (B.Get.Value = 1), 'owned move dest value');
  Check(A.IsEmpty, 'owned move source empty');
  Check(LiveCount = 1, 'owned move freed dest old');
end;

procedure TestOwnedSelfAssign;
var
  A: TGpOwned<TFoo>;
begin
  A.Take(TFoo.Create(7));
  A := A;
  Check((not A.IsEmpty) and (A.Get.Value = 7), 'owned self assign');
  Check(LiveCount = 1, 'owned self assign live');
end;

procedure TestOwnedRelease;
var
  A: TGpOwned<TFoo>;
  F: TFoo;
begin
  A.Take(TFoo.Create(9));
  F := A.Release;
  Check(A.IsEmpty, 'owned empty after release');
  Check((F <> nil) and (F.Value = 9), 'owned release returns');
  Check(LiveCount = 1, 'owned release not freed');
  F.Free;
end;

procedure TestOwnedReset;
var
  A: TGpOwned<TFoo>;
  F2: TFoo;
begin
  A.Take(TFoo.Create(1));
  F2 := TFoo.Create(2);
  A.Reset(F2);   // frees 1, takes F2
  Check((not A.IsEmpty) and (A.Get = F2), 'owned reset instance');
  Check(LiveCount = 1, 'owned reset freed old');
  A.Reset;
  Check(A.IsEmpty, 'owned reset empty');
  Check(LiveCount = 0, 'owned reset freed');
end;

procedure TestSharedScope;
var
  A, B, C: TGpShared<TFoo>;
begin
  A := TGpShared<TFoo>.Create(TFoo.Create(1));
  Check((not A.IsEmpty) and (A.Get.Value = 1), 'shared create');
  Check(A.SharedCount = 1, 'shared count 1');
  Check(LiveCount = 1, 'shared live 1');

  B := A;
  Check((B.SharedCount = 2) and (A.SharedCount = 2), 'shared count 2');
  Check(A.Get = B.Get, 'shared same instance');
  Check(LiveCount = 1, 'shared still one instance');

  C := A;
  Check(A.SharedCount = 3, 'shared count 3');

  B.Reset;
  Check(B.IsEmpty and (B.SharedCount = 0), 'shared reset empty');
  Check(A.SharedCount = 2, 'shared count 2 after reset');
  Check(LiveCount = 1, 'shared not freed yet');
end;   // A, C finalized

procedure TestSharedSelfAssign;
var
  A, B: TGpShared<TFoo>;
begin
  A := TGpShared<TFoo>.Create(TFoo.Create(3));
  A := A;
  Check((not A.IsEmpty) and (A.SharedCount = 1), 'shared self assign');
  B := A;
  Check((A.SharedCount = 2) and (B.SharedCount = 2), 'shared pair');
  B := B;
  Check(B.SharedCount = 2, 'shared self assign pair');
  A := B;   // re-share same cell from another alias
  Check((A.SharedCount = 2) and (B.SharedCount = 2), 'shared re-alias');
  Check(A.Get = B.Get, 'shared re-alias instance');
  Check(LiveCount = 1, 'shared one instance');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  LiveCount := 0;

  TestOwnedScope;
  Check(LiveCount = 0, 'owned scope freed');

  TestOwnedMoveFreesDest;
  Check(LiveCount = 0, 'owned move scope freed');

  TestOwnedSelfAssign;
  Check(LiveCount = 0, 'owned self-assign scope freed');

  TestOwnedRelease;
  Check(LiveCount = 0, 'owned release scope freed');

  TestOwnedReset;
  Check(LiveCount = 0, 'owned reset scope freed');

  TestSharedScope;
  Check(LiveCount = 0, 'shared scope freed');

  TestSharedSelfAssign;
  Check(LiveCount = 0, 'shared self-assign scope freed');

  Writeln('PASS');
end.
