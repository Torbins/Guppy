{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Base;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections;

const
  GpBaseUnitVersion = 1;

type
  TGpStatus = type Integer;

const
  GpStatusOk = TGpStatus(0);
  GpStatusError = TGpStatus(1);
  GpStatusNotImplemented = TGpStatus(2);
  GpStatusInvalidArgument = TGpStatus(3);

type
  TGpResultKind = (gpResultOk, gpResultError);

  TGpError = record
    Code: TGpStatus;
    Message: string;
    class function Create(const ACode: TGpStatus; const AMessage: string): TGpError; static; inline;
  end;

  TGpResult<T, E> = record
  private
    FKind: TGpResultKind;
    FValue: T;
    FError: E;
  public
    class function Ok(const AValue: T): TGpResult<T, E>; static; inline;
    class function Err(const AError: E): TGpResult<T, E>; static; inline;
    function IsOk: Boolean; inline;
    function IsError: Boolean; inline;
    function Value: T; inline;
    function Error: E; inline;
    function ValueOr(const ADefault: T): T; inline;
  end;

  TGpOptionKind = (gpNone, gpSome);

  TGpOption<T> = record
  private
    FKind: TGpOptionKind;
    FValue: T;
  public
    class function Some(const AValue: T): TGpOption<T>; static; inline;
    class function None: TGpOption<T>; static; inline;
    function IsSome: Boolean; inline;
    function IsNone: Boolean; inline;
    function Value: T; inline;
    function ValueOr(const ADefault: T): T; inline;
  end;

function GpOk: TGpStatus; inline;

function GpFailed(const AStatus: TGpStatus): Boolean; inline;

type
  TGpTryFunc<T> = reference to function: T;

  { Boundary helper: runs AFunc, captures any exception as TGpError. }
  TGpTry = record
  public
    class function Capture<T>(AFunc: TGpTryFunc<T>): TGpResult<T, TGpError>; static;
  end;

  { Managed record owning a single T instance; assignment (A := B) moves ownership.
    dcc64 does not call class operator Assign for a record-valued function result,
    so owned construction is exposed as a procedure (Take/Reset), not a function. }
  TGpOwned<T: class> = record
  strict private
    FInstance: T;
  public
    class operator Initialize(out Dest: TGpOwned<T>);
    class operator Finalize(var Dest: TGpOwned<T>);
    class operator Assign(var Dest: TGpOwned<T>; [ref] Src: TGpOwned<T>);
    { Frees any current instance, then takes ownership of AInstance (not copied). }
    procedure Take(const AInstance: T);
    function Get: T;
    { Detaches the instance without freeing it; record is empty afterwards. }
    function Release: T;
    { Frees any current instance, then takes ownership of AInstance. }
    procedure Reset(const AInstance: T); overload;
    { Frees any current instance; record is empty afterwards. }
    procedure Reset; overload;
    function IsEmpty: Boolean;
  end;

  { Weak reference: does not keep the target alive; auto-clears when it dies.
    Target type must be an interface (Delphi [weak] is interface/class weak). }
  TGpWeak<T: IInterface> = record
  strict private
    [weak] FTarget: T;
  public
    class operator Initialize(out Dest: TGpWeak<T>);
    class operator Finalize(var Dest: TGpWeak<T>);
    { Weakly references ATarget; does not affect its reference count. }
    procedure Reset(const ATarget: T); overload;
    procedure Reset; overload;
    { Returns the target if still alive, otherwise nil. }
    function TryGet(out ATarget: T): Boolean;
    function Get: T;
    function IsEmpty: Boolean;
  end;

  { Cancellation token + source combined: Cancel (source) / IsCancelled (token).
    Shared; cancellation is one-way (no reset). }
  TGpCancellation = class
  strict private
    FCancelled: Integer;
  public
    constructor Create;
    procedure Cancel;
    function IsCancelled: Boolean;
  end;

  TGpSignalBase = class
  public
    procedure UnsubscribeById(const AId: Integer); virtual; abstract;
    function IsSubscribedById(const AId: Integer): Boolean; virtual; abstract;
  end;

  { Managed record; unsubscribes automatically when it leaves scope. }
  TGpSubscription = record
  private
    [weak] FSignal: TGpSignalBase;
    FId: Integer;
  public
    class operator Initialize(out Dest: TGpSubscription);
    class operator Finalize(var Dest: TGpSubscription);
    { Removes the subscription now; safe to call more than once. }
    procedure Unsubscribe;
    function IsActive: Boolean;
    function Id: Integer;
  end;

  { Multicast signal; listeners are non-owning, called synchronously in Emit. }
  TGpSignal<T> = class(TGpSignalBase)
  strict private type
    TListener = reference to procedure(const AValue: T);
  strict private
    FListeners: TList<TListener>;   // parallel ids in FIds
    FIds: TList<Integer>;
    FNextId: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    { Adds a non-owning listener; outs a subscription (auto-unsubscribe).
      out-param (not a returned managed record) so no temporary is finalized. }
    procedure Subscribe(const AListener: TListener; out ASubscription: TGpSubscription);
    procedure UnsubscribeById(const AId: Integer); override;
    function IsSubscribedById(const AId: Integer): Boolean; override;
    procedure Unsubscribe(const ASubscription: TGpSubscription);
    { Calls all current listeners (snapshot); safe to unsubscribe during Emit. }
    procedure Emit(const AValue: T);
    function Count: Integer;
  end;

  { Managed record sharing one T instance; last release frees it. }
  TGpShared<T: class> = record
  strict private type
    TSharedCell = class
    public
      Instance: T;
      RefCount: Integer;
      constructor Create(const AInstance: T);
    end;
  strict private
    FCell: TSharedCell;
    procedure ReleaseCell;
  public
    class operator Initialize(out Dest: TGpShared<T>);
    class operator Finalize(var Dest: TGpShared<T>);
    class operator Assign(var Dest: TGpShared<T>; const [ref] Src: TGpShared<T>);
    { Takes ownership of AInstance (not copied) with a shared reference count. }
    class function Create(const AInstance: T): TGpShared<T>; static;
    function Get: T;
    function IsEmpty: Boolean;
    { Number of TGpShared records currently sharing this instance. }
    function SharedCount: Integer;
    { Drops this reference; frees the instance when the last reference goes. }
    procedure Reset;
  end;

implementation

uses
  System.SysUtils, System.SyncObjs;

class function TGpError.Create(const ACode: TGpStatus; const AMessage: string): TGpError;
begin
  Result := Default(TGpError);
  Result.Code := ACode;
  Result.Message := AMessage;
end;

class function TGpResult<T, E>.Ok(const AValue: T): TGpResult<T, E>;
begin
  Result := Default(TGpResult<T, E>);
  Result.FKind := gpResultOk;
  Result.FValue := AValue;
end;

class function TGpResult<T, E>.Err(const AError: E): TGpResult<T, E>;
begin
  Result := Default(TGpResult<T, E>);
  Result.FKind := gpResultError;
  Result.FError := AError;
end;

function TGpResult<T, E>.IsOk: Boolean;
begin
  Result := FKind = gpResultOk;
end;

function TGpResult<T, E>.IsError: Boolean;
begin
  Result := FKind = gpResultError;
end;

function TGpResult<T, E>.Value: T;
begin
  Result := FValue;
end;

function TGpResult<T, E>.Error: E;
begin
  Result := FError;
end;

function TGpResult<T, E>.ValueOr(const ADefault: T): T;
begin
  if IsOk then
    Result := FValue
  else
    Result := ADefault;
end;

class function TGpOption<T>.Some(const AValue: T): TGpOption<T>;
begin
  Result := Default(TGpOption<T>);
  Result.FKind := gpSome;
  Result.FValue := AValue;
end;

class function TGpOption<T>.None: TGpOption<T>;
begin
  Result := Default(TGpOption<T>);
  Result.FKind := gpNone;
end;

function TGpOption<T>.IsSome: Boolean;
begin
  Result := FKind = gpSome;
end;

function TGpOption<T>.IsNone: Boolean;
begin
  Result := FKind = gpNone;
end;

function TGpOption<T>.Value: T;
begin
  Result := FValue;
end;

function TGpOption<T>.ValueOr(const ADefault: T): T;
begin
  if IsSome then
    Result := FValue
  else
    Result := ADefault;
end;

function GpOk: TGpStatus;
begin
  Result := GpStatusOk;
end;

function GpFailed(const AStatus: TGpStatus): Boolean;
begin
  Result := AStatus <> GpStatusOk;
end;

class function TGpTry.Capture<T>(AFunc: TGpTryFunc<T>): TGpResult<T, TGpError>;
begin
  try
    Result := TGpResult<T, TGpError>.Ok(AFunc());
  except
    on E: Exception do
      Result := TGpResult<T, TGpError>.Err(
        TGpError.Create(GpStatusError, E.ClassName + ': ' + E.Message));
  end;
end;

class operator TGpOwned<T>.Initialize(out Dest: TGpOwned<T>);
begin
  Dest.FInstance := nil;
end;

class operator TGpOwned<T>.Finalize(var Dest: TGpOwned<T>);
begin
  Dest.FInstance.Free;
  Dest.FInstance := nil;
end;

class operator TGpOwned<T>.Assign(var Dest: TGpOwned<T>; [ref] Src: TGpOwned<T>);
begin
  if @Dest = @Src then
    Exit;
  Dest.FInstance.Free;
  Dest.FInstance := Src.FInstance;
  Src.FInstance := nil;   // move: source no longer owns it
end;

procedure TGpOwned<T>.Take(const AInstance: T);
begin
  if FInstance <> AInstance then
  begin
    FInstance.Free;
    FInstance := AInstance;
  end;
end;

function TGpOwned<T>.Get: T;
begin
  Result := FInstance;
end;

function TGpOwned<T>.Release: T;
begin
  Result := FInstance;
  FInstance := nil;
end;

procedure TGpOwned<T>.Reset(const AInstance: T);
begin
  if FInstance <> AInstance then
  begin
    FInstance.Free;
    FInstance := AInstance;
  end;
end;

procedure TGpOwned<T>.Reset;
begin
  FInstance.Free;
  FInstance := nil;
end;

function TGpOwned<T>.IsEmpty: Boolean;
begin
  Result := FInstance = nil;
end;

class operator TGpWeak<T>.Initialize(out Dest: TGpWeak<T>);
begin
  Dest.FTarget := nil;
end;

class operator TGpWeak<T>.Finalize(var Dest: TGpWeak<T>);
begin
  Dest.FTarget := nil;
end;

procedure TGpWeak<T>.Reset(const ATarget: T);
begin
  FTarget := ATarget;
end;

procedure TGpWeak<T>.Reset;
begin
  FTarget := nil;
end;

function TGpWeak<T>.TryGet(out ATarget: T): Boolean;
begin
  ATarget := FTarget;
  Result := ATarget <> nil;
end;

function TGpWeak<T>.Get: T;
begin
  Result := FTarget;
end;

function TGpWeak<T>.IsEmpty: Boolean;
begin
  Result := FTarget = nil;
end;

constructor TGpCancellation.Create;
begin
  inherited Create;
  FCancelled := 0;
end;

procedure TGpCancellation.Cancel;
begin
  TInterlocked.Exchange(FCancelled, 1);
end;

function TGpCancellation.IsCancelled: Boolean;
begin
  Result := TInterlocked.CompareExchange(FCancelled, 0, 0) <> 0;
end;

class operator TGpSubscription.Initialize(out Dest: TGpSubscription);
begin
  Dest.FSignal := nil;
  Dest.FId := -1;
end;

class operator TGpSubscription.Finalize(var Dest: TGpSubscription);
begin
  Dest.Unsubscribe;
end;

procedure TGpSubscription.Unsubscribe;
begin
  if FSignal <> nil then
  begin
    FSignal.UnsubscribeById(FId);
    FSignal := nil;
  end;
  FId := -1;
end;

function TGpSubscription.IsActive: Boolean;
begin
  if FSignal = nil then
    Result := False
  else
    Result := FSignal.IsSubscribedById(FId);
end;

function TGpSubscription.Id: Integer;
begin
  Result := FId;
end;

constructor TGpSignal<T>.Create;
begin
  inherited Create;
  FListeners := TList<TListener>.Create;
  FIds := TList<Integer>.Create;
  FNextId := 0;
end;

destructor TGpSignal<T>.Destroy;
begin
  FListeners.Free;
  FIds.Free;
  inherited Destroy;
end;

procedure TGpSignal<T>.Subscribe(const AListener: TListener; out ASubscription: TGpSubscription);
var
  Id: Integer;
begin
  Id := FNextId;
  Inc(FNextId);
  FIds.Add(Id);
  FListeners.Add(AListener);
  ASubscription.FSignal := Self;   // [weak]: does not keep the signal alive
  ASubscription.FId := Id;
end;

procedure TGpSignal<T>.UnsubscribeById(const AId: Integer);
var
  Idx: Integer;
begin
  Idx := FIds.IndexOf(AId);
  if Idx >= 0 then
  begin
    FIds.Delete(Idx);
    FListeners.Delete(Idx);
  end;
end;

function TGpSignal<T>.IsSubscribedById(const AId: Integer): Boolean;
begin
  Result := FIds.IndexOf(AId) >= 0;
end;

procedure TGpSignal<T>.Unsubscribe(const ASubscription: TGpSubscription);
begin
  if ASubscription.FSignal = Self then
    UnsubscribeById(ASubscription.FId);
end;

procedure TGpSignal<T>.Emit(const AValue: T);
var
  Snapshot: TArray<TListener>;
  I, N: Integer;
begin
  N := FListeners.Count;
  SetLength(Snapshot, N);
  for I := 0 to N - 1 do
    Snapshot[I] := FListeners[I];
  for I := 0 to N - 1 do
    Snapshot[I](AValue);
end;

function TGpSignal<T>.Count: Integer;
begin
  Result := FListeners.Count;
end;

constructor TGpShared<T>.TSharedCell.Create(const AInstance: T);
begin
  inherited Create;
  Instance := AInstance;
  RefCount := 1;
end;

class operator TGpShared<T>.Initialize(out Dest: TGpShared<T>);
begin
  Dest.FCell := nil;
end;

class operator TGpShared<T>.Finalize(var Dest: TGpShared<T>);
begin
  Dest.ReleaseCell;
end;

class operator TGpShared<T>.Assign(var Dest: TGpShared<T>; const [ref] Src: TGpShared<T>);
begin
  if @Dest = @Src then
    Exit;
  if Src.FCell <> nil then
    Inc(Src.FCell.RefCount);   // inc source before releasing dest (self-share safe)
  Dest.ReleaseCell;
  Dest.FCell := Src.FCell;
end;

class function TGpShared<T>.Create(const AInstance: T): TGpShared<T>;
begin
  Result.FCell := TSharedCell.Create(AInstance);
end;

function TGpShared<T>.Get: T;
begin
  if FCell = nil then
    Result := nil
  else
    Result := FCell.Instance;
end;

function TGpShared<T>.IsEmpty: Boolean;
begin
  Result := FCell = nil;
end;

function TGpShared<T>.SharedCount: Integer;
begin
  if FCell = nil then
    Result := 0
  else
    Result := FCell.RefCount;
end;

procedure TGpShared<T>.Reset;
begin
  ReleaseCell;
end;

procedure TGpShared<T>.ReleaseCell;
begin
  if FCell <> nil then
  begin
    Dec(FCell.RefCount);
    if FCell.RefCount <= 0 then
    begin
      FCell.Instance.Free;
      FCell.Free;
    end;
    FCell := nil;
  end;
end;

end.

