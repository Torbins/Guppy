{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpWeakTests;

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
  IThing = interface
    ['{33333333-3333-3333-3333-333333333333}']
    function Tag: Integer;
  end;

  TThing = class(TInterfacedObject, IThing)
  strict private
    FTag: Integer;
  public
    constructor Create(const ATag: Integer);
    function Tag: Integer;
  end;

constructor TThing.Create(const ATag: Integer);
begin
  inherited Create;
  FTag := ATag;
end;

function TThing.Tag: Integer;
begin
  Result := FTag;
end;

procedure TestWeakDoesNotKeepAlive;
var
  W: TGpWeak<IThing>;
  T, Got: IThing;
begin
  W.Reset;   // empty
  Check(W.IsEmpty and (not W.TryGet(Got)) and (W.Get = nil), 'weak empty');

  T := TThing.Create(42);
  W.Reset(T);
  Check(not W.IsEmpty, 'weak set');
  Check(W.TryGet(Got) and (Got.Tag = 42), 'weak tryget alive');
  Got := nil;   // release our own strong ref before dropping T

  T := nil;   // last strong ref gone; weak must not keep it alive
  Check(W.IsEmpty, 'weak auto-clears isEmpty');
  Check(not W.TryGet(Got), 'weak auto-clears tryget');
  Check(Got = nil, 'weak auto-clears out nil');
  Check(W.Get = nil, 'weak get dead nil');
end;

procedure TestWeakDoesNotAffectRefCount;
var
  W: TGpWeak<IThing>;
  T, Strong: IThing;
  Got: IThing;
begin
  T := TThing.Create(7);
  W.Reset(T);
  Strong := T;      // second strong ref
  T := nil;         // still one strong left
  Check(W.TryGet(Got) and (Got.Tag = 7), 'weak alive with strong elsewhere');
  Strong := nil;    // no strong left
  Check(not W.TryGet(Got), 'weak dead when last strong released');
end;

procedure TestWeakReset;
var
  W: TGpWeak<IThing>;
  T, Got: IThing;
begin
  T := TThing.Create(1);
  W.Reset(T);
  Check(W.TryGet(Got), 'set');
  W.Reset;   // clear explicitly
  Check(W.IsEmpty and (not W.TryGet(Got)), 'explicit reset clears');
  Check(W.TryGet(Got) = False, 'tryget false after reset');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestWeakDoesNotKeepAlive;
  TestWeakDoesNotAffectRefCount;
  TestWeakReset;
  Writeln('PASS');
end.
