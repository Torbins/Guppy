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

  { The single allowed core memory-block primitive.
    All engine-core raw-memory allocation goes through TGpAlloc -> TGpArena / TGpPool.
    No other unit in src/ may call System.GetMem / FreeMem / ReallocMem directly. }
  TGpAlloc = class sealed
  public
    { Ensure ABlock holds at least ASize bytes (growing it if necessary) and return
      a pointer to its data. SetLength zero-fills new bytes, so a freshly grown
      block is zero-initialized. The caller owns ABlock and must keep it alive while
      any pointer into it is live; blocks are never resized in place after use, so
      such pointers stay valid. This is the only core routine that obtains raw memory. }
    class procedure Block(var ABlock: TArray<Byte>; const ASize: NativeInt); static; inline;
  end;

  { Double-ended queue over a wrapped dynamic array. Push/Pop at both ends in O(1).
    Elements are handed out by value (caller owns the copy); the queue releases its
    reference on Pop/Clear/Destroy, so managed element types are not leaked. }
  TGpDeque<T> = class
  private
    FItems: TArray<T>;
    FHead: Integer;
    FCount: Integer;
    function GetCount: Integer; inline;
    function GetIsEmpty: Boolean; inline;
    function GetCapacity: Integer; inline;
    function GetItem(Index: Integer): T;
    procedure EnsureCapacity(const ANeeded: Integer);
    function Slot(const AIndex: Integer): Integer; inline;
  public
    constructor Create; overload;
    constructor CreateCapacity(const ACapacity: Integer); overload;
    destructor Destroy; override;
    procedure PushBack(const Value: T); inline;
    procedure PushFront(const Value: T); inline;
    function PopBack: T; inline;
    function PopFront: T; inline;
    function TryPopBack(out Value: T): Boolean; inline;
    function TryPopFront(out Value: T): Boolean; inline;
    function PeekBack: T; inline;
    function PeekFront: T; inline;
    procedure Clear; inline;
    function ToArray: TArray<T>; inline;
    function GetEnumerator: TGpEnumerator<T>; inline;
    property Count: Integer read GetCount;
    property Capacity: Integer read GetCapacity;
    property IsEmpty: Boolean read GetIsEmpty;
    { Logical order, front(0) .. back(Count-1). }
    property Items[Index: Integer]: T read GetItem;
  end;

  TGpDequeEnumerator<T> = class(TGpEnumerator<T>)
  private
    FDeque: TGpDeque<T>;
    FIndex: Integer;
  public
    constructor Create(ADeque: TGpDeque<T>);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: T; override;
  end;

  { Ring (circular) buffer of fixed capacity. Push appends; when full it overwrites
    the oldest element. Useful for fixed-size history / sliding windows. }
  TGpRing<T> = class
  private
    FItems: TArray<T>;
    FHead: Integer;  // oldest element
    FTail: Integer;  // next write slot
    FCount: Integer;
    function GetCount: Integer; inline;
    function GetIsEmpty: Boolean; inline;
    function GetIsFull: Boolean; inline;
    function GetCapacity: Integer; inline;
    function GetItem(Index: Integer): T;
    function Slot(const AIndex: Integer): Integer; inline;
  public
    constructor Create(const ACapacity: Integer);
    destructor Destroy; override;
    procedure Push(const Value: T); inline;
    function Pop: T; inline;
    function TryPop(out Value: T): Boolean; inline;
    function Peek: T; inline;
    procedure Clear; inline;
    function ToArray: TArray<T>; inline;
    function GetEnumerator: TGpEnumerator<T>; inline;
    property Count: Integer read GetCount;
    property Capacity: Integer read GetCapacity;
    property IsEmpty: Boolean read GetIsEmpty;
    property IsFull: Boolean read GetIsFull;
    { Logical order, oldest(0) .. newest(Count-1). }
    property Items[Index: Integer]: T read GetItem;
  end;

  TGpRingEnumerator<T> = class(TGpEnumerator<T>)
  private
    FRing: TGpRing<T>;
    FIndex: Integer;
  public
    constructor Create(ARing: TGpRing<T>);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: T; override;
  end;

  { Bump-pointer region allocator. Hands out raw memory blocks from TGpAlloc;
    all allocated memory is released together by Clear/Destroy. No per-allocation
    free. Suitable for parse/box arenas with uniform lifetime. All handed-out
    memory is zero-initialized. }
  TGpArena = class
  private
    FBlocks: TList<TArray<Byte>>;
    FCurBlock: TArray<Byte>;
    FCurPos: NativeInt;
    FBlockSize: NativeInt;
    FAllocated: NativeInt;
    function AllocBlock(const ASize: NativeInt): TArray<Byte>;
  public
    constructor Create(ABlockSize: NativeInt = 4096);
    destructor Destroy; override;
    function Alloc(const ASize: NativeInt): Pointer;
    function AllocZero(const ASize: NativeInt): Pointer;
    procedure Clear;
    function GetBlockCount: Integer; inline;
    property Allocated: NativeInt read FAllocated;
    property BlockCount: Integer read GetBlockCount;
    property BlockSize: NativeInt read FBlockSize;
  end;

  { Pool of class instances (nodes/boxes). Acquire returns a pooled or freshly
    created instance (T.Create); Release returns it to the pool. Destroy frees all
    pooled instances. The caller is responsible for resetting acquired instance
    state before reuse. }
  TGpPool<T: class, constructor> = class
  private
    FFree: TStack<T>;
    FCreated: Integer;
    function GetCount: Integer; inline;
    function GetAvailable: Integer; inline;
    function GetInUse: Integer; inline;
  public
    constructor Create;
    destructor Destroy; override;
    function Acquire: T; inline;
    procedure Release(const AItem: T); inline;
    procedure Clear;
    property Count: Integer read GetCount;
    property Available: Integer read GetAvailable;
    property InUse: Integer read GetInUse;
  end;

  { Abstract base class for tree nodes (DOM elements, layout boxes, etc.).

    Children are stored in insertion order. FParent is non-owning.
    An attached child is owned by its parent, recursively.
    Removing a child detaches it without freeing it. Clearing or destroying a
    node frees children that are still attached. Attaching a child removes it
    from any previous parent without freeing it. }
  TGpTree = class abstract
  strict private
    FParent: TGpTree;
    FChildren: TArray<TGpTree>;
    procedure BaseFreeChildren;
  strict protected
    { Navigation: shared by every subclass; concrete subclasses expose
      appropriately typed public wrappers. Internal operations use TGpTree. }
    function BaseParent: TGpTree; inline;
    function BaseChildCount: Integer; inline;
    function BaseChild(Index: Integer): TGpTree; inline;
    function BaseRoot: TGpTree;
    function BaseDepth: Integer;
    function BaseSiblingIndex: Integer;
    function BaseHasChildren: Boolean; inline;
    function BaseIsLeaf: Boolean; inline;
    function BaseIsAncestorOf(const ADescendant: TGpTree): Boolean;
    function BaseIsDescendantOf(const AAncestor: TGpTree): Boolean;
    procedure BaseForEachChild(const AVisitor: TProc<TGpTree>);
    function BaseFind(const APredicate: TPredicate<TGpTree>): TGpTree;
    { Child mutation + lifetime. }
    function BaseChildIndex(const AChild: TGpTree): Integer;
    function BaseAddChild(const AChild: TGpTree): Integer;
    function BaseInsertChildAt(const AChild: TGpTree; AIndex: Integer): Integer;
    function BaseRemoveChildAt(AIndex: Integer): TGpTree;
    function BaseRemoveChild(const AChild: TGpTree): Boolean;
    procedure BaseClear; // free children still attached
  public
    constructor Create; virtual;
    destructor Destroy; override;
  end;

  TGpSpanEnumerator<T> = class;

  TGpSpan<T> = record
  private type
    PT = ^T;
  private
    FData: PT;
    FLength: Integer;
    function GetItem(Index: Integer): T;
    procedure SetItem(Index: Integer; const Value: T);
    function GetLength: Integer; inline;
  public
    class function Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpSpan<T>; overload; static; inline;
    class function Create(const AData: TArray<T>): TGpSpan<T>; overload; static; inline;
    class function CreatePointer(const AData: Pointer; const ALength: Integer): TGpSpan<T>; static;
    function IsEmpty: Boolean; inline;
    function Slice(const AStart, ALength: Integer): TGpSpan<T>;
    function ToArray: TArray<T>;
    function GetEnumerator: TGpSpanEnumerator<T>;
    property Length: Integer read GetLength;
    property Item[Index: Integer]: T read GetItem write SetItem;
  end;

  TGpReadOnlySpan<T> = record
  private type
    PT = ^T;
  private
    FData: PT;
    FLength: Integer;
    function GetItem(Index: Integer): T;
    function GetLength: Integer; inline;
  public
    class function Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpReadOnlySpan<T>; overload; static;
    class function Create(const AData: TArray<T>): TGpReadOnlySpan<T>; overload; static;
    class function CreatePointer(const AData: Pointer; const ALength: Integer): TGpReadOnlySpan<T>; static;
    function IsEmpty: Boolean; inline;
    function Slice(const AStart, ALength: Integer): TGpReadOnlySpan<T>;
    function ToArray: TArray<T>;
    function GetEnumerator: TGpSpanEnumerator<T>;
    property Length: Integer read GetLength;
    property Item[Index: Integer]: T read GetItem;
  end;

  TGpSpanEnumerator<T> = class(TEnumerator<T>)
  private
    FSpan: TGpSpan<T>;
    FIndex: Integer;
  public
    constructor Create(const AData: Pointer; const ALength: Integer);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: T; override;
  end;

  TGpBytes = TGpSpan<Byte>;

  TGpUtf8Span = record
  private
    FSpan: TGpReadOnlySpan<Byte>;
    function GetByte(Index: Integer): Byte;
    function GetLength: Integer; inline;
  public
    class function Create(const ASource: UTF8String): TGpUtf8Span; overload; static;
    class function Create(const ASource: UTF8String; const AStart, ALength: Integer): TGpUtf8Span; overload; static;
    class function Create(const ABytes: TBytes; const AStart, ALength: Integer): TGpUtf8Span; overload; static;
    class function Create(const ABytes: TBytes): TGpUtf8Span; overload; static;
    class function CreatePointer(const AData: PByte; const ALength: Integer): TGpUtf8Span; static;
    function IsEmpty: Boolean; inline;
    function Slice(const AStart, ALength: Integer): TGpUtf8Span;
    function ToBytes: TBytes;
    function ToUtf8String: UTF8String;
    property Item[Index: Integer]: Byte read GetByte;
    property Length: Integer read GetLength;
  end;

  TGpUtf16Span = record
  private
    FSpan: TGpReadOnlySpan<Char>;
    function GetChar(Index: Integer): Char;
    function GetLength: Integer; inline;
  public
    class function Create(const ASource: UnicodeString): TGpUtf16Span; overload; static;
    class function Create(const ASource: UnicodeString; const AStart, ALength: Integer): TGpUtf16Span; overload; static;
    class function CreatePointer(const AData: PChar; const ALength: Integer): TGpUtf16Span; static;
    function IsEmpty: Boolean; inline;
    function Slice(const AStart, ALength: Integer): TGpUtf16Span;
    function Equals(const AValue: UnicodeString): Boolean;
    function EqualsText(const AValue: UnicodeString): Boolean;
    function ToString: UnicodeString;
    property Item[Index: Integer]: Char read GetChar;
    property Length: Integer read GetLength;
  end;

  TGpStringSpan = TGpUtf16Span;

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

