{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDom25dTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function HasFlag(AValue, AFlag: Integer): Boolean; inline;
begin
  Result := (AValue and AFlag) <> 0;
end;

procedure TestNodeCore(Doc: TGpDocument);
var
  Root, A, B, TextNode, Detached, ClonedRoot, ClonedA: TGpNode;
  RootEl, AEl, BEl, DetachedEl: TGpElement;
  DetachedText: TGpText;
begin
  RootEl := Doc.CreateElement('div');
  Root := RootEl;
  RootEl.SetAttribute('id', 'root');
  RootEl.SetAttribute('class', 'x y');
  RootEl.SetAttribute('data-k', 'v');
  try
    AEl := Doc.CreateElement('span');
    AEl.SetAttribute('id', 'a');
    A := AEl;
    BEl := Doc.CreateElement('span');
    BEl.SetAttribute('id', 'b');
    B := BEl;
    TextNode := Doc.CreateTextNode('middle');
    Root.AppendChild(A);
    Root.AppendChild(TextNode);
    Root.AppendChild(B);

    Check(Root.OwnerDocument = Doc, 'ownerDocument attached root');
    Check(A.OwnerDocument = Doc, 'ownerDocument attached child');
    Check(TextNode.OwnerDocument = Doc, 'ownerDocument text');
    Check(Doc.OwnerDocument = nil, 'ownerDocument document');

    DetachedEl := Doc.CreateElement('i');
    Check(DetachedEl.OwnerDocument = Doc, 'ownerDocument detached created by document');
    DetachedEl.Free;
    DetachedText := Doc.CreateTextNode('x');
    Check(DetachedText.OwnerDocument = Doc, 'ownerDocument detached text created by document');
    DetachedText.Free;

    Detached := TGpText.Create('standalone');
    Check(Detached.OwnerDocument = nil, 'ownerDocument standalone');
    Root.AppendChild(Detached);
    Check(Detached.OwnerDocument = Doc, 'ownerDocument adopted standalone');
    Root.RemoveChild(Detached); // returns detached; caller-owned
    Detached.Free;

    Check(Root.FirstChild = A, 'firstChild');
    Check(Root.LastChild = B, 'lastChild');
    Check(A.PreviousSibling = nil, 'previousSibling first');
    Check(A.NextSibling = TextNode, 'nextSibling');
    Check(TextNode.PreviousSibling = A, 'previousSibling');
    Check(TextNode.NextSibling = B, 'nextSibling');
    Check(B.PreviousSibling = TextNode, 'previousSibling before B');
    Check(B.NextSibling = nil, 'nextSibling last');
    Check(A.Parent = Root, 'parent');
    Check(A.ParentElement = RootEl, 'parentElement element');
    Check(TextNode.ParentElement = RootEl, 'parentElement text');
    Check(Root.ParentElement = nil, 'parentElement root');

    Check(Root.Contains(Root), 'contains self');
    Check(Root.Contains(A), 'contains child');
    Check(Root.Contains(TextNode), 'contains text');
    Check(not A.Contains(Root), 'not contains ancestor');
    Check(not Root.Contains(nil), 'contains nil');
    Detached := Doc.CreateElement('x');
    Check(not Root.Contains(Detached), 'contains disconnected');
    Check(HasFlag(Root.CompareDocumentPosition(Detached), GP_DOCUMENT_POSITION_DISCONNECTED), 'compare disconnected');
    Detached.Free;

    Check(A.CompareDocumentPosition(A) = 0, 'compare same');
    Check(HasFlag(A.CompareDocumentPosition(B), GP_DOCUMENT_POSITION_FOLLOWING), 'compare following');
    Check(HasFlag(B.CompareDocumentPosition(A), GP_DOCUMENT_POSITION_PRECEDING), 'compare preceding');
    Check(HasFlag(A.CompareDocumentPosition(Root), GP_DOCUMENT_POSITION_CONTAINS), 'compare contains');
    Check(HasFlag(A.CompareDocumentPosition(Root), GP_DOCUMENT_POSITION_PRECEDING), 'compare contains preceding');
    Check(HasFlag(Root.CompareDocumentPosition(A), GP_DOCUMENT_POSITION_CONTAINED_BY), 'compare contained by');
    Check(HasFlag(Root.CompareDocumentPosition(A), GP_DOCUMENT_POSITION_FOLLOWING), 'compare contained following');
    Check(HasFlag(A.CompareDocumentPosition(TextNode), GP_DOCUMENT_POSITION_FOLLOWING), 'compare child following');
    Check(HasFlag(TextNode.CompareDocumentPosition(A), GP_DOCUMENT_POSITION_PRECEDING), 'compare child preceding');

    ClonedRoot := Root.Clone(True);
    try
      Check(ClonedRoot.IsEqualNode(Root), 'isEqualNode clone');
      Check(Root.IsEqualNode(ClonedRoot), 'isEqualNode symmetric');
      Check(Root.IsSameNode(ClonedRoot) = False, 'isSameNode clone');
      Check(Root.IsSameNode(Root), 'isSameNode self');
      Check(not Root.IsEqualNode(nil), 'isEqualNode nil');
      Check(not Root.IsEqualNode(A), 'isEqualNode different');
      ClonedA := ClonedRoot.ChildNodes.Item(0); // child list may shift only if caller mutated; currently first is A
      if ClonedA.Kind = gpNodeElement then
      begin
        TGpElement(ClonedA).SetAttribute('id', 'changed');
        Check(not Root.IsEqualNode(ClonedRoot), 'isEqualNode attr change: ' + Root.InnerHTML + ' vs ' + ClonedRoot.InnerHTML);
        TGpElement(ClonedA).SetAttribute('id', 'a');
      end;
    finally
      ClonedRoot.Free;
    end;

    // Attribute order is irrelevant for element equality.
    DetachedEl := Doc.CreateElement('div');
    DetachedEl.SetAttribute('a', '1');
    DetachedEl.SetAttribute('b', '2');
    Detached := Doc.CreateElement('div');
    TGpElement(Detached).SetAttribute('b', '2');
    TGpElement(Detached).SetAttribute('a', '1');
    Check(DetachedEl.IsEqualNode(Detached), 'isEqualNode attribute order');
    Detached.Free;
    DetachedEl.Free;

    DetachedEl := TGpElement.Create('x');
    Detached := Doc.CreateElement('y');
    DetachedEl.AppendChild(Detached); // ownerless destination keeps existing ownerDocument
    Check(Detached.OwnerDocument = Doc, 'ownerDocument preserved in ownerless detached tree');
    DetachedEl.Free; // Clear frees appended child
    Detached := nil;
  finally
    Root.Free;
  end;
end;

procedure TestEqualNodeDetails;
var
  A, B: TGpElement;
begin
  A := TGpElement.Create('div');
  B := TGpElement.Create('div');
  try
    A.SetAttribute('x', '1');
    B.SetAttribute('x', '2');
    Check(not A.IsEqualNode(B), 'isEqualNode attr value');
    B.SetAttribute('x', '1');
    Check(A.IsEqualNode(B), 'isEqualNode attr value restored');
    B.SetAttribute('y', '1');
    Check(not A.IsEqualNode(B), 'isEqualNode attr count');
    B.RemoveAttribute('y');
    Check(A.IsEqualNode(B), 'isEqualNode attr count restored');
    A.AppendChild(TGpText.Create('x'));
    Check(not A.IsEqualNode(B), 'isEqualNode child count');
    B.AppendChild(TGpText.Create('x'));
    Check(A.IsEqualNode(B), 'isEqualNode child data');
    TGpText(A.FirstChild).Data := 'y';
    Check(not A.IsEqualNode(B), 'isEqualNode child changed');
  finally
    A.Free;
    B.Free;
  end;
end;

procedure TestNormalizeExact;
var
  Root, Child: TGpElement;
  C: TGpNode;
begin
  Root := TGpElement.Create('div');
  Child := TGpElement.Create('span');
  try
    Root.AppendChild(TGpText.Create('a'));
    Root.AppendChild(TGpText.Create(''));
    Root.AppendChild(TGpText.Create('b'));
    Root.AppendChild(TGpComment.Create('x'));
    Root.AppendChild(TGpText.Create('c'));
    Root.AppendChild(TGpText.Create('d'));
    Root.AppendChild(TGpText.Create(''));
    Root.AppendChild(TGpText.Create('e'));
    Child.AppendChild(TGpText.Create('x'));
    Child.AppendChild(TGpText.Create(''));
    Child.AppendChild(TGpText.Create('y'));
    Root.AppendChild(Child);

    Root.Normalize;

    Check(Root.ChildCount = 4, 'normalize exact child count');
    Check(Root.Child[0].Kind = gpNodeText, 'normalize first text');
    Check(Root.Child[0].Data = 'ab', 'normalize merge a/b');
    Check(Root.Child[1].Kind = gpNodeComment, 'normalize comment boundary');
    Check(Root.Child[2].Kind = gpNodeText, 'normalize second text');
    Check(Root.Child[2].Data = 'cde', 'normalize merge c/d/e');
    Check(Root.Child[3] = Child, 'normalize child element');
    Check(Child.ChildCount = 1, 'normalize recursive count');
    Check(Child.Child[0].Data = 'xy', 'normalize recursive merge');
    for C in Root do
      if C.Kind = gpNodeText then
        Check(C.Data <> '', 'normalize no empty root text');
  finally
    Root.Free;
  end;
end;

function BuildTraversalTree: TGpElement;
var
  Span, B: TGpElement;
begin
  Result := TGpElement.Create('div');
  Result.SetAttribute('id', 'root');
  Span := TGpElement.Create('span');
  Span.SetAttribute('id', 'span');
  Span.AppendChild(TGpText.Create('s'));
  B := TGpElement.Create('b');
  B.SetAttribute('id', 'b');
  B.AppendChild(TGpText.Create('x'));
  Result.AppendChild(Span);
  Result.AppendChild(B);
  Result.AppendChild(TGpComment.Create('c'));
  Result.AppendChild(TGpText.Create('tail'));
end;

procedure TestNodeIterator;
var
  Root: TGpElement;
  It: TGpNodeIterator;
  N: TGpNode;
  Names: TStringList;
  SeenSpanChild, SawSpan: Boolean;
begin
  Root := BuildTraversalTree;
  Names := TStringList.Create;
  try
    It := TGpNodeIterator.Create(Root, GP_SHOW_ALL);
    try
      Check(It.Root = Root, 'NodeIterator root');
      Check(It.WhatToShow = GP_SHOW_ALL, 'NodeIterator whatToShow');
      Check(It.ReferenceNode = Root, 'NodeIterator initial reference');
      Check(It.PointerBeforeReferenceNode, 'NodeIterator initial pointer');
      N := It.NextNode;
      Check(N = Root, 'NodeIterator first root');
      Check(It.ReferenceNode = Root, 'NodeIterator reference after root');
      Check(not It.PointerBeforeReferenceNode, 'NodeIterator pointer after root');
      Check(It.PreviousNode = Root, 'NodeIterator previous returns current');
      Check(It.NextNode = Root, 'NodeIterator next after previous current');
      N := It.NextNode;
      while N <> nil do
      begin
        Names.Add(N.Name + ':' + N.Data + ':' + IntToStr(Ord(N.Kind)));
        N := It.NextNode;
      end;
    finally
      It.Free;
    end;
    Check(Names.Text.Contains('span'), 'NodeIterator span');
    Check(Names.Text.Contains('x'), 'NodeIterator text');
    Check(Names.Text.Contains('c'), 'NodeIterator comment data');
  finally
    Names.Free;
    Root.Free;
  end;

  Root := BuildTraversalTree;
  try
    It := TGpNodeIterator.Create(Root, GP_SHOW_TEXT);
    try
      N := It.NextNode;
      Check((N <> nil) and (N.Kind = gpNodeText), 'NodeIterator text first');
      N := It.NextNode;
      Check((N <> nil) and (N.Kind = gpNodeText), 'NodeIterator text second');
    finally
      It.Free;
    end;

    It := TGpNodeIterator.Create(Root, GP_SHOW_ALL, function(ANode: TGpNode): Integer
      begin
        if ANode.Name = 'span' then
          Result := GP_FILTER_SKIP
        else
          Result := GP_FILTER_ACCEPT;
      end);
    try
      SeenSpanChild := False;
      SawSpan := False;
      N := It.NextNode;
      while N <> nil do
      begin
        if N.Data = 's' then
          SeenSpanChild := True;
        if N.Name = 'span' then
          SawSpan := True;
        N := It.NextNode;
      end;
      Check(SeenSpanChild, 'NodeIterator skip still visits children');
      Check(not SawSpan, 'NodeIterator skip filters span');
      Check(SeenSpanChild, 'NodeIterator span child scan');
    finally
      It.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestTreeWalker;
var
  Root: TGpElement;
  W: TGpTreeWalker;
  N: TGpNode;
  SawSpanChild, SawBChild: Boolean;
begin
  Root := BuildTraversalTree;
  try
    W := TGpTreeWalker.Create(Root, GP_SHOW_ELEMENT);
    try
      Check(W.Root = Root, 'TreeWalker root');
      Check(W.CurrentNode = Root, 'TreeWalker current');
      Check(W.WhatToShow = GP_SHOW_ELEMENT, 'TreeWalker whatToShow');
      N := W.NextNode;
      Check((N <> nil) and (N.Name = 'span'), 'TreeWalker NextNode first span');
      N := W.NextNode;
      Check((N <> nil) and (N.Name = 'b'), 'TreeWalker NextNode b');
      W.CurrentNode := Root;
      N := W.FirstChild;
      Check((N <> nil) and (N.Name = 'span'), 'TreeWalker FirstChild');
      W.CurrentNode := Root;
      N := W.LastChild;
      Check((N <> nil) and (N.Name = 'b'), 'TreeWalker LastChild');
      W.CurrentNode := Root.Child[0];
      N := W.NextSibling;
      Check((N <> nil) and (N.Name = 'b'), 'TreeWalker NextSibling');
      N := W.PreviousSibling;
      Check((N <> nil) and (N.Name = 'span'), 'TreeWalker PreviousSibling');
      W.CurrentNode := Root.Child[1];
      N := W.PreviousNode;
      Check((N <> nil) and (N.Name = 'span'), 'TreeWalker PreviousNode');
      W.CurrentNode := Root;
      Check(W.ParentNode = nil, 'TreeWalker ParentNode root');
      W.CurrentNode := Root.Child[0].FirstChild; // text s; current can be any node
      Check(W.ParentNode = Root.Child[0], 'TreeWalker ParentNode from text');
    finally
      W.Free;
    end;

    W := TGpTreeWalker.Create(Root, GP_SHOW_ALL, function(ANode: TGpNode): Integer
      begin
        if ANode.Name = 'span' then
          Result := GP_FILTER_REJECT
        else
          Result := GP_FILTER_ACCEPT;
      end);
    try
      SawSpanChild := False;
      SawBChild := False;
      N := W.NextNode;
      while N <> nil do
      begin
        if N.Data = 's' then SawSpanChild := True;
        if N.Data = 'x' then SawBChild := True;
        N := W.NextNode;
      end;
      Check(not SawSpanChild, 'TreeWalker reject prunes span child');
      Check(SawBChild, 'TreeWalker reject does not prune b');
      Check(W.CurrentNode <> nil, 'TreeWalker current after scan');
    finally
      W.Free;
    end;

    W := TGpTreeWalker.Create(Root, GP_SHOW_ALL, function(ANode: TGpNode): Integer
      begin
        if ANode.Name = 'span' then
          Result := GP_FILTER_SKIP
        else
          Result := GP_FILTER_ACCEPT;
      end);
    try
      SawSpanChild := False;
      N := W.NextNode;
      while N <> nil do
      begin
        if N.Data = 's' then SawSpanChild := True;
        N := W.NextNode;
      end;
      Check(SawSpanChild, 'TreeWalker skip does not prune');
    finally
      W.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestRangeSingleText;
var
  Root: TGpElement;
  TextNode: TGpNode;
  R: TGpRange;
  Frag: TGpDocumentFragment;
  Cloned: TGpRange;
begin
  Root := TGpElement.Create('div');
  TextNode := TGpText.Create('Hello world');
  Root.AppendChild(TextNode);
  try
    R := TGpRange.Create(Root);
    try
      Check(R.StartContainer = Root, 'Range initial start');
      Check(R.EndContainer = Root, 'Range initial end');
      Check(R.StartOffset = 0, 'Range initial start offset');
      Check(R.EndOffset = 0, 'Range initial end offset');
      Check(R.Collapsed, 'Range initial collapsed');
      Check(R.CommonAncestorContainer = Root, 'Range common ancestor initial');

      R.SetStart(TextNode, 1);
      R.SetEnd(TextNode, 5);
      Check(R.StartContainer = TextNode, 'Range start container');
      Check(R.StartOffset = 1, 'Range start offset');
      Check(R.EndContainer = TextNode, 'Range end container');
      Check(R.EndOffset = 5, 'Range end offset');
      Check(not R.Collapsed, 'Range not collapsed');
      Check(R.CommonAncestorContainer = TextNode, 'Range common ancestor text');
      Check(R.ToString = 'ello', 'Range ToString: ' + R.ToString);
      Check(R.IsPointInRange(TextNode, 3), 'Range IsPointInRange inside');
      Check(not R.IsPointInRange(TextNode, 8), 'Range IsPointInRange outside');
      Check(R.ComparePoint(TextNode, 0) = -1, 'Range ComparePoint before');
      Check(R.ComparePoint(TextNode, 3) = 0, 'Range ComparePoint inside');
      Check(R.ComparePoint(TextNode, 8) = 1, 'Range ComparePoint after');
      Check(R.IntersectsNode(TextNode), 'Range IntersectsNode self');
      Check(R.IntersectsNode(Root), 'Range IntersectsNode ancestor'); // N range inside Root; Root overlaps

      Frag := R.CloneContents;
      try
        Check(Frag.TextContent = 'ello', 'Range CloneContents text');
        Check(Frag.ChildCount = 1, 'Range CloneContents child count');
        Check(TextNode.Data = 'Hello world', 'Range CloneContents non-mutating');
      finally
        Frag.Free;
      end;

      Cloned := R.CloneRange;
      try
        Check(Cloned.StartContainer = R.StartContainer, 'Range CloneRange start container');
        Check(Cloned.StartOffset = R.StartOffset, 'Range CloneRange start offset');
        Check(Cloned.EndOffset = R.EndOffset, 'Range CloneRange end offset');
        Check(Cloned.ToString = R.ToString, 'Range CloneRange content');
      finally
        Cloned.Free;
      end;

      R.Collapse(True);
      Check(R.Collapsed, 'Range Collapse start collapsed');
      Check(R.StartOffset = 1, 'Range Collapse start offset');
      Check(R.EndOffset = 1, 'Range Collapse start end offset');
      R.SetStart(TextNode, 1);
      R.SetEnd(TextNode, 5);
      R.Collapse(False);
      Check(R.StartOffset = 5, 'Range Collapse end start');
      Check(R.EndOffset = 5, 'Range Collapse end end');
    finally
      R.Free;
    end;

    R := TGpRange.Create(Root);
    try
      R.SetStart(TextNode, 1);
      R.SetEnd(TextNode, 5);
      Frag := R.ExtractContents;
      try
        Check(Frag.TextContent = 'ello', 'Range ExtractContents returned');
      finally
        Frag.Free;
      end;
      Check(TextNode.Data = 'H world', 'Range ExtractContents original');
      Check(R.Collapsed, 'Range ExtractContents collapsed');
      Check(R.StartContainer = TextNode, 'Range ExtractContents collapsed container');
      Check(R.StartOffset = 1, 'Range ExtractContents collapsed offset');
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;

  Root := TGpElement.Create('div');
  TextNode := TGpText.Create('Hello world');
  Root.AppendChild(TextNode);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(TextNode, 1);
      R.SetEnd(TextNode, 5);
      R.DeleteContents;
      Check(TextNode.Data = 'H world', 'Range DeleteContents');
      Check(R.Collapsed, 'Range DeleteContents collapsed');
      Check(R.StartOffset = 1, 'Range DeleteContents offset');
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestRangeNodesAndSelection;
var
  Root, Span, Bold: TGpElement;
  FirstText, LastText: TGpNode;
  R: TGpRange;
  Frag: TGpDocumentFragment;
  ClonedSpan: TGpNode;
begin
  Root := TGpElement.Create('div');
  FirstText := TGpText.Create('one');
  Span := TGpElement.Create('span');
  Span.AppendChild(TGpText.Create('two'));
  LastText := TGpText.Create('three');
  Root.AppendChild(FirstText);
  Root.AppendChild(Span);
  Root.AppendChild(LastText);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(FirstText, 1);
      R.SetEnd(LastText, 2);
      Check(R.CommonAncestorContainer = Root, 'Range common ancestor');
      Frag := R.CloneContents;
      try
        Check(Frag.InnerHTML = 'ne<span>two</span>th', 'Range CloneContents cross nodes: ' + Frag.InnerHTML);
        Check(Root.InnerHTML = 'one<span>two</span>three', 'Range CloneContents cross nodes non-mutating');
      finally
        Frag.Free;
      end;
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;

  Root := TGpElement.Create('div');
  FirstText := TGpText.Create('one');
  Span := TGpElement.Create('span');
  Span.AppendChild(TGpText.Create('two'));
  LastText := TGpText.Create('three');
  Root.AppendChild(FirstText);
  Root.AppendChild(Span);
  Root.AppendChild(LastText);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(FirstText, 1);
      R.SetEnd(LastText, 2);
      Frag := R.ExtractContents;
      try
        Check(Frag.InnerHTML = 'ne<span>two</span>th', 'Range ExtractContents cross nodes returned: ' + Frag.InnerHTML);
      finally
        Frag.Free;
      end;
      // Original: one<span>two</span>three. Remove 'ne', keep 'o'; remove span; remove 'th', keep 'ree'.
      Check(Root.InnerHTML = 'oree', 'Range ExtractContents cross nodes original: ' + Root.InnerHTML);
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;

  Root := TGpElement.Create('div');
  Span := TGpElement.Create('span');
  Span.SetAttribute('id', 's');
  Span.AppendChild(TGpText.Create('inside'));
  Root.AppendChild(Span);
  try
    R := TGpRange.Create(Root);
    try
      R.SelectNode(Span);
      Check(R.StartContainer = Root, 'Range SelectNode start container');
      Check(R.StartOffset = 0, 'Range SelectNode start offset');
      Check(R.EndContainer = Root, 'Range SelectNode end container');
      Check(R.EndOffset = 1, 'Range SelectNode end offset');
      Frag := R.CloneContents;
      try
        Check(Frag.InnerHTML = '<span id="s">inside</span>', 'Range SelectNode cloned');
        ClonedSpan := Frag.FirstChild;
        Check(ClonedSpan <> nil, 'Range SelectNode cloned child');
      finally
        Frag.Free;
      end;
      R.SelectNodeContents(Span);
      Check(R.StartContainer = Span, 'Range SelectNodeContents start');
      Check(R.StartOffset = 0, 'Range SelectNodeContents start offset');
      Check(R.EndContainer = Span, 'Range SelectNodeContents end');
      Check(R.EndOffset = 1, 'Range SelectNodeContents end offset');
      R.SetStartBefore(Span);
      Check(R.StartContainer = Root, 'Range SetStartBefore');
      Check(R.StartOffset = 0, 'Range SetStartBefore offset');
      R.SetEndAfter(Span);
      Check(R.EndContainer = Root, 'Range SetEndAfter');
      Check(R.EndOffset = 1, 'Range SetEndAfter offset');
      R.SetStartAfter(Span);
      Check(R.StartOffset = 1, 'Range SetStartAfter');
      R.SetEndBefore(Span);
      // SetEndBefore would order correction if end before start; test separately.
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestRangeNested;
var
  Root, P, Bold: TGpElement;
  FirstText, LastText: TGpNode;
  R: TGpRange;
  Frag: TGpDocumentFragment;
begin
  Root := TGpElement.Create('div');
  P := TGpElement.Create('p');
  FirstText := TGpText.Create('Hello ');
  Bold := TGpElement.Create('b');
  Bold.AppendChild(TGpText.Create('bold'));
  LastText := TGpText.Create(' tail');
  P.AppendChild(FirstText);
  P.AppendChild(Bold);
  P.AppendChild(LastText);
  Root.AppendChild(P);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(FirstText, 3);
      R.SetEnd(LastText, 4);
      Frag := R.CloneContents;
      try
        Check(Frag.InnerHTML = 'lo <b>bold</b> tai', 'Range nested clone: ' + Frag.InnerHTML);
      finally
        Frag.Free;
      end;
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestRangeBoundaryAndInsertion;
var
  Root, Bold, Wrapper: TGpElement;
  TextNode: TGpNode;
  R: TGpRange;
  Other: TGpRange;
  StartContents, EndContents: TGpRangePoint;
begin
  Root := TGpElement.Create('div');
  TextNode := TGpText.Create('Hello world');
  Root.AppendChild(TextNode);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(TextNode, 0);
      R.SetEnd(TextNode, 5);
      Other := TGpRange.Create(Root);
      try
        Other.SetStart(TextNode, 3);
        Other.SetEnd(TextNode, 8);
        Check(R.CompareBoundaryPoints(GP_RANGE_START_TO_START, Other) = -1, 'Range START_TO_START');
        Check(R.CompareBoundaryPoints(GP_RANGE_END_TO_END, Other) = -1, 'Range END_TO_END');
        Check(R.CompareBoundaryPoints(GP_RANGE_START_TO_END, Other) = 1, 'Range START_TO_END');
        Check(R.CompareBoundaryPoints(GP_RANGE_END_TO_START, Other) = -1, 'Range END_TO_START');
      finally
        Other.Free;
      end;
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;

  Root := TGpElement.Create('div');
  TextNode := TGpText.Create('Hello world');
  Root.AppendChild(TextNode);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(TextNode, 5);
      R.SetEnd(TextNode, 5);
      Bold := TGpElement.Create('b');
      Bold.AppendChild(TGpText.Create('X'));
      try
        R.InsertNode(Bold);
      except
        // If InsertNode consumes ownership only on success, avoid double free on failure.
        if Bold.Parent = nil then
          Bold.Free;
        raise;
      end;
      // Inserted node is owned by tree if parent set; caller must not free.
      Check(Root.InnerHTML = 'Hello<b>X</b> world', 'Range InsertNode splits text: ' + Root.InnerHTML);
      Check(Root.ChildCount = 3, 'Range InsertNode split child count'); // Hello, b, ' world'; empty not created
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;

  Root := TGpElement.Create('div');
  TextNode := TGpText.Create('Hello world');
  Root.AppendChild(TextNode);
  try
    R := TGpRange.Create(Root);
    try
      R.SetStart(TextNode, 0);
      R.SetEnd(TextNode, 5);
      Wrapper := TGpElement.Create('em');
      Wrapper.AppendChild(TGpText.Create('old'));
      try
        R.SurroundContents(Wrapper);
      except
        if Wrapper.Parent = nil then Wrapper.Free;
        raise;
      end;
      Check(Root.InnerHTML = '<em>Hello</em> world', 'Range SurroundContents: ' + Root.InnerHTML);
    finally
      R.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestDocumentFactories;
var
  Doc: TGpDocument;
  R: TGpRange;
  It: TGpNodeIterator;
  W: TGpTreeWalker;
begin
  Doc := TGpDocument.Create;
  try
    R := Doc.CreateRange;
    try
      Check(R.StartContainer = Doc, 'Document.CreateRange start');
      Check(R.OwnerDocument = Doc, 'Document.CreateRange owner');
    finally
      R.Free;
    end;
    It := Doc.CreateNodeIterator(Doc, GP_SHOW_ELEMENT);
    try
      Check(It.Root = Doc, 'Document.CreateNodeIterator');
    finally
      It.Free;
    end;
    W := Doc.CreateTreeWalker(Doc, GP_SHOW_ELEMENT);
    try
      Check(W.Root = Doc, 'Document.CreateTreeWalker');
    finally
      W.Free;
    end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  var Doc := TGpDocument.Create;
  try
    TestNodeCore(Doc);
  finally
    Doc.Free;
  end;
  TestEqualNodeDetails;
  TestNormalizeExact;
  TestNodeIterator;
  TestTreeWalker;
  TestRangeSingleText;
  TestRangeNodesAndSelection;
  TestRangeNested;
  TestRangeBoundaryAndInsertion;
  TestDocumentFactories;
  Writeln('GpDom25dTests PASS');
end.
