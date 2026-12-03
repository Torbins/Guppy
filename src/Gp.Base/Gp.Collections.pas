{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Collections;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections, System.Generics.Defaults;

type
  TGpEnumerator<T> = class abstract(TEnumerator<T>)
  end;

  TGpComparer<T> = class
  public
    class function Default: IComparer<T>; static; inline;
    class function DefaultEquality: IEqualityComparer<T>; static; inline;
  end;

  TGpListEnumerator<T> = class(TEnumerator<T>)
  private
    FList: TList<T>;
    FIndex: Integer;
  public
    constructor Create(AList: TList<T>);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: T; override;
  end;

  TGpList<T> = class
  private
    FList: TList<T>;
    function GetItem(Index: Integer): T;
    procedure SetItem(Index: Integer; const Value: T);
    function GetCount: Integer; inline;
    function GetCapacity: Integer; inline;
    procedure SetCapacity(const Value: Integer); inline;
  public
    constructor Create;
    constructor CreateCapacity(const ACapacity: Integer);
    destructor Destroy; override;
    procedure Add(const Value: T); inline;
    procedure AddRange(const Values: TArray<T>); inline;
    procedure Insert(const Index: Integer; const Value: T); inline;
    function Remove(const Value: T): Boolean; inline;
    procedure Delete(const Index: Integer); inline;
    procedure Clear; inline;
    function Contains(const Value: T): Boolean; inline;
    function IndexOf(const Value: T): Integer; inline;
    function TryFirst(out Value: T): Boolean; inline;
    function TryLast(out Value: T): Boolean; inline;
    function First: T; inline;
    function Last: T; inline;
    procedure Sort; overload; inline;
    procedure Sort(const Comparer: IComparer<T>); overload; inline;
    function ToArray: TArray<T>; inline;
    function GetEnumerator: TEnumerator<T>; inline;
    property Count: Integer read GetCount;
    property Capacity: Integer read GetCapacity write SetCapacity;
    property Items[Index: Integer]: T read GetItem write SetItem;
  end;

  TGpHashMap<K, V> = class
  private
    FDictionary: TDictionary<K, V>;
    function GetCount: Integer; inline;
  public
    constructor Create;
    constructor CreateCapacity(const ACapacity: Integer);
    destructor Destroy; override;
    procedure Add(const Key: K; const Value: V); inline;
    procedure AddOrSetValue(const Key: K; const Value: V); inline;
    function Remove(const Key: K): Boolean; inline;
    procedure Clear; inline;
    function ContainsKey(const Key: K): Boolean; inline;
    function ContainsValue(const Value: V): Boolean; inline;
    function TryGetValue(const Key: K; out Value: V): Boolean; inline;
    function GetValueOrDefault(const Key: K; const ADefault: V): V; inline;
    function Keys: TArray<K>; inline;
    function Values: TArray<V>; inline;
    property Count: Integer read GetCount;
  end;

  { Insertion-ordered map: iteration order = first-insertion order of keys.
    Setting an existing key updates its value without changing order;
    removing a key drops it; re-adding appends at the end. }
  TGpOrderedMap<K, V> = class
  private
    FKeys: TList<K>;
    FValues: TList<V>;
    FIndex: TDictionary<K, Integer>;
    function GetCount: Integer; inline;
    function GetKey(Index: Integer): K;
    function GetValueByIndex(Index: Integer): V;
    function GetItem(Key: K): V;
    procedure SetItem(Key: K; Value: V);
    procedure RebuildIndex;
  public
    constructor Create;
    constructor CreateCapacity(const ACapacity: Integer);
    destructor Destroy; override;
    procedure Add(const Key: K; const Value: V);
    procedure AddOrSetValue(const Key: K; const Value: V);
    function Remove(const Key: K): Boolean;
    procedure Clear;
    function ContainsKey(const Key: K): Boolean; inline;
    function TryGetValue(const Key: K; out Value: V): Boolean;
    function GetValueOrDefault(const Key: K; const ADefault: V): V;
    function Keys: TArray<K>;
    function Values: TArray<V>;
    property Count: Integer read GetCount;
    { Insertion order, 0-based. }
    property KeyOrder[Index: Integer]: K read GetKey;
    property ValueOrder[Index: Integer]: V read GetValueByIndex;
    property Items[Key: K]: V read GetItem write SetItem; default;
  end;

  TGpSet<T> = class
  private
    FDictionary: TDictionary<T, Byte>;
    function GetCount: Integer; inline;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const Value: T); inline;
    function Remove(const Value: T): Boolean; inline;
    procedure Clear; inline;
    function Contains(const Value: T): Boolean; inline;
    function ToArray: TArray<T>; inline;
    property Count: Integer read GetCount;
  end;

  TGpStack<T> = class
  private
    FStack: TStack<T>;
    function GetCount: Integer; inline;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Push(const Value: T); inline;
    function Pop: T; inline;
    function TryPop(out Value: T): Boolean; inline;
    function Peek: T; inline;
    procedure Clear; inline;
    property Count: Integer read GetCount;
  end;

  TGpQueue<T> = class
  private
    FQueue: TQueue<T>;
    function GetCount: Integer; inline;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Enqueue(const Value: T); inline;
    function Dequeue: T; inline;
    function TryDequeue(out Value: T): Boolean; inline;
    function Peek: T; inline;
    procedure Clear; inline;
    property Count: Integer read GetCount;
  end;

  TGpSpanEnumerator<T> = class(TEnumerator<T>)
  private
    FData: TArray<T>;
    FStart, FLength, FIndex: Integer;
  public
    constructor Create(const AData: TArray<T>; const AStart, ALength: Integer);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: T; override;
  end;

  TGpSpan<T> = record
  private
    FData: TArray<T>;
    FStart: Integer;
    FLength: Integer;
    function GetItem(Index: Integer): T;
    procedure SetItem(Index: Integer; const Value: T);
    function GetLength: Integer; inline;
  public
    class function Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpSpan<T>; overload; static; inline;
    class function Create(const AData: TArray<T>): TGpSpan<T>; overload; static; inline;
    function IsEmpty: Boolean; inline;
    function Slice(const AStart, ALength: Integer): TGpSpan<T>; inline;
    function ToArray: TArray<T>; inline;
    function GetEnumerator: TEnumerator<T>; inline;
    property Length: Integer read GetLength;
    property Item[Index: Integer]: T read GetItem write SetItem;
  end;