{ TGpTree }

constructor TGpTree.Create;
begin
  inherited Create;
  FParent := nil;
  FChildren := nil;
end;

destructor TGpTree.Destroy;
begin
  BaseFreeChildren;
  inherited Destroy;
end;

function TGpTree.BaseParent: TGpTree;
begin
  Result := FParent;
end;

function TGpTree.BaseChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TGpTree.BaseChild(Index: Integer): TGpTree;
begin
  Result := FChildren[Index];
end;

function TGpTree.BaseRoot: TGpTree;
begin
  Result := Self;
  while Result.FParent <> nil do
    Result := Result.FParent;
end;

function TGpTree.BaseDepth: Integer;
var
  LNode: TGpTree;
begin
  Result := 0;
  LNode := FParent;
  while LNode <> nil do
  begin
    Inc(Result);
    LNode := LNode.FParent;
  end;
end;

function TGpTree.BaseSiblingIndex: Integer;
begin
  Result := -1;
  if FParent = nil then
    Exit;
  Result := FParent.BaseChildIndex(Self);
end;

function TGpTree.BaseHasChildren: Boolean;
begin
  Result := BaseChildCount > 0;
end;

function TGpTree.BaseIsLeaf: Boolean;
begin
  Result := BaseChildCount = 0;
end;

