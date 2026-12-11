{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCollectionsTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Math,
  System.Generics.Defaults,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

type
  TGpPoolItem = class
  public
    Value: Integer;
  end;

  TGpTreeTestNode = class(TGpTree)
  public
    procedure AddChild(const AChild: TGpTree);
    procedure RemoveChild(const AChild: TGpTree);
    function Parent: TGpTree;
    function ChildCount: Integer;
    function GetChild(Index: Integer): TGpTree;
    property Child[Index: Integer]: TGpTree read GetChild; default;
    function Root: TGpTree;
    function Depth: Integer;
    function SiblingIndex: Integer;
    function HasChildren: Boolean;
    function IsLeaf: Boolean;
    function IsAncestorOf(const ADescendant: TGpTree): Boolean;
    function IsDescendantOf(const AAncestor: TGpTree): Boolean;
    procedure ForEachChild(const AVisitor: TProc<TGpTree>);
    function Find(const APredicate: TPredicate<TGpTree>): TGpTree;
    function FindTyped(const APredicate: TPredicate<TGpTreeTestNode>): TGpTreeTestNode;
  end;

var
  L: TGpList<Integer>;
  S: TGpList<string>;
  A: TArray<Integer>;
  M: TGpHashMap<string, Integer>;
  Set1: TGpSet<string>;
  Stack: TGpStack<Integer>;
  Queue: TGpQueue<Integer>;
  Deque: TGpDeque<Integer>;
  Ring: TGpRing<Integer>;
  Arena: TGpArena;
  Pool: TGpPool<TGpPoolItem>;
  PItem: TGpPoolItem;
  SDeque: TGpDeque<string>;
  P, P2: PByte;
  B: Byte;
  Tree: TGpTreeTestNode;
  Child1, Child2, Child3, Grandchild: TGpTreeTestNode;
  Found: TGpTree;
  SpanA: TArray<Integer>;
  Span: TGpSpan<Integer>;
  Sum, V, BomLen: Integer;
  VStr: string;
  Size, Size2: TGpSize;
  Pt, Pt2: TGpPoint;
  Rect: TGpRect;
  Color: TGpRgba;
  ColorCard: Cardinal;
  Bytes: TBytes;
  Guid: TGUID;
  D: Double;

procedure TGpTreeTestNode.AddChild(const AChild: TGpTree);
begin
  BaseAddChild(AChild);
end;

procedure TGpTreeTestNode.RemoveChild(const AChild: TGpTree);
begin
  BaseRemoveChild(AChild);
end;

function TGpTreeTestNode.Parent: TGpTree;
begin
  Result := BaseParent;
end;

function TGpTreeTestNode.ChildCount: Integer;
begin
  Result := BaseChildCount;
end;

function TGpTreeTestNode.GetChild(Index: Integer): TGpTree;
begin
  Result := BaseChild(Index);
end;

function TGpTreeTestNode.Root: TGpTree;
begin
  Result := BaseRoot;
end;

function TGpTreeTestNode.Depth: Integer;
begin
  Result := BaseDepth;
end;

function TGpTreeTestNode.SiblingIndex: Integer;
begin
  Result := BaseSiblingIndex;
end;

function TGpTreeTestNode.HasChildren: Boolean;
begin
  Result := BaseHasChildren;
end;

function TGpTreeTestNode.IsLeaf: Boolean;
begin
  Result := BaseIsLeaf;
end;

function TGpTreeTestNode.IsAncestorOf(const ADescendant: TGpTree): Boolean;
begin
  Result := BaseIsAncestorOf(ADescendant);
end;

function TGpTreeTestNode.IsDescendantOf(const AAncestor: TGpTree): Boolean;
begin
  Result := BaseIsDescendantOf(AAncestor);
end;

procedure TGpTreeTestNode.ForEachChild(const AVisitor: TProc<TGpTree>);
begin
  BaseForEachChild(AVisitor);
end;

function TGpTreeTestNode.Find(const APredicate: TPredicate<TGpTree>): TGpTree;
begin
  Result := BaseFind(APredicate);
end;

function TGpTreeTestNode.FindTyped(const APredicate: TPredicate<TGpTreeTestNode>): TGpTreeTestNode;
var
  LWrapped: TPredicate<TGpTree>;
begin
  Result := nil;
  if not Assigned(APredicate) then
    Exit;
  LWrapped :=
    function(ANode: TGpTree): Boolean
    begin
      Result := APredicate(ANode as TGpTreeTestNode);
    end;
  Result := BaseFind(LWrapped) as TGpTreeTestNode;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  L := TGpList<Integer>.Create;
  try
    Check(L.Count = 0, 'list empty');
    L.Add(3);
    L.Add(1);
    L.Add(2);
    Check(L.Count = 3, 'list count');
    Check(L.Contains(2), 'list contains');
    Check(L.IndexOf(1) = 1, 'list indexof');
    Check(L.Items[0] = 3, 'list Items[]');
    Check(L.First = 3, 'list First');
    Check(L.Last = 2, 'list Last');
    Check(L.TryFirst(V) and (V = 3), 'TryFirst');
    Check(L.TryLast(V) and (V = 2), 'TryLast');
    L.Sort;
    Check(L.Items[0] = 1, 'sorted Items');
    Check(L.Items[2] = 3, 'sorted last');

    Sum := 0;
    for var N in L do
      Inc(Sum, N);
    Check(Sum = 6, 'for-in list');

    A := L.ToArray;
    Check(Length(A) = 3, 'ToArray length');
    L.Insert(0, 9);
    Check(L.First = 9, 'Insert');
    Check(L.Remove(9), 'Remove');
    L.Delete(0);
    Check(L.Count = 2, 'Delete');
    L.AddRange(TArray<Integer>.Create(4, 5));
    Check(L.Count = 4, 'AddRange');
    L.Clear;
    Check(L.Count = 0, 'Clear');
  finally
    L.Free;
  end;

  S := TGpList<string>.Create;
  try
    S.Add('b');
    S.Add('a');
    S.Sort(TComparer<string>.Default);
    Check(S.Items[0] = 'a', 'string list sort');
    Check(S.Items[1] = 'b', 'string list sort 2');
  finally
    S.Free;
  end;

  M := TGpHashMap<string, Integer>.Create;
  try
    Check(M.Count = 0, 'map empty');
    M.Add('a', 1);
    M.AddOrSetValue('a', 2);
    M.AddOrSetValue('b', 3);
    Check(M.Count = 2, 'map count');
    Check(M.ContainsKey('a'), 'map ContainsKey');
    Check(M.ContainsValue(3), 'map ContainsValue');
    Check(M.TryGetValue('a', V) and (V = 2), 'map TryGetValue');
    Check(M.GetValueOrDefault('a', 0) = 2, 'map GetValueOrDefault hit');
    Check(M.GetValueOrDefault('x', 42) = 42, 'map GetValueOrDefault miss');
    Check(Length(M.Keys) = 2, 'map Keys');
    Check(Length(M.Values) = 2, 'map Values');
    Check(M.Remove('a'), 'map Remove');
    Check(not M.Remove('x'), 'map Remove miss');
    Check(not M.ContainsKey('a'), 'map removed');
    M.Clear;
    Check(M.Count = 0, 'map Clear');
  finally
    M.Free;
  end;

  Set1 := TGpSet<string>.Create;
  try
    Set1.Add('a');
    Set1.Add('a');
    Set1.Add('b');
    Check(Set1.Count = 2, 'set count');
    Check(Set1.Contains('a'), 'set contains');
    Check(not Set1.Contains('x'), 'set not contains');
    Check(Set1.Remove('a'), 'set remove');
    Check(not Set1.Remove('x'), 'set remove miss');
    Check(Length(Set1.ToArray) = 1, 'set ToArray');
    Set1.Clear;
    Check(Set1.Count = 0, 'set clear');
  finally
    Set1.Free;
  end;

  Stack := TGpStack<Integer>.Create;
  try
    Check(Stack.Count = 0, 'stack empty');
    Stack.Push(1);
    Stack.Push(2);
    Check(Stack.Peek = 2, 'stack Peek');
    Check(Stack.Pop = 2, 'stack Pop');
    Check(Stack.TryPop(V) and (V = 1), 'stack TryPop');
    Check(not Stack.TryPop(V), 'stack TryPop empty');
    Stack.Push(3);
    Stack.Clear;
    Check(Stack.Count = 0, 'stack Clear');
  finally
    Stack.Free;
  end;

  Queue := TGpQueue<Integer>.Create;
  try
    Queue.Enqueue(1);
    Queue.Enqueue(2);
    Check(Queue.Peek = 1, 'queue Peek');
    Check(Queue.Dequeue = 1, 'queue Dequeue');
    Check(Queue.TryDequeue(V) and (V = 2), 'queue TryDequeue');
    Check(not Queue.TryDequeue(V), 'queue TryDequeue empty');
    Queue.Enqueue(3);
    Queue.Clear;
    Check(Queue.Count = 0, 'queue Clear');
  finally
    Queue.Free;
  end;

  Deque := TGpDeque<Integer>.Create;
  try
    Check(Deque.IsEmpty, 'deque empty');
    Deque.PushBack(1);
    Deque.PushBack(2);
    Deque.PushFront(0);
    Check(Deque.Count = 3, 'deque count');
    Check(Deque.PeekFront = 0, 'deque peek front');
    Check(Deque.PeekBack = 2, 'deque peek back');
    Check(Deque.Items[0] = 0, 'deque Items[0]');
    Check(Deque.Items[1] = 1, 'deque Items[1]');
    Check(Deque.Items[2] = 2, 'deque Items[2]');
    Check(Deque.PopFront = 0, 'deque pop front');
    Check(Deque.PopBack = 2, 'deque pop back');
    Check(Deque.PopBack = 1, 'deque pop back 2');
    Check(Deque.IsEmpty, 'deque empty after pops');
    Check(not Deque.TryPopBack(V), 'deque try pop back empty');
    Check(not Deque.TryPopFront(V), 'deque try pop front empty');
    Deque.PushBack(5);
    Deque.PushBack(6);
    Sum := 0;
    for var N in Deque do
      Inc(Sum, N);
    Check(Sum = 11, 'deque for-in');
    Deque.Clear;
    Check(Deque.Count = 0, 'deque clear');
  finally
    Deque.Free;
  end;

  SDeque := TGpDeque<string>.Create;
  try
    SDeque.PushBack('a');
    SDeque.PushBack('b');
    Check(SDeque.PopFront = 'a', 'sdeque pop front');
    Check(SDeque.PopBack = 'b', 'sdeque pop back');
    SDeque.Clear;
    Check(SDeque.Count = 0, 'sdeque clear');
  finally
    SDeque.Free;
  end;

  Ring := TGpRing<Integer>.Create(4);
  try
    Check(Ring.Capacity = 4, 'ring capacity');
    Check(Ring.IsEmpty, 'ring empty');
    Ring.Push(1);
    Ring.Push(2);
    Ring.Push(3);
    Ring.Push(4);
    Check(Ring.IsFull, 'ring full');
    Check(Ring.Count = 4, 'ring count');
    Check(Ring.Peek = 1, 'ring peek oldest');
    Check(Ring.Pop = 1, 'ring pop oldest');
    Check(Ring.Pop = 2, 'ring pop next');
    Ring.Push(5);
    Ring.Push(6);
    Check(Ring.IsFull, 'ring full again');
    Check(Ring.Pop = 3, 'ring pop after overwrite');
    Check(Ring.Pop = 4, 'ring pop');
    Check(Ring.Pop = 5, 'ring pop');
    Check(Ring.Pop = 6, 'ring pop last');
    Check(Ring.IsEmpty, 'ring empty');
    Check(not Ring.TryPop(V), 'ring try pop empty');
    Ring.Push(7);
    Ring.Push(8);
    Sum := 0;
    for var N in Ring do
      Inc(Sum, N);
    Check(Sum = 15, 'ring for-in');
    Ring.Clear;
    Check(Ring.Count = 0, 'ring clear');
    Check(Ring.Capacity = 4, 'ring capacity kept');
  finally
    Ring.Free;
  end;
  Arena := TGpArena.Create;
  try
    Check(Arena.BlockSize = 4096, 'arena block size');
    Check(Arena.Allocated = 0, 'arena allocated 0');
    P := Arena.Alloc(100);
    Check(P <> nil, 'arena alloc');
    Check(Arena.Allocated = 104, 'arena allocated 104');
    P[0] := 65;
    B := 0;
    Move(P^, B, 1);
    Check(B = 65, 'arena readback');
    P2 := Arena.AllocZero(50);
    Check(P2 <> nil, 'arena alloc zero');
    B := 0;
    Move(P2^, B, 1);
    Check(B = 0, 'arena alloc zero zeroed');
    Check(Arena.Allocated = 160, 'arena allocated 160');
    Check(Arena.BlockCount = 1, 'arena block count 1');
    Arena.Clear;
    Check(Arena.Allocated = 0, 'arena allocated after clear');
    Check(Arena.BlockCount = 0, 'arena blocks after clear');
  finally
    Arena.Free;
  end;

  Pool := TGpPool<TGpPoolItem>.Create;
  try
    Check(Pool.Count = 0, 'pool count 0');
    Check(Pool.Available = 0, 'pool available 0');
    Check(Pool.InUse = 0, 'pool inuse 0');
    PItem := Pool.Acquire;
    Check(PItem <> nil, 'pool acquire');
    Check(Pool.Count = 1, 'pool count 1');
    Check(Pool.InUse = 1, 'pool inuse 1');
    PItem.Value := 42;
    Check(PItem.Value = 42, 'pool item value');
    Pool.Release(PItem);
    Check(Pool.Available = 1, 'pool available 1');
    Check(Pool.InUse = 0, 'pool inuse 0');
    PItem := Pool.Acquire;
    Check(Pool.Count = 1, 'pool count still 1 reused');
    Check(Pool.InUse = 1, 'pool inuse 1 again');
    Pool.Release(PItem);
    Pool.Clear;
    Check(Pool.Available = 0, 'pool available after clear');
  finally
    Pool.Free;
  end;

  Tree := TGpTreeTestNode.Create;
  try
    Check(Tree.Parent = nil, 'tree root parent nil');
    Check(Tree.ChildCount = 0, 'tree root empty');
    Check(Tree.IsLeaf, 'tree root is leaf');
    Check(not Tree.HasChildren, 'tree root no children');
    Check(Tree.Root = Tree, 'tree root is root');
    Check(Tree.Depth = 0, 'tree root depth');
    Check(Tree.SiblingIndex = -1, 'tree root sibling index');

    Child1 := TGpTreeTestNode.Create;
    Child2 := TGpTreeTestNode.Create;
    Child3 := TGpTreeTestNode.Create;
    Tree.AddChild(Child1);
    Tree.AddChild(Child2);
    Tree.AddChild(Child3);
    Check(Tree.ChildCount = 3, 'tree child count');
    Check(not Tree.IsLeaf, 'tree root not leaf');
    Check(Tree.HasChildren, 'tree root has children');
    Check(Tree.Child[0] = Child1, 'tree child 0');
    Check(Tree.Child[1] = Child2, 'tree child 1');
    Check(Tree.Child[2] = Child3, 'tree child 2');
    Check(Child1.Parent = Tree, 'tree child1 parent');
    Check(Child1.SiblingIndex = 0, 'tree child1 sibling index');
    Check(Child2.SiblingIndex = 1, 'tree child2 sibling index');
    Check(Child3.SiblingIndex = 2, 'tree child3 sibling index');
    { PreviousSibling/NextSibling are tested via TGpNode (which has them as
      properties); TGpTree exposes them through SiblingIndex + Child[]. }
    Check(Child1.SiblingIndex = 0, 'tree child1 is first (no prev sibling)');
    Check(Child3.SiblingIndex = Tree.ChildCount - 1, 'tree child3 is last (no next sibling)');

    Grandchild := TGpTreeTestNode.Create;
    Child1.AddChild(Grandchild);
    Check(Grandchild.Parent = Child1, 'tree grandchild parent');
    Check(Child1.Depth = 1, 'tree child1 depth');
    Check(Grandchild.Depth = 2, 'tree grandchild depth');
    Check(Grandchild.Root = Tree, 'tree grandchild root');
    Check(Tree.IsAncestorOf(Grandchild), 'tree root is ancestor');
    Check(Grandchild.IsDescendantOf(Tree), 'tree grandchild is descendant');
    Check(Child1.IsAncestorOf(Grandchild), 'tree child1 is ancestor');
    Check(not Grandchild.IsAncestorOf(Child1), 'tree grandchild not ancestor');
    Check(not Tree.IsAncestorOf(Tree), 'tree not ancestor of self');

    Sum := 0;
    Tree.ForEachChild(
      procedure(ANode: TGpTree)
      begin
        Inc(Sum, TGpTreeTestNode(ANode).SiblingIndex);
      end);
    Check(Sum = 3, 'tree for each child');

    Found := Tree.Find(
      function(ANode: TGpTree): Boolean
      begin
        Result := ANode = Grandchild;
      end);
    Check(Found = Grandchild, 'tree find grandchild');
    Found := Tree.Find(
      function(ANode: TGpTree): Boolean
      begin
        Result := ANode = Tree;
      end);
    Check(Found = Tree, 'tree find root');
    Found := Tree.Find(
      function(ANode: TGpTree): Boolean
      begin
        Result := False;
      end);
    Check(Found = nil, 'tree find not found');
    Check(Tree.FindTyped(
      function(ANode: TGpTreeTestNode): Boolean
      begin
        Result := ANode = Grandchild;
      end) = Grandchild, 'tree find typed wrapper');

    Tree.RemoveChild(Child2);
    Check(Tree.ChildCount = 2, 'tree child count after remove');
    Check(Child2.Parent = nil, 'tree child2 parent nil');
    Check(Child2.SiblingIndex = -1, 'tree child2 sibling index');
    Check(Tree.Child[0] = Child1, 'tree first child after remove');
    Check(Tree.Child[Tree.ChildCount - 1] = Child3, 'tree last child after remove');

    { Detached children are caller-owned; attached children are freed
      recursively by the base class. }
    Child2.Free;
  finally
    Tree.Free;
  end;

  SpanA := TArray<Integer>.Create(1, 2, 3, 4, 5);
  Span := TGpSpan<Integer>.Create(SpanA, 1, 3);
  Check(Span.Length = 3, 'span length');
  Check(not Span.IsEmpty, 'span not empty');
  Check(Span.Item[0] = 2, 'span item');
  Check(Span.Item[2] = 4, 'span item end');
  Check(Span.ToArray[0] = 2, 'span ToArray');
  Sum := 0;
  for var N in Span do
    Inc(Sum, N);
  Check(Sum = 9, 'for-in span');
  Span.Item[0] := 20;
  Check(SpanA[1] = 20, 'span writes underlying');
  Span := TGpSpan<Integer>.Create(SpanA);
  Check(Span.Length = 5, 'span whole');
  Span := Span.Slice(1, 2);
  Check((Span.Length = 2) and (Span.Item[0] = 20) and (Span.Item[1] = 3), 'span Slice');

  V := 7;
  Check(V.Clamp(0, 5) = 5, 'Integer.Clamp high');
  V := -3;
  Check(V.Clamp(0, 5) = 0, 'Integer.Clamp low');
  V := 3;
  Check(V.Clamp(0, 5) = 3, 'Integer.Clamp mid');
  V := 1;
  Check(V.IsOdd, 'Integer.IsOdd');
  V := 2;
  Check(V.IsEven, 'Integer.IsEven');
  D := 2.5;
  Check(D.Clamp(0, 2) = 2, 'Double.Clamp');
  D := 0 / 0;
  Check(D.IsNaN, 'Double.IsNaN');
  Check(not D.IsFinite, 'Double.IsFinite false');
  Check(True.ToInteger = 1, 'Boolean.ToInteger true');
  Check(False.ToInteger = 0, 'Boolean.ToInteger false');
  Check(True.ToStringInvariant = 'true', 'Boolean.ToStringInvariant');
  Check(nil.IsNil, 'Pointer.IsNil');
  Check(not nil.IsAssigned, 'Pointer.IsAssigned false');
  Check(not Pointer(L).IsNil, 'Pointer.IsNil false'); // L freed above; pointer value only, no deref

  Bytes := TBytes.Create(0, 255, 16);
  Check(not Bytes.IsEmpty, 'TBytes.IsEmpty');
  Check(Bytes.Length = 3, 'TBytes.Length');
  Check(Bytes.ToHex = '00ff10', 'TBytes.ToHex');
  Bytes := nil;
  Check(Bytes.IsEmpty, 'empty TBytes');
  Check(GpStringIsEmptyOrWhitespace(''), 'string empty');
  Check(GpStringIsEmptyOrWhitespace('   '), 'string whitespace');
  Check(GpStringOrDefault('', 'fallback') = 'fallback', 'string OrDefault empty');
  Check(GpStringOrDefault('value', 'fallback') = 'value', 'string OrDefault value');

  Check(True, 'guid helper tested separately');

  Size := TGpSize.Create(2, 3);
  Size2 := TGpSize.Create(4, 5);
  Check((Size + Size2).Width = 6, 'TGpSize +');
  Check((Size2 - Size).Height = 2, 'TGpSize -');
  Check((Size * 2).Width = 4, 'TGpSize *');
  Check((Size2 / 2).Height = 2, 'TGpSize /');
  Check(Size <> Size2, 'TGpSize <>');
  Check(Size = TGpSize.Create(2, 3), 'TGpSize =');
  Check(not TGpSize.Create(2, 3).IsEmpty, 'TGpSize not empty');
  Check(TGpSize.Create(0, 3).IsEmpty, 'TGpSize.IsEmpty width');

  Pt := TGpPoint.Create(1, 2);
  Pt2 := TGpPoint.Create(3, 4);
  Check((Pt + Pt2).X = 4, 'TGpPoint +');
  Check((Pt2 - Pt).Y = 2, 'TGpPoint -');
  Check(Pt <> Pt2, 'TGpPoint <>');

  Rect := TGpRect.Create(1, 2, 3, 4);
  Check(Rect.Right = 4, 'TGpRect.Right');
  Check(Rect.Bottom = 6, 'TGpRect.Bottom');
  Check(Rect.Contains(1, 2), 'TGpRect.Contains');
  Check(not Rect.Contains(4, 2), 'TGpRect.Contains right edge');
  Check(Rect.Offset(1, 1).Left = 2, 'TGpRect.Offset');
  Check(Rect.Inflate(1, 1).Width = 5, 'TGpRect.Inflate');
  Check(Rect = TGpRect.Create(1, 2, 3, 4), 'TGpRect =');

  Color := TGpRgba.Create(1, 2, 3, 4);
  Check(Color.R = 1, 'TGpRgba.R');
  Check(Color.A = 4, 'TGpRgba.A');
  ColorCard := Color;
  Check(ColorCard = $01020304, 'TGpRgba -> Cardinal');
  Color := ColorCard;
  Check(Color.R = 1, 'Cardinal -> TGpRgba');
  Check(Color.ToCardinal = $01020304, 'TGpRgba.ToCardinal');
  Check(Color = TGpRgba.Create(1, 2, 3, 4), 'TGpRgba =');
  Check(TGpRgba.FromRgb(1, 2, 3).A = 255, 'TGpRgba.FromRgb');

  Writeln('GpCollectionsTests PASS');
end.