implementation

class function TGpComparer<T>.Default: IComparer<T>;
begin
  Result := System.Generics.Defaults.TComparer<T>.Default;
end;

class function TGpComparer<T>.DefaultEquality: IEqualityComparer<T>;
begin
  Result := System.Generics.Defaults.TEqualityComparer<T>.Default;
end;

constructor TGpListEnumerator<T>.Create(AList: TList<T>);
begin
  inherited Create;
  FList := AList;
  FIndex := -1;
end;

function TGpListEnumerator<T>.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FList.Count;
end;

function TGpListEnumerator<T>.DoGetCurrent: T;
begin
  Result := FList[FIndex];
end;

constructor TGpList<T>.Create;
begin
  inherited Create;
  FList := TList<T>.Create;
end;

constructor TGpList<T>.CreateCapacity(const ACapacity: Integer);
begin
  inherited Create;
  FList := TList<T>.Create;
  FList.Capacity := ACapacity;
end;

destructor TGpList<T>.Destroy;
begin
  FList.Free;
  inherited Destroy;
end;

procedure TGpList<T>.Add(const Value: T);
begin
  FList.Add(Value);
end;

procedure TGpList<T>.AddRange(const Values: TArray<T>);
begin
  FList.AddRange(Values);
end;

procedure TGpList<T>.Insert(const Index: Integer; const Value: T);
begin
  FList.Insert(Index, Value);
end;

function TGpList<T>.Remove(const Value: T): Boolean;
begin
  Result := FList.Remove(Value) >= 0;
end;

procedure TGpList<T>.Delete(const Index: Integer);
begin
  FList.Delete(Index);
end;

procedure TGpList<T>.Clear;
begin
  FList.Clear;
end;

function TGpList<T>.Contains(const Value: T): Boolean;
begin
  Result := FList.Contains(Value);
end;

function TGpList<T>.IndexOf(const Value: T): Integer;
begin
  Result := FList.IndexOf(Value);
end;

function TGpList<T>.TryFirst(out Value: T): Boolean;
begin
  Result := FList.Count > 0;
  if Result then
    Value := FList[0]
  else
    Value := Default(T);