function TGpTree.BaseIsAncestorOf(const ADescendant: TGpTree): Boolean;
var
  LNode: TGpTree;
begin
  Result := False;
  if ADescendant = nil then
    Exit;
  LNode := ADescendant.FParent;
  while LNode <> nil do
  begin
    if LNode = Self then
    begin
      Result := True;
      Exit;
    end;
    LNode := LNode.FParent;
  end;
end;

function TGpTree.BaseIsDescendantOf(const AAncestor: TGpTree): Boolean;
begin
  Result := (AAncestor <> nil) and AAncestor.BaseIsAncestorOf(Self);
end;

procedure TGpTree.BaseForEachChild(const AVisitor: TProc<TGpTree>);
var
  I: Integer;
begin
  if not Assigned(AVisitor) then
    Exit;
  for I := 0 to BaseChildCount - 1 do
    AVisitor(BaseChild(I));
end;

function TGpTree.BaseFind(const APredicate: TPredicate<TGpTree>): TGpTree;
var
  I: Integer;
begin
  Result := nil;
  if not Assigned(APredicate) then
    Exit;
  if APredicate(Self) then
  begin
    Result := Self;
    Exit;
  end;
  for I := 0 to BaseChildCount - 1 do
  begin
    Result := BaseChild(I).BaseFind(APredicate);
    if Result <> nil then
      Exit;
  end;
end;

function TGpTree.BaseChildIndex(const AChild: TGpTree): Integer;
var
  I: Integer;
