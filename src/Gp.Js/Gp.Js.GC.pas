{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.GC;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections,
  System.SyncObjs,
  Gp.Js.Value;

const
  GpJsGCUnitVersion = 1;

type
  IGpJsGCObject = interface;

  // Tracer handed to TraceGC implementations during marking. Visit
  // calls only record reachability; implementations must not mutate
  // the object graph beyond that.
  IGpJsGCTracer = interface
    ['{C44C0001-0001-4001-9001-000000000001}']
    procedure VisitValue(const AValue: TGpJsValue);
    procedure VisitObject(const AObj: IGpJsGCObject);
  end;

  // A GC-managed object. The heap pool holds one interface reference
  // per registered object; ClearGCEdges is called by the sweep on
  // unreachable objects and must release every outgoing GC reference
  // (property values, raw prototype/scope edges) without running JS.
  IGpJsGCObject = interface
    ['{C44C0002-0001-4001-9001-000000000001}']
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
  end;

  // 44.c.1: one heap per realm (ADR-0008). Records carry Generation
  // and PoolId from the start; generational collection (remembered
  // set, promotion, triggers) is 44.c.2 — CollectAll here is a plain
  // stop-the-world mark-sweep over every registered record.
  TGpJsGCHeap = class
  private
    type
      TGpJsGCRecord = record
        Obj: IGpJsGCObject;
        SelfPtr: TObject;
        Generation: Integer; // 0 young, 1 old (reserved; 44.c.2)
        PoolId: Integer;     // reserved for per-job pools (44.c.4)
      end;
  private
    FRecords: TList<TGpJsGCRecord>;
    FIndex: TDictionary<TObject, Integer>;
    FRoots: TList<IGpJsGCObject>;
    FRootSet: TDictionary<TObject, Boolean>;
    FLock: TCriticalSection;
    procedure RebuildIndex;
  public
    constructor Create;
    destructor Destroy; override;
    // Idempotent; returns False when already registered.
    function Register(const AObj: IGpJsGCObject): Boolean;
    function IsRegistered(const AObj: TObject): Boolean;
    procedure AddRoot(const AObj: IGpJsGCObject);
    procedure RemoveRoot(const AObj: IGpJsGCObject);
    // Marks from roots, sweeps unreachable records (detach, then
    // ClearGCEdges, then release pool references). Returns the
    // number of reclaimed records. Must be called between JS
    // executions, never re-entrantly from JS.
    function CollectAll: Integer;
    function GetRegisteredCount: Integer;
    property RegisteredCount: Integer read GetRegisteredCount;
  end;

  // The heap constructors register into (threadvar, set by evaluator
  // entry points and generator threads; nil = legacy refcount-only).
  function GpJsCurrentGCHeap: TGpJsGCHeap;
  function GpJsPushGCHeap(const AHeap: TGpJsGCHeap): TGpJsGCHeap;
  procedure GpJsPopGCHeap(const APrev: TGpJsGCHeap);
  function GpJsTryRegisterCurrent(const AObj: IGpJsGCObject): Boolean;

implementation

uses
  System.SysUtils;

threadvar
  GCurrentGCHeap: TGpJsGCHeap;

type
  TGpJsGCMarker = class(TInterfacedObject, IGpJsGCTracer)
  private
    FSeen: TDictionary<TObject, Boolean>;
    FStack: TList<IGpJsGCObject>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure VisitValue(const AValue: TGpJsValue);
    procedure VisitObject(const AObj: IGpJsGCObject);
    procedure Drain;
    function IsSeen(const AObj: TObject): Boolean;
  end;

{ TGpJsGCHeap }

constructor TGpJsGCHeap.Create;
begin
  inherited Create;
  FRecords := TList<TGpJsGCRecord>.Create;
  FIndex := TDictionary<TObject, Integer>.Create;
  FRoots := TList<IGpJsGCObject>.Create;
  FRootSet := TDictionary<TObject, Boolean>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpJsGCHeap.Destroy;
begin
  FLock.Free;
  FRecords.Free;
  FIndex.Free;
  FRoots.Free;
  FRootSet.Free;
  inherited Destroy;
end;

procedure TGpJsGCHeap.RebuildIndex;
var
  I: Integer;
begin
  FIndex.Clear;
  for I := 0 to FRecords.Count - 1 do
    FIndex.Add(FRecords[I].SelfPtr, I);
end;

function TGpJsGCHeap.Register(const AObj: IGpJsGCObject): Boolean;
var
  Rec: TGpJsGCRecord;
begin
  Result := False;
  if AObj = nil then
    Exit;
  FLock.Enter;
  try
    if FIndex.ContainsKey(AObj.GCSelf) then
      Exit;
    Rec.Obj := AObj;
    Rec.SelfPtr := AObj.GCSelf;
    Rec.Generation := 0;
    Rec.PoolId := 0;
    FIndex.Add(Rec.SelfPtr, FRecords.Count);
    FRecords.Add(Rec);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function TGpJsGCHeap.IsRegistered(const AObj: TObject): Boolean;
begin
  Result := (AObj <> nil) and FIndex.ContainsKey(AObj);
end;

procedure TGpJsGCHeap.AddRoot(const AObj: IGpJsGCObject);
begin
  if AObj = nil then
    Exit;
  FLock.Enter;
  try
    if FRootSet.ContainsKey(AObj.GCSelf) then
      Exit;
    FRootSet.Add(AObj.GCSelf, True);
    FRoots.Add(AObj);
  finally
    FLock.Leave;
  end;
end;

procedure TGpJsGCHeap.RemoveRoot(const AObj: IGpJsGCObject);
var
  I: Integer;
  Key: TObject;
begin
  if AObj = nil then
    Exit;
  Key := AObj.GCSelf;
  FLock.Enter;
  try
    if not FRootSet.ContainsKey(Key) then
      Exit;
    FRootSet.Remove(Key);
    for I := 0 to FRoots.Count - 1 do
      if FRoots[I].GCSelf = Key then
      begin
        FRoots.Delete(I);
        Break;
      end;
  finally
    FLock.Leave;
  end;
end;

function TGpJsGCHeap.GetRegisteredCount: Integer;
begin
  Result := FRecords.Count;
end;

function TGpJsGCHeap.CollectAll: Integer;
var
  Marker: TGpJsGCMarker;
  Kept, Doomed: TList<TGpJsGCRecord>;
  I: Integer;
  Rec: TGpJsGCRecord;
begin
  Marker := TGpJsGCMarker.Create;
  try
    for I := 0 to FRoots.Count - 1 do
      Marker.VisitObject(FRoots[I]);
    Marker.Drain;
    Kept := TList<TGpJsGCRecord>.Create;
    Doomed := TList<TGpJsGCRecord>.Create;
    try
      for Rec in FRecords do
        if Marker.IsSeen(Rec.SelfPtr) then
          Kept.Add(Rec)
        else
          Doomed.Add(Rec);
      FLock.Enter;
      try
        FRecords.Free;
        FRecords := Kept;
        RebuildIndex;
      finally
        FLock.Leave;
      end;
      Kept := nil; // ownership transferred to FRecords
      Result := Doomed.Count;
      // Detached first, then clear edges (cycles collapse as their
      // internal references drop), then release pool references by
      // freeing the doomed list at scope exit.
      for Rec in Doomed do
        Rec.Obj.ClearGCEdges;
    finally
      Kept.Free;
      Doomed.Free;
    end;
  finally
    Marker.Free;
  end;
end;

{ TGpJsGCMarker }

constructor TGpJsGCMarker.Create;
begin
  inherited Create;
  FSeen := TDictionary<TObject, Boolean>.Create;
  FStack := TList<IGpJsGCObject>.Create;
end;

destructor TGpJsGCMarker.Destroy;
begin
  FStack.Free;
  FSeen.Free;
  inherited Destroy;
end;

procedure TGpJsGCMarker.VisitValue(const AValue: TGpJsValue);
var
  GCObj: IGpJsGCObject;
begin
  if AValue.IsObject and Supports(AValue.ObjectValue, IGpJsGCObject, GCObj) then
    VisitObject(GCObj);
end;

procedure TGpJsGCMarker.VisitObject(const AObj: IGpJsGCObject);
var
  Key: TObject;
begin
  if AObj = nil then
    Exit;
  Key := AObj.GCSelf;
  if FSeen.ContainsKey(Key) then
    Exit;
  FSeen.Add(Key, True);
  FStack.Add(AObj);
end;

procedure TGpJsGCMarker.Drain;
var
  Obj: IGpJsGCObject;
  Top: Integer;
begin
  while FStack.Count > 0 do
  begin
    Top := FStack.Count - 1;
    Obj := FStack[Top];
    FStack.Delete(Top);
    Obj.TraceGC(Self);
  end;
end;

function TGpJsGCMarker.IsSeen(const AObj: TObject): Boolean;
begin
  Result := (AObj <> nil) and FSeen.ContainsKey(AObj);
end;

{ Current-heap threadvar }

function GpJsCurrentGCHeap: TGpJsGCHeap;
begin
  Result := GCurrentGCHeap;
end;

function GpJsPushGCHeap(const AHeap: TGpJsGCHeap): TGpJsGCHeap;
begin
  Result := GCurrentGCHeap;
  GCurrentGCHeap := AHeap;
end;

procedure GpJsPopGCHeap(const APrev: TGpJsGCHeap);
begin
  GCurrentGCHeap := APrev;
end;

function GpJsTryRegisterCurrent(const AObj: IGpJsGCObject): Boolean;
begin
  if GCurrentGCHeap <> nil then
    Result := GCurrentGCHeap.Register(AObj)
  else
    Result := False;
end;

end.