end;

function TGpList<T>.TryLast(out Value: T): Boolean;
begin
  Result := FList.Count > 0;
  if Result then
    Value := FList[FList.Count - 1]
  else
    Value := Default(T);
end;

function TGpList<T>.First: T;
begin
  Result := FList.First;
end;

function TGpList<T>.Last: T;
begin
  Result := FList.Last;
end;

procedure TGpList<T>.Sort;
begin
  FList.Sort;
end;

procedure TGpList<T>.Sort(const Comparer: IComparer<T>);
begin
  FList.Sort(Comparer);
end;

function TGpList<T>.ToArray: TArray<T>;
begin
  Result := FList.ToArray;
end;

function TGpList<T>.GetEnumerator: TEnumerator<T>;
begin
  Result := TGpListEnumerator<T>.Create(FList);
end;

function TGpList<T>.GetItem(Index: Integer): T;
begin
  Result := FList[Index];
end;

procedure TGpList<T>.SetItem(Index: Integer; const Value: T);
begin
  FList[Index] := Value;
end;

function TGpList<T>.GetCount: Integer;
begin
  Result := FList.Count;
end;

function TGpList<T>.GetCapacity: Integer;
begin
  Result := FList.Capacity;
end;

procedure TGpList<T>.SetCapacity(const Value: Integer);
begin
  FList.Capacity := Value;
end;

constructor TGpHashMap<K, V>.Create;
begin
  inherited Create;
  FDictionary := TDictionary<K, V>.Create;
end;

constructor TGpHashMap<K, V>.CreateCapacity(const ACapacity: Integer);
begin
  inherited Create;
  FDictionary := TDictionary<K, V>.Create(ACapacity);
end;

destructor TGpHashMap<K, V>.Destroy;
begin
  FDictionary.Free;
  inherited Destroy;
end;

procedure TGpHashMap<K, V>.Add(const Key: K; const Value: V);
begin
  FDictionary.Add(Key, Value);
end;

procedure TGpHashMap<K, V>.AddOrSetValue(const Key: K; const Value: V);
begin
  FDictionary.AddOrSetValue(Key, Value);
end;

function TGpHashMap<K, V>.Remove(const Key: K): Boolean;
begin
  Result := FDictionary.ContainsKey(Key);
  if Result then
    FDictionary.Remove(Key);
end;

procedure TGpHashMap<K, V>.Clear;
begin
  FDictionary.Clear;
end;

function TGpHashMap<K, V>.ContainsKey(const Key: K): Boolean;
begin
  Result := FDictionary.ContainsKey(Key);
end;

function TGpHashMap<K, V>.ContainsValue(const Value: V): Boolean;
begin
  Result := FDictionary.ContainsValue(Value);
end;

function TGpHashMap<K, V>.TryGetValue(const Key: K; out Value: V): Boolean;
begin
  Result := FDictionary.TryGetValue(Key, Value);
end;

function TGpHashMap<K, V>.GetValueOrDefault(const Key: K; const ADefault: V): V;
begin
  if not FDictionary.TryGetValue(Key, Result) then
    Result := ADefault;
end;

function TGpHashMap<K, V>.Keys: TArray<K>;
var
  K1: K;
  I: Integer;
begin
  SetLength(Result, FDictionary.Count);
  I := 0;
  for K1 in FDictionary.Keys do
  begin
    Result[I] := K1;
    Inc(I);
  end;
end;

function TGpHashMap<K, V>.Values: TArray<V>;
var
  V1: V;
  I: Integer;
begin
  SetLength(Result, FDictionary.Count);
  I := 0;
  for V1 in FDictionary.Values do
  begin
    Result[I] := V1;
    Inc(I);
  end;
end;

function TGpHashMap<K, V>.GetCount: Integer;
begin
  Result := FDictionary.Count;
end;

constructor TGpOrderedMap<K, V>.Create;
begin
  inherited Create;
  FKeys := TList<K>.Create;
  FValues := TList<V>.Create;
  FIndex := TDictionary<K, Integer>.Create;
end;

constructor TGpOrderedMap<K, V>.CreateCapacity(const ACapacity: Integer);
begin
  inherited Create;
  FKeys := TList<K>.Create;
  FValues := TList<V>.Create;
  FIndex := TDictionary<K, Integer>.Create(ACapacity);
  FKeys.Capacity := ACapacity;
  FValues.Capacity := ACapacity;