begin
  Result := -1;
  if AChild = nil then
    Exit;
  for I := 0 to BaseChildCount - 1 do
    if BaseChild(I) = AChild then
    begin
      Result := I;
      Exit;
    end;
end;

function TGpTree.BaseAddChild(const AChild: TGpTree): Integer;
begin
  Result := BaseInsertChildAt(AChild, BaseChildCount);
end;

function TGpTree.BaseInsertChildAt(const AChild: TGpTree; AIndex: Integer): Integer;
var
  K, N: Integer;
begin
  Result := -1;
  if (AChild = nil) or (AChild = Self) then
    Exit;
  if AChild.FParent <> nil then
    AChild.FParent.BaseRemoveChild(AChild);
  N := BaseChildCount;
  if AIndex < 0 then
    AIndex := 0;
  if AIndex > N then
    AIndex := N;
  SetLength(FChildren, N + 1);
  for K := N - 1 downto AIndex do
    FChildren[K + 1] := FChildren[K];
  FChildren[AIndex] := AChild;
  AChild.FParent := Self;
  Result := AIndex;
end;

function TGpTree.BaseRemoveChildAt(AIndex: Integer): TGpTree;
var
  K, N: Integer;
begin
  Result := nil;
  N := BaseChildCount;
  if (AIndex < 0) or (AIndex >= N) then
    Exit;
  Result := FChildren[AIndex];
  for K := AIndex to N - 2 do
    FChildren[K] := FChildren[K + 1];
  SetLength(FChildren, N - 1);
  Result.FParent := nil;
end;

function TGpTree.BaseRemoveChild(const AChild: TGpTree): Boolean;
var
  I: Integer;
begin
  Result := False;
  I := BaseChildIndex(AChild);
  if I < 0 then
    Exit;
  BaseRemoveChildAt(I);
  Result := True;
end;

procedure TGpTree.BaseClear;
begin
  BaseFreeChildren;
end;

procedure TGpTree.BaseFreeChildren;
var
  C: TGpTree;
  OldChildren: TArray<TGpTree>;
begin
  if BaseChildCount = 0 then
    Exit;
  OldChildren := FChildren;
  FChildren := nil;
  for C in OldChildren do
    C.FParent := nil;
  for C in OldChildren do
    C.Free;
end;

{ TGpAlloc }

class procedure TGpAlloc.Block(var ABlock: TArray<Byte>; const ASize: NativeInt);
begin
  if System.Length(ABlock) < ASize then
    System.SetLength(ABlock, ASize);
end;

{ TGpDeque<T> }

constructor TGpDeque<T>.Create;
begin
  inherited Create;
end;

constructor TGpDeque<T>.CreateCapacity(const ACapacity: Integer);
begin
  inherited Create;
  if ACapacity < 0 then
    raise EArgumentOutOfRangeException.Create('ACapacity');
  SetLength(FItems, ACapacity);
end;

destructor TGpDeque<T>.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TGpDeque<T>.GetCount: Integer;
begin
  Result := FCount;
end;

function TGpDeque<T>.GetIsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

function TGpDeque<T>.GetCapacity: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpDeque<T>.Slot(const AIndex: Integer): Integer;
begin
  Result := (FHead + AIndex) mod System.Length(FItems);
end;

function TGpDeque<T>.GetItem(Index: Integer): T;
begin
  if (Index < 0) or (Index >= FCount) then
    raise EArgumentOutOfRangeException.Create('Index');
  Result := FItems[Slot(Index)];
end;

procedure TGpDeque<T>.EnsureCapacity(const ANeeded: Integer);
var
  NewCap: Integer;
  NewItems: TArray<T>;
  I: Integer;
begin
  if System.Length(FItems) >= ANeeded then
    Exit;
  NewCap := System.Length(FItems);
  if NewCap = 0 then
    NewCap := 4
  else
    NewCap := NewCap * 2;
  while NewCap < ANeeded do
    NewCap := NewCap * 2;
  SetLength(NewItems, NewCap);
  for I := 0 to FCount - 1 do
    NewItems[I] := FItems[Slot(I)];
  FItems := NewItems;
  FHead := 0;
end;

procedure TGpDeque<T>.PushBack(const Value: T);
var
  Idx: Integer;
begin
  if FCount = System.Length(FItems) then
    EnsureCapacity(FCount + 1);
  Idx := Slot(FCount);
  FItems[Idx] := Value;
  Inc(FCount);
end;

procedure TGpDeque<T>.PushFront(const Value: T);
var
  Idx: Integer;
begin
  if FCount = System.Length(FItems) then
    EnsureCapacity(FCount + 1);
  FHead := (FHead - 1 + System.Length(FItems)) mod System.Length(FItems);
  Idx := FHead;
  FItems[Idx] := Value;
  Inc(FCount);
end;

