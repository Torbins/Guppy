{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpSignalTests;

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
  TLog = class
    Items: TArray<string>;
    procedure Add(const S: string);
  end;

procedure TLog.Add(const S: string);
begin
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)] := S;
end;

procedure TestEmitOrderAndValue;
var
  Sig: TGpSignal<Integer>;
  Log: TLog;
  Sub1, Sub2: TGpSubscription;
begin
  Sig := TGpSignal<Integer>.Create;
  Log := TLog.Create;
  try
    Sig.Subscribe(procedure(const V: Integer) begin Log.Add('a' + IntToStr(V)); end, Sub1);
    Sig.Subscribe(procedure(const V: Integer) begin Log.Add('b' + IntToStr(V)); end, Sub2);
    Check(Sig.Count = 2, 'two subscribers');
    Sig.Emit(5);
    Check(Length(Log.Items) = 2, 'both called');
    Check((Log.Items[0] = 'a5') and (Log.Items[1] = 'b5'), 'order + value');
    Check(Sub1.IsActive and Sub2.IsActive, 'active');
  finally
    Sub1.Unsubscribe;
    Sub2.Unsubscribe;
    Log.Free;
    Sig.Free;
  end;
end;

procedure TestUnsubscribe;
var
  Sig: TGpSignal<Integer>;
  Hits: Integer;
  Sub: TGpSubscription;
begin
  Hits := 0;
  Sig := TGpSignal<Integer>.Create;
  try
    Sig.Subscribe(procedure(const V: Integer) begin Inc(Hits); end, Sub);
    Sig.Emit(1);
    Check(Hits = 1, 'hit once');
    Sub.Unsubscribe;
    Check(not Sub.IsActive, 'inactive after unsubscribe');
    Check(Sig.Count = 0, 'removed');
    Sig.Emit(1);
    Check(Hits = 1, 'not called after unsubscribe');
    Sub.Unsubscribe;   // idempotent
    Check(Sig.Count = 0, 'double unsubscribe safe');
  finally
    Sig.Free;
  end;
end;

procedure TestAutoUnsubscribeOnScopeExit;
var
  Sig: TGpSignal<Integer>;
  Hits: Integer;
begin
  Hits := 0;
  Sig := TGpSignal<Integer>.Create;
  try
    begin
      var Sub: TGpSubscription;
      Sig.Subscribe(procedure(const V: Integer) begin Inc(Hits); end, Sub);
      Check(Sig.Count = 1, 'subscribed in scope');
      Sig.Emit(1);
      Check(Hits = 1, 'hit in scope');
    end;   // Sub scope exit -> auto unsubscribe
    Check(Sig.Count = 0, 'auto-unsubscribed on scope exit');
    Sig.Emit(1);
    Check(Hits = 1, 'not called after scope exit');
  finally
    Sig.Free;
  end;
end;

procedure TestUnsubscribeViaSignal;
var
  Sig: TGpSignal<Integer>;
  Hits: Integer;
  Sub: TGpSubscription;
begin
  Hits := 0;
  Sig := TGpSignal<Integer>.Create;
  try
    Sig.Subscribe(procedure(const V: Integer) begin Inc(Hits); end, Sub);
    Check(Sub.IsActive, 'active before Sig.Unsubscribe');
    Sig.Unsubscribe(Sub);
    Check(not Sub.IsActive, 'Sig.Unsubscribe marks inactive through listener registry');
    Check(Sig.Count = 0, 'Sig.Unsubscribe removes listener');
    Sig.Emit(1);
    Check(Hits = 0, 'Sig.Unsubscribe listener not called');
    Sig.Unsubscribe(Sub);   // already removed; no-op
    Sub.Unsubscribe;        // already removed; no-op
  finally
    Sig.Free;
  end;
end;

procedure TestUnsubscribeRequiresMatchingSignal;
var
  SigA, SigB: TGpSignal<Integer>;
  HitsA, HitsB: Integer;
  SubA, SubB: TGpSubscription;