end;

destructor TGpOrderedMap<K, V>.Destroy;
begin
  FKeys.Free;
  FValues.Free;
  FIndex.Free;
  inherited Destroy;
end;

procedure TGpOrderedMap<K, V>.RebuildIndex;
var
  I: Integer;
begin
  FIndex.Clear;
  for I := 0 to FKeys.Count - 1 do
    FIndex.Add(FKeys[I], I);
end;

procedure TGpOrderedMap<K, V>.Add(const Key: K; const Value: V);
var
  Idx: Integer;
begin
  if FIndex.TryGetValue(Key, Idx) then
    raise EListError.Create('Duplicate key');
  Idx := FKeys.Count;
  FKeys.Add(Key);
  FValues.Add(Value);
  FIndex.Add(Key, Idx);
end;

procedure TGpOrderedMap<K, V>.AddOrSetValue(const Key: K; const Value: V);
var
  Idx: Integer;
begin
  if FIndex.TryGetValue(Key, Idx) then
    FValues[Idx] := Value
  else
    Add(Key, Value);
end;

function TGpOrderedMap<K, V>.Remove(const Key: K): Boolean;
var
  Idx: Integer;
begin
  Result := FIndex.TryGetValue(Key, Idx);
  if not Result then
    Exit;
  FIndex.Remove(Key);
  FKeys.Delete(Idx);
  FValues.Delete(Idx);
  RebuildIndex;
end;

procedure TGpOrderedMap<K, V>.Clear;
begin
  FKeys.Clear;
  FValues.Clear;
  FIndex.Clear;
end;

function TGpOrderedMap<K, V>.ContainsKey(const Key: K): Boolean;
begin
  Result := FIndex.ContainsKey(Key);
end;

function TGpOrderedMap<K, V>.TryGetValue(const Key: K; out Value: V): Boolean;
var
  Idx: Integer;
begin
  Result := FIndex.TryGetValue(Key, Idx);
  if Result then
    Value := FValues[Idx]
  else
    Value := Default(V);
end;

function TGpOrderedMap<K, V>.GetValueOrDefault(const Key: K; const ADefault: V): V;
begin
  if not TryGetValue(Key, Result) then
    Result := ADefault;
end;

function TGpOrderedMap<K, V>.Keys: TArray<K>;
var
  I: Integer;
begin
  SetLength(Result, FKeys.Count);
  for I := 0 to FKeys.Count - 1 do
    Result[I] := FKeys[I];
end;

function TGpOrderedMap<K, V>.Values: TArray<V>;
var
  I: Integer;
begin
  SetLength(Result, FValues.Count);
  for I := 0 to FValues.Count - 1 do
    Result[I] := FValues[I];
end;

function TGpOrderedMap<K, V>.GetCount: Integer;
begin
  Result := FKeys.Count;
end;

function TGpOrderedMap<K, V>.GetKey(Index: Integer): K;
begin
  Result := FKeys[Index];
end;

function TGpOrderedMap<K, V>.GetValueByIndex(Index: Integer): V;
begin
  Result := FValues[Index];
end;

function TGpOrderedMap<K, V>.GetItem(Key: K): V;
begin
  Result := FValues[FIndex[Key]];
end;

procedure TGpOrderedMap<K, V>.SetItem(Key: K; Value: V);
begin
  AddOrSetValue(Key, Value);
end;

constructor TGpSet<T>.Create;
begin
  inherited Create;
  FDictionary := TDictionary<T, Byte>.Create;
end;

destructor TGpSet<T>.Destroy;
begin
  FDictionary.Free;
  inherited Destroy;
end;

procedure TGpSet<T>.Add(const Value: T);
begin
  FDictionary.AddOrSetValue(Value, 1);
end;

function TGpSet<T>.Remove(const Value: T): Boolean;
begin
  Result := FDictionary.ContainsKey(Value);
  if Result then
    FDictionary.Remove(Value);
end;

procedure TGpSet<T>.Clear;
begin
  FDictionary.Clear;
end;

function TGpSet<T>.Contains(const Value: T): Boolean;
begin
  Result := FDictionary.ContainsKey(Value);
end;