function TGpDeque<T>.PopBack: T;
var
  Idx: Integer;
begin
  if FCount = 0 then
    raise EListError.Create('deque is empty');
  Dec(FCount);
  Idx := Slot(FCount);
  Result := FItems[Idx];
  FItems[Idx] := Default(T);
end;

function TGpDeque<T>.PopFront: T;
begin
  if FCount = 0 then
    raise EListError.Create('deque is empty');
  Result := FItems[FHead];
  FItems[FHead] := Default(T);
  FHead := Slot(1);
  Dec(FCount);
end;

function TGpDeque<T>.TryPopBack(out Value: T): Boolean;
var
  Idx: Integer;
begin
  Result := FCount > 0;
  if Result then
  begin
    Dec(FCount);
    Idx := Slot(FCount);
    Value := FItems[Idx];
    FItems[Idx] := Default(T);
  end
  else
    Value := Default(T);
end;

function TGpDeque<T>.TryPopFront(out Value: T): Boolean;
begin
  Result := FCount > 0;
  if Result then
  begin
    Value := FItems[FHead];
    FItems[FHead] := Default(T);
    FHead := Slot(1);
    Dec(FCount);
  end
  else
    Value := Default(T);
end;

function TGpDeque<T>.PeekBack: T;
begin
  if FCount = 0 then
    raise EListError.Create('deque is empty');
  Result := FItems[Slot(FCount - 1)];
end;

function TGpDeque<T>.PeekFront: T;
begin
  if FCount = 0 then
    raise EListError.Create('deque is empty');
  Result := FItems[FHead];
end;

procedure TGpDeque<T>.Clear;
begin
  FItems := nil;
  FCount := 0;
  FHead := 0;
end;

function TGpDeque<T>.ToArray: TArray<T>;
var
  I: Integer;
begin
  SetLength(Result, FCount);
  if FCount = 0 then
    Exit;
  for I := 0 to FCount - 1 do
    Result[I] := FItems[Slot(I)];
end;

function TGpDeque<T>.GetEnumerator: TGpEnumerator<T>;
begin
  Result := TGpDequeEnumerator<T>.Create(Self);
end;

{ TGpDequeEnumerator<T> }

constructor TGpDequeEnumerator<T>.Create(ADeque: TGpDeque<T>);
begin
  inherited Create;
  FDeque := ADeque;
  FIndex := -1;
end;

function TGpDequeEnumerator<T>.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FDeque.Count;
end;

function TGpDequeEnumerator<T>.DoGetCurrent: T;
begin
  Result := FDeque.Items[FIndex];
end;

{ TGpRing<T> }

constructor TGpRing<T>.Create(const ACapacity: Integer);
begin
  inherited Create;
  if ACapacity < 1 then
    raise EArgumentOutOfRangeException.Create('ACapacity');
  SetLength(FItems, ACapacity);
  FHead := 0;
  FTail := 0;
  FCount := 0;
end;

destructor TGpRing<T>.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TGpRing<T>.GetCount: Integer;
begin
  Result := FCount;
end;

function TGpRing<T>.GetIsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

function TGpRing<T>.GetIsFull: Boolean;
begin
  Result := FCount = System.Length(FItems);
end;

function TGpRing<T>.GetCapacity: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpRing<T>.Slot(const AIndex: Integer): Integer;
begin
  Result := (FHead + AIndex) mod System.Length(FItems);
end;

function TGpRing<T>.GetItem(Index: Integer): T;
begin
  if (Index < 0) or (Index >= FCount) then
    raise EArgumentOutOfRangeException.Create('Index');
  Result := FItems[Slot(Index)];
end;

procedure TGpRing<T>.Push(const Value: T);
var
  Idx: Integer;
begin
  Idx := FTail;
  FItems[Idx] := Value;
  FTail := (FTail + 1) mod System.Length(FItems);
  if FCount = System.Length(FItems) then
    FHead := FTail
  else
    Inc(FCount);
end;

function TGpRing<T>.Pop: T;
begin
  if FCount = 0 then
    raise EListError.Create('ring is empty');
  Result := FItems[FHead];
  FItems[FHead] := Default(T);
  FHead := (FHead + 1) mod System.Length(FItems);
  Dec(FCount);
end;

function TGpRing<T>.TryPop(out Value: T): Boolean;
begin
  Result := FCount > 0;
  if Result then
  begin
    Value := FItems[FHead];
    FItems[FHead] := Default(T);
    FHead := (FHead + 1) mod System.Length(FItems);
    Dec(FCount);
  end
  else
    Value := Default(T);
end;

function TGpRing<T>.Peek: T;
begin
  if FCount = 0 then
    raise EListError.Create('ring is empty');
  Result := FItems[FHead];
end;

procedure TGpRing<T>.Clear;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    FItems[Slot(I)] := Default(T);
  FCount := 0;
  FHead := 0;
  FTail := 0;