begin
  HitsA := 0;
  HitsB := 0;
  SigA := TGpSignal<Integer>.Create;
  SigB := TGpSignal<Integer>.Create;
  try
    SigA.Subscribe(procedure(const V: Integer) begin Inc(HitsA); end, SubA);
    SigB.Subscribe(procedure(const V: Integer) begin Inc(HitsB); end, SubB);
    Check(SubA.Id = SubB.Id, 'ids are per-signal');
    SigA.Unsubscribe(SubB);   // SubB belongs to SigB; must not remove SubA
    Check(SigA.Count = 1, 'wrong-signal unsubscribe leaves target intact');
    Check(SigB.Count = 1, 'wrong-signal unsubscribe leaves source intact');
    Check(SubA.IsActive, 'wrong-signal unsubscribe leaves SubA active');
    Check(SubB.IsActive, 'wrong-signal unsubscribe leaves SubB active');
    SigA.Emit(1);
    SigB.Emit(1);
    Check((HitsA = 1) and (HitsB = 1), 'wrong-signal unsubscribe emits both');
  finally
    SubA.Unsubscribe;
    SubB.Unsubscribe;
    SigA.Free;
    SigB.Free;
  end;
end;

procedure TestCopiedSubscriptionActivity;
var
  Sig: TGpSignal<Integer>;
  Sub, Copy: TGpSubscription;
begin
  Sig := TGpSignal<Integer>.Create;
  try
    Sig.Subscribe(procedure(const V: Integer) begin end, Sub);
    Copy := Sub;
    Check(Sub.IsActive and Copy.IsActive, 'copied subscription active');
    Sub.Unsubscribe;
    Check(not Sub.IsActive, 'original inactive after unsubscribe');
    Check(not Copy.IsActive, 'copy inactive after original unsubscribe');
    Check(Sig.Count = 0, 'copy unsubscribe removes one listener');
    Copy.Unsubscribe;   // no-op
  finally
    Sig.Free;
  end;
end;

procedure TestUnsubscribeDuringEmit;
var
  Sig: TGpSignal<Integer>;
  Hits, OtherHits: Integer;
  Sub, Sub2: TGpSubscription;
begin
  Hits := 0;
  OtherHits := 0;
  Sig := TGpSignal<Integer>.Create;
  try
    Sig.Subscribe(procedure(const V: Integer) begin Inc(Hits); Sub.Unsubscribe; end, Sub);
    Sig.Subscribe(procedure(const V: Integer) begin Inc(OtherHits); end, Sub2);
    Check(Sig.Count = 2, 'two before emit');
    Sig.Emit(1);   // snapshot; unsubscribing inside is safe
    Check(Hits = 1, 'self-unsubscribing called once');
    Check(OtherHits = 1, 'other still called this emit');
    Check(Sig.Count = 1, 'first removed, second remains');
    Sig.Emit(1);
    Check(Hits = 1, 'self-unsub removed');
    Check(OtherHits = 2, 'second called again');
    Sub2.Unsubscribe;
    Sub.Unsubscribe;   // already removed inside listener; no-op
  finally
    Sig.Free;
  end;
end;

procedure TestCycleBrokenBySubscription;
var
  Sig: TGpSignal<Integer>;
  Hits: Integer;
begin
  Hits := 0;
  Sig := TGpSignal<Integer>.Create;
  begin
    var Sub: TGpSubscription;
    // listener captures Sig strongly -> cycle; subscription breaks it
    Sig.Subscribe(
      procedure(const V: Integer)
      begin
        Inc(Hits);
        if Sig <> nil then
          Sig.Count;   // read Sig inside listener
      end, Sub);
    Sig.Emit(1);
    Check(Hits = 1, 'cycle listener called');
    Check(Sig.Count = 1, 'cycle subscribed');
  end;   // Sub scope end -> unsubscribe -> breaks Sig->listener->Sig cycle
  Check(Sig.Count = 0, 'cycle broken by auto-unsubscribe');
  Sig.Free;   // leak check verifies nothing leaked
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestEmitOrderAndValue;
  TestUnsubscribe;
  TestUnsubscribeViaSignal;
  TestUnsubscribeRequiresMatchingSignal;
  TestCopiedSubscriptionActivity;
  TestAutoUnsubscribeOnScopeExit;
  TestUnsubscribeDuringEmit;
  TestCycleBrokenBySubscription;
  Writeln('PASS');
end.