function TGpSet<T>.ToArray: TArray<T>;
var
  X: T;
  I: Integer;
begin
  SetLength(Result, FDictionary.Count);
  I := 0;
  for X in FDictionary.Keys do
  begin
    Result[I] := X;
    Inc(I);
  end;
end;

function TGpSet<T>.GetCount: Integer;
begin
  Result := FDictionary.Count;
end;

constructor TGpStack<T>.Create;
begin
  inherited Create;
  FStack := TStack<T>.Create;
end;

destructor TGpStack<T>.Destroy;
begin
  FStack.Free;
  inherited Destroy;
end;

procedure TGpStack<T>.Push(const Value: T);
begin
  FStack.Push(Value);
end;

function TGpStack<T>.Pop: T;
begin
  Result := FStack.Pop;
end;

function TGpStack<T>.TryPop(out Value: T): Boolean;
begin
  Result := FStack.Count > 0;
  if Result then
    Value := FStack.Pop
  else
    Value := Default(T);
end;

function TGpStack<T>.Peek: T;
begin
  Result := FStack.Peek;
end;

procedure TGpStack<T>.Clear;
begin
  FStack.Clear;
end;

function TGpStack<T>.GetCount: Integer;
begin
  Result := FStack.Count;
end;

constructor TGpQueue<T>.Create;
begin
  inherited Create;
  FQueue := TQueue<T>.Create;
end;

destructor TGpQueue<T>.Destroy;
begin
  FQueue.Free;
  inherited Destroy;
end;

procedure TGpQueue<T>.Enqueue(const Value: T);
begin
  FQueue.Enqueue(Value);
end;

function TGpQueue<T>.Dequeue: T;
begin
  Result := FQueue.Dequeue;
end;

function TGpQueue<T>.TryDequeue(out Value: T): Boolean;
begin
  Result := FQueue.Count > 0;
  if Result then
    Value := FQueue.Dequeue
  else
    Value := Default(T);
end;

function TGpQueue<T>.Peek: T;
begin
  Result := FQueue.Peek;
end;

procedure TGpQueue<T>.Clear;
begin
  FQueue.Clear;
end;

function TGpQueue<T>.GetCount: Integer;
begin
  Result := FQueue.Count;
end;

constructor TGpSpanEnumerator<T>.Create(const AData: TArray<T>; const AStart, ALength: Integer);
begin
  inherited Create;
  FData := AData;
  FStart := AStart;
  FLength := ALength;
  FIndex := -1;
end;

function TGpSpanEnumerator<T>.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FLength;
end;

function TGpSpanEnumerator<T>.DoGetCurrent: T;
begin
  Result := FData[FStart + FIndex];
end;

class function TGpSpan<T>.Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpSpan<T>;
begin
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  if AStart + ALength > System.Length(AData) then
    raise EArgumentOutOfRangeException.Create('ALength');
  Result.FData := AData;
  Result.FStart := AStart;
  Result.FLength := ALength;
end;

class function TGpSpan<T>.Create(const AData: TArray<T>): TGpSpan<T>;
begin
  Result.FData := AData;
  Result.FStart := 0;
  Result.FLength := System.Length(AData);
end;

function TGpSpan<T>.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

function TGpSpan<T>.Slice(const AStart, ALength: Integer): TGpSpan<T>;
begin
  Result := Create(FData, FStart + AStart, ALength);
end;

function TGpSpan<T>.ToArray: TArray<T>;
var
  I: Integer;
begin
  SetLength(Result, FLength);
  for I := 0 to FLength - 1 do
    Result[I] := FData[FStart + I];
end;

function TGpSpan<T>.GetEnumerator: TEnumerator<T>;
begin
  Result := TGpSpanEnumerator<T>.Create(FData, FStart, FLength);
end;

function TGpSpan<T>.GetItem(Index: Integer): T;
begin
  if (Index < 0) or (Index >= FLength) then
    raise EArgumentOutOfRangeException.Create('Index');
  Result := FData[FStart + Index];
end;

procedure TGpSpan<T>.SetItem(Index: Integer; const Value: T);
begin
  if (Index < 0) or (Index >= FLength) then
    raise EArgumentOutOfRangeException.Create('Index');
  FData[FStart + Index] := Value;
end;

function TGpSpan<T>.GetLength: Integer;
begin
  Result := FLength;
end;

end.