end;

function TGpRing<T>.ToArray: TArray<T>;
var
  I: Integer;
begin
  SetLength(Result, FCount);
  if FCount = 0 then
    Exit;
  for I := 0 to FCount - 1 do
    Result[I] := FItems[Slot(I)];
end;

function TGpRing<T>.GetEnumerator: TGpEnumerator<T>;
begin
  Result := TGpRingEnumerator<T>.Create(Self);
end;

{ TGpRingEnumerator<T> }

constructor TGpRingEnumerator<T>.Create(ARing: TGpRing<T>);
begin
  inherited Create;
  FRing := ARing;
  FIndex := -1;
end;

function TGpRingEnumerator<T>.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FRing.Count;
end;

function TGpRingEnumerator<T>.DoGetCurrent: T;
begin
  Result := FRing.Items[FIndex];
end;

{ TGpArena }

constructor TGpArena.Create(ABlockSize: NativeInt);
begin
  inherited Create;
  if ABlockSize < 1 then
    ABlockSize := 1;
  FBlockSize := ABlockSize;
  FBlocks := TList<TArray<Byte>>.Create;
end;

destructor TGpArena.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TGpArena.AllocBlock(const ASize: NativeInt): TArray<Byte>;
begin
  Result := nil;
  if ASize > 0 then
  begin
    TGpAlloc.Block(Result, ASize);
    FBlocks.Add(Result);
  end;
end;

function TGpArena.GetBlockCount: Integer;
begin
  if FBlocks = nil then
    Result := 0
  else
    Result := FBlocks.Count;
end;

function TGpArena.Alloc(const ASize: NativeInt): Pointer;
var
  Aligned: NativeInt;
  Need: NativeInt;
begin
  Result := nil;
  if ASize <= 0 then
    Exit;
  Aligned := (ASize + (SizeOf(Pointer) - 1)) and not (SizeOf(Pointer) - 1);
  if (FCurBlock = nil) or (FCurPos + Aligned > System.Length(FCurBlock)) then
  begin
    if Aligned > FBlockSize then
      Need := Aligned
    else
      Need := FBlockSize;
    FCurBlock := AllocBlock(Need);
    FCurPos := 0;
  end;
  Result := @FCurBlock[Integer(FCurPos)];
  Inc(FCurPos, Aligned);
  Inc(FAllocated, Aligned);
end;

function TGpArena.AllocZero(const ASize: NativeInt): Pointer;
begin
  // Blocks are zero-initialized by TGpAlloc.Block (SetLength), so handed-out
  // memory is already zero. AllocZero is a separate entry point for clarity.
  Result := Alloc(ASize);
end;

procedure TGpArena.Clear;
begin
  FreeAndNil(FBlocks);
  FCurBlock := nil;
  FCurPos := 0;
  FAllocated := 0;
end;

{ TGpPool<T> }

constructor TGpPool<T>.Create;
begin
  inherited Create;
  FFree := TStack<T>.Create;
  FCreated := 0;
end;

destructor TGpPool<T>.Destroy;
begin
  Clear;
  FFree.Free;
  inherited Destroy;
end;

function TGpPool<T>.GetCount: Integer;
begin
  Result := FCreated;
end;

function TGpPool<T>.GetAvailable: Integer;
begin
  Result := FFree.Count;
end;

function TGpPool<T>.GetInUse: Integer;
begin
  Result := FCreated - FFree.Count;
end;

function TGpPool<T>.Acquire: T;
begin
  if FFree.Count > 0 then
    Result := FFree.Pop
  else
  begin
    Result := T.Create;
    Inc(FCreated);
  end;
end;

procedure TGpPool<T>.Release(const AItem: T);
begin
  if AItem <> nil then
    FFree.Push(AItem);
end;

procedure TGpPool<T>.Clear;
var
  Item: T;
begin
  while FFree.Count > 0 do
  begin
    Item := FFree.Pop;
    Item.Free;
  end;
end;

constructor TGpSpanEnumerator<T>.Create(const AData: Pointer; const ALength: Integer);
begin
  inherited Create;
  FSpan := TGpSpan<T>.CreatePointer(AData, ALength);
  FIndex := -1;
end;

function TGpSpanEnumerator<T>.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FSpan.Length;
end;

function TGpSpanEnumerator<T>.DoGetCurrent: T;
begin
  Result := FSpan.Item[FIndex];
end;

class function TGpSpan<T>.Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpSpan<T>;
var
  L: Integer;
begin
  Result := Default(TGpSpan<T>);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  L := System.Length(AData);
  if AStart > L then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > L - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  Result.FLength := ALength;
  if ALength > 0 then
    Result.FData := @AData[AStart];
end;

class function TGpSpan<T>.Create(const AData: TArray<T>): TGpSpan<T>;
begin
  Result := Default(TGpSpan<T>);
  Result.FLength := System.Length(AData);
  if Result.FLength > 0 then
    Result.FData := @AData[0];
end;

class function TGpSpan<T>.CreatePointer(const AData: Pointer; const ALength: Integer): TGpSpan<T>;
begin
  Result := Default(TGpSpan<T>);
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  Result.FData := PT(AData);
  Result.FLength := ALength;
end;

function TGpSpan<T>.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

function TGpSpan<T>.Slice(const AStart, ALength: Integer): TGpSpan<T>;
begin
  Result := Default(TGpSpan<T>);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  if AStart > FLength then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > FLength - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  Result.FData := FData;
  if Result.FData <> nil then
    Inc(Result.FData, AStart);
  Result.FLength := ALength;
end;

function TGpSpan<T>.ToArray: TArray<T>;
var
  I: Integer;
begin
  SetLength(Result, FLength);
  for I := 0 to FLength - 1 do
    Result[I] := GetItem(I);
end;

function TGpSpan<T>.GetEnumerator: TGpSpanEnumerator<T>;
begin
  Result := TGpSpanEnumerator<T>.Create(Pointer(FData), FLength);
end;

function TGpSpan<T>.GetItem(Index: Integer): T;
var
  P: PT;
begin
  if (Index < 0) or (Index >= FLength) then
    raise EArgumentOutOfRangeException.Create('Index');
  P := FData;
  Inc(P, Index);
  Result := P^;
end;

procedure TGpSpan<T>.SetItem(Index: Integer; const Value: T);
var
  P: PT;
begin
  if (Index < 0) or (Index >= FLength) then
    raise EArgumentOutOfRangeException.Create('Index');
  P := FData;
  Inc(P, Index);
  P^ := Value;
end;

function TGpSpan<T>.GetLength: Integer;
begin
  Result := FLength;
end;

class function TGpReadOnlySpan<T>.Create(const AData: TArray<T>; const AStart, ALength: Integer): TGpReadOnlySpan<T>;
var
  L: Integer;
begin
  Result := Default(TGpReadOnlySpan<T>);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  L := System.Length(AData);
  if AStart > L then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > L - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  Result.FLength := ALength;
  if ALength > 0 then
    Result.FData := @AData[AStart];
end;

class function TGpReadOnlySpan<T>.Create(const AData: TArray<T>): TGpReadOnlySpan<T>;
begin
  Result := Default(TGpReadOnlySpan<T>);
  Result.FLength := System.Length(AData);
  if Result.FLength > 0 then
    Result.FData := @AData[0];
end;

class function TGpReadOnlySpan<T>.CreatePointer(const AData: Pointer; const ALength: Integer): TGpReadOnlySpan<T>;
begin
  Result := Default(TGpReadOnlySpan<T>);
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  Result.FData := PT(AData);
  Result.FLength := ALength;
end;

function TGpReadOnlySpan<T>.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

function TGpReadOnlySpan<T>.Slice(const AStart, ALength: Integer): TGpReadOnlySpan<T>;
begin
  Result := Default(TGpReadOnlySpan<T>);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  if AStart > FLength then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > FLength - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  Result.FData := FData;
  if Result.FData <> nil then
    Inc(Result.FData, AStart);
  Result.FLength := ALength;
end;

function TGpReadOnlySpan<T>.ToArray: TArray<T>;
var
  I: Integer;
begin
  SetLength(Result, FLength);
  for I := 0 to FLength - 1 do
    Result[I] := GetItem(I);
end;

function TGpReadOnlySpan<T>.GetEnumerator: TGpSpanEnumerator<T>;
begin
  Result := TGpSpanEnumerator<T>.Create(Pointer(FData), FLength);
end;

function TGpReadOnlySpan<T>.GetItem(Index: Integer): T;
var
  P: PT;
begin
  if (Index < 0) or (Index >= FLength) then
    raise EArgumentOutOfRangeException.Create('Index');
  P := FData;
  Inc(P, Index);
  Result := P^;
end;

function TGpReadOnlySpan<T>.GetLength: Integer;
begin
  Result := FLength;
end;

class function TGpUtf8Span.Create(const ASource: UTF8String): TGpUtf8Span;
begin
  Result := Create(ASource, 0, System.Length(ASource));
end;

class function TGpUtf8Span.Create(const ASource: UTF8String; const AStart, ALength: Integer): TGpUtf8Span;
var
  L: Integer;
  P: PAnsiChar;
begin
  Result := Default(TGpUtf8Span);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  L := System.Length(ASource);
  if AStart > L then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > L - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  if ALength = 0 then
    Result.FSpan := TGpReadOnlySpan<Byte>.CreatePointer(nil, 0)
  else
  begin
    P := PAnsiChar(ASource);
    Inc(P, AStart);
    Result.FSpan := TGpReadOnlySpan<Byte>.CreatePointer(PByte(P), ALength);
  end;
end;

class function TGpUtf8Span.Create(const ABytes: TBytes; const AStart, ALength: Integer): TGpUtf8Span;
var
  L: Integer;
begin
  Result := Default(TGpUtf8Span);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  L := System.Length(ABytes);
  if AStart > L then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > L - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  if ALength = 0 then
    Result.FSpan := TGpReadOnlySpan<Byte>.CreatePointer(nil, 0)
  else
    Result.FSpan := TGpReadOnlySpan<Byte>.CreatePointer(@ABytes[AStart], ALength);
end;

class function TGpUtf8Span.Create(const ABytes: TBytes): TGpUtf8Span;
begin
  Result := Create(ABytes, 0, System.Length(ABytes));
end;

class function TGpUtf8Span.CreatePointer(const AData: PByte; const ALength: Integer): TGpUtf8Span;
begin
  Result := Default(TGpUtf8Span);
  Result.FSpan := TGpReadOnlySpan<Byte>.CreatePointer(Pointer(AData), ALength);
end;

function TGpUtf8Span.IsEmpty: Boolean;
begin
  Result := FSpan.IsEmpty;
end;

function TGpUtf8Span.Slice(const AStart, ALength: Integer): TGpUtf8Span;
begin
  Result := Default(TGpUtf8Span);
  Result.FSpan := FSpan.Slice(AStart, ALength);
end;

function TGpUtf8Span.ToBytes: TBytes;
begin
  Result := FSpan.ToArray;
end;

function TGpUtf8Span.ToUtf8String: UTF8String;
var
  B: TBytes;
  I: Integer;
begin
  B := ToBytes;
  SetLength(Result, System.Length(B));
  for I := 0 to High(B) do
    Result[I + 1] := AnsiChar(B[I]);
end;

function TGpUtf8Span.GetByte(Index: Integer): Byte;
begin
  Result := FSpan.Item[Index];
end;

function TGpUtf8Span.GetLength: Integer;
begin
  Result := FSpan.Length;
end;

class function TGpUtf16Span.Create(const ASource: UnicodeString): TGpUtf16Span;
begin
  Result := Create(ASource, 0, System.Length(ASource));
end;

class function TGpUtf16Span.Create(const ASource: UnicodeString; const AStart, ALength: Integer): TGpUtf16Span;
var
  L: Integer;
  P: PChar;
begin
  Result := Default(TGpUtf16Span);
  if AStart < 0 then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength < 0 then
    raise EArgumentOutOfRangeException.Create('ALength');
  L := System.Length(ASource);
  if AStart > L then
    raise EArgumentOutOfRangeException.Create('AStart');
  if ALength > L - AStart then
    raise EArgumentOutOfRangeException.Create('ALength');

  if ALength = 0 then
    Result.FSpan := TGpReadOnlySpan<Char>.CreatePointer(nil, 0)
  else
  begin
    P := PChar(ASource);
    Inc(P, AStart);
    Result.FSpan := TGpReadOnlySpan<Char>.CreatePointer(Pointer(P), ALength);
  end;
end;

class function TGpUtf16Span.CreatePointer(const AData: PChar; const ALength: Integer): TGpUtf16Span;
begin
  Result := Default(TGpUtf16Span);
  Result.FSpan := TGpReadOnlySpan<Char>.CreatePointer(Pointer(AData), ALength);
end;

function TGpUtf16Span.IsEmpty: Boolean;
begin
  Result := FSpan.IsEmpty;
end;

function TGpUtf16Span.Slice(const AStart, ALength: Integer): TGpUtf16Span;
begin
  Result := Default(TGpUtf16Span);
  Result.FSpan := FSpan.Slice(AStart, ALength);
end;

function TGpUtf16Span.Equals(const AValue: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := False;
  if FSpan.Length <> System.Length(AValue) then
    Exit;
  for I := 0 to FSpan.Length - 1 do
    if FSpan.Item[I] <> AValue[I + 1] then
      Exit;
  Result := True;
end;

function TGpUtf16Span.EqualsText(const AValue: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := False;
  if FSpan.Length <> System.Length(AValue) then
    Exit;
  for I := 0 to FSpan.Length - 1 do
    if not SameText(string(FSpan.Item[I]), string(AValue[I + 1])) then
      Exit;
  Result := True;
end;

function TGpUtf16Span.ToString: UnicodeString;
var
  I: Integer;
begin
  SetLength(Result, FSpan.Length);
  for I := 0 to FSpan.Length - 1 do
    Result[I + 1] := FSpan.Item[I];
end;

function TGpUtf16Span.GetChar(Index: Integer): Char;
begin
  Result := FSpan.Item[Index];
end;

function TGpUtf16Span.GetLength: Integer;
begin
  Result := FSpan.Length;
end;

end.

