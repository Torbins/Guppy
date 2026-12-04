{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Html.TreeBuilder;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  Gp.Html.Tokenizer;

type
  TGpHtmlNodeEnumerator = class;

  TGpHtmlNodeKind = (gpHtmlDocument, gpHtmlElement, gpHtmlText, gpHtmlComment, gpHtmlDoctype, gpHtmlCData, gpHtmlDocumentFragment);

  TGpHtmlNode = class
  private
    FKind: TGpHtmlNodeKind;
    FName: string;
    FData: string;
    FAttributes: TArray<TGpHtmlAttribute>;
    FChildren: TArray<TGpHtmlNode>;
    FParent: TGpHtmlNode;
    FSelfClosing: Boolean;
    function GetChildCount: Integer; inline;
    function GetChild(Index: Integer): TGpHtmlNode; inline;
    function GetTextContent: string;
  public
    constructor Create(const AKind: TGpHtmlNodeKind; const AName: string = ''; const AData: string = '');
    destructor Destroy; override;
    function AppendChild(ANode: TGpHtmlNode): TGpHtmlNode;
    function RemoveChild(ANode: TGpHtmlNode): TGpHtmlNode;
    procedure Clear;
    function FindAttribute(const AName: string; out AValue: string): Boolean;
    function HasAttribute(const AName: string): Boolean; inline;
    function FirstChild: TGpHtmlNode; inline;
    function LastChild: TGpHtmlNode; inline;
    function GetEnumerator: TGpHtmlNodeEnumerator;
    property Kind: TGpHtmlNodeKind read FKind;
    property Name: string read FName;
    property Data: string read FData;
    property Attributes: TArray<TGpHtmlAttribute> read FAttributes;
    property Children: TArray<TGpHtmlNode> read FChildren;
    property Parent: TGpHtmlNode read FParent;
    property ChildCount: Integer read GetChildCount;
    property Child[Index: Integer]: TGpHtmlNode read GetChild; default;
    property TextContent: string read GetTextContent;
    property SelfClosing: Boolean read FSelfClosing;
  end;

  TGpHtmlNodeEnumerator = class(TEnumerator<TGpHtmlNode>)
  private
    FNodes: TArray<TGpHtmlNode>;
    FIndex: Integer;
  public
    constructor Create(const ANodes: TArray<TGpHtmlNode>);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: TGpHtmlNode; override;
  end;

  TGpHtmlTreeBuilder = record
  public
    // PLAN 23.b: document tree construction with WHATWG insertion modes
    // (staged subset); implied <html>/<head>/<body>; implied end tags.
    class function Build(const ASource: string): TGpHtmlNode; static;
    // Raw fragment tree (no html/head/body synthesis, no insertion modes):
    // simple stack builder, mismatched-tag tolerance; for innerHTML etc (24.a).
    class function BuildFragment(const ASource: string; const AContextTagName: string = ''): TGpHtmlNode; static;
  end;

implementation

function IsVoidElement(const Name: string): Boolean; inline;
begin
  Result := (Name = 'area') or (Name = 'base') or (Name = 'br') or (Name = 'col') or
    (Name = 'embed') or (Name = 'hr') or (Name = 'img') or (Name = 'input') or
    (Name = 'link') or (Name = 'meta') or (Name = 'param') or (Name = 'source') or
    (Name = 'track') or (Name = 'wbr');
end;

constructor TGpHtmlNode.Create(const AKind: TGpHtmlNodeKind; const AName: string; const AData: string);
begin
  inherited Create;
  FKind := AKind;
  FName := AName;
  FData := AData;
  FAttributes := nil;
  FChildren := nil;
  FParent := nil;
  FSelfClosing := False;
end;

destructor TGpHtmlNode.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TGpHtmlNode.Clear;
begin
  for var C in FChildren do
    C.Free;
  FChildren := nil;
end;

function TGpHtmlNode.AppendChild(ANode: TGpHtmlNode): TGpHtmlNode;
begin
  if ANode = nil then
    Exit(nil);
  if ANode.FParent <> nil then
    ANode.FParent.RemoveChild(ANode);
  SetLength(FChildren, Length(FChildren) + 1);
  FChildren[High(FChildren)] := ANode;
  ANode.FParent := Self;
  Result := ANode;
end;

function TGpHtmlNode.RemoveChild(ANode: TGpHtmlNode): TGpHtmlNode;
var
  I, K, N: Integer;
begin
  Result := nil;
  N := Length(FChildren);
  for I := 0 to N - 1 do
    if FChildren[I] = ANode then
    begin
      Result := FChildren[I];
      for K := I to N - 2 do
        FChildren[K] := FChildren[K + 1];
      SetLength(FChildren, N - 1);
      if Result <> nil then
        Result.FParent := nil;
      Exit;
    end;
end;

function TGpHtmlNode.FindAttribute(const AName: string; out AValue: string): Boolean;
begin
  AValue := '';
  for var A in FAttributes do
    if SameText(A.Name, AName) then
    begin
      AValue := A.Value;
      Exit(True);
    end;
  Result := False;
end;

function TGpHtmlNode.HasAttribute(const AName: string): Boolean;
var
  Dummy: string;
begin
  Result := FindAttribute(AName, Dummy);
end;

function TGpHtmlNode.GetChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TGpHtmlNode.GetChild(Index: Integer): TGpHtmlNode;
begin
  Result := FChildren[Index];
end;

function TGpHtmlNode.FirstChild: TGpHtmlNode;
begin
  if Length(FChildren) = 0 then
    Result := nil
  else
    Result := FChildren[0];
end;

function TGpHtmlNode.LastChild: TGpHtmlNode;
begin
  if Length(FChildren) = 0 then
    Result := nil
  else
    Result := FChildren[High(FChildren)];
end;

function TGpHtmlNode.GetEnumerator: TGpHtmlNodeEnumerator;
begin
  Result := TGpHtmlNodeEnumerator.Create(FChildren);
end;

function TGpHtmlNode.GetTextContent: string;
begin
  Result := '';
  if FKind = gpHtmlText then
    Exit(FData);
  if FKind = TGpHtmlNodeKind.gpHtmlCData then
    Exit(FData);
  for var C in FChildren do
    Result := Result + C.TextContent;
end;

constructor TGpHtmlNodeEnumerator.Create(const ANodes: TArray<TGpHtmlNode>);
begin
  inherited Create;
  FNodes := ANodes;
  FIndex := -1;
end;

function TGpHtmlNodeEnumerator.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < Length(FNodes);
end;

function TGpHtmlNodeEnumerator.DoGetCurrent: TGpHtmlNode;
begin
  Result := FNodes[FIndex];
end;

class function TGpHtmlTreeBuilder.BuildFragment(const ASource: string; const AContextTagName: string): TGpHtmlNode;
var
  Tokens: TArray<TGpHtmlToken>;
  Document, ContextRoot: TGpHtmlNode;
  Stack: TList;

  Current: TGpHtmlNode;
  I, J, TopMatch, FragBase: Integer;
  Element, Child: TGpHtmlNode;
begin
  Tokens := TGpHtmlTokenizer.Tokenize(ASource);
  Document := TGpHtmlNode.Create(gpHtmlDocument);
  Stack := TList.Create;
  ContextRoot := nil;
  FragBase := 0;
  try
    Stack.Add(Document);
    // PLAN 24.a: synthetic context element (not part of output); children go inside it
    if AContextTagName <> '' then
    begin
      ContextRoot := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlElement, LowerCase(AContextTagName));
      Stack.Add(ContextRoot);
      FragBase := 1;
    end;
    for var T in Tokens do
    begin
      Current := TGpHtmlNode(Stack[Stack.Count - 1]);
      case T.Kind of
        gpHtmlEOF:
          Break;
        TGpHtmlTokenKind.gpHtmlDoctype:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlDoctype, T.Name, T.Data);
            Document.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlText:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlText, '', T.Data);
            Current.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlComment:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlComment, '', T.Data);
            Current.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlCData:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlCData, '', T.Data);
            Current.AppendChild(Child);
          end;
        gpHtmlStartTag:
          begin
            Element := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlElement, T.Name);
            Element.FAttributes := T.Attributes;
            Element.FSelfClosing := T.SelfClosing or IsVoidElement(T.Name);
            Current.AppendChild(Element);
            if not Element.FSelfClosing then
              Stack.Add(Element);
          end;
        gpHtmlEndTag:
          begin
            // PLAN 24.a: `</context>` (matching the synthetic context root) ignored:
            // PopUntil searches only within FragBase+1.., so context root can't match.
            TopMatch := -1;
            // search only within context (not past ContextRoot at index FragBase)
            for J := Stack.Count - 1 downto FragBase + 1 do
              if SameText(TGpHtmlNode(Stack[J]).Name, T.Name) then
              begin
                TopMatch := J;
                Break;
              end;
            if TopMatch >= FragBase + 1 then
            begin
              while Stack.Count - 1 >= TopMatch do
                Stack.Delete(Stack.Count - 1);
            end;
          end;
      end;
    end;
    // PLAN 24.a: move parsed children out of the synthetic context into the result
    if ContextRoot <> nil then
    begin
      while ContextRoot.FChildren <> nil do
      begin
        var C := ContextRoot.FChildren[0];   // move in original order
        ContextRoot.RemoveChild(C);
        Document.AppendChild(C);
      end;
    end;
    Result := Document;
  except
    Document.Free;
    Stack.Free;
    if ContextRoot <> nil then ContextRoot.Free;   // not in tree
    raise;
  end;
  Stack.Free;
  // PLAN 24.a: free synthetic context (not in tree)
  if ContextRoot <> nil then
  begin
    ContextRoot.Clear;   // children already moved; nothing left
    ContextRoot.Free;
  end;
end;

// ---------- PLAN 23.b: document tree construction (staged insertion modes) ----------

type
  TGpHtmlInsertionMode = (
    gpHtmlImInitial, gpHtmlImBeforeHtml, gpHtmlImBeforeHead, gpHtmlImInHead,
    gpHtmlImAfterHead, gpHtmlImInBody, gpHtmlImAfterBody, gpHtmlImAfterAfterBody,
    gpHtmlImAfterAfterFrameset,
    // PLAN 23.d: table insertion modes + foster parenting
    gpHtmlImInTable, gpHtmlImInTableBody, gpHtmlImInRow, gpHtmlImInCell,
    gpHtmlImInCaption, gpHtmlImInColumnGroup, gpHtmlImInColumn,
    gpHtmlImInSelectInTable, gpHtmlImInSelectInTableBody, gpHtmlImInSelectInRow, gpHtmlImInSelectInCell,
    // PLAN 23.e: <template> insertion mode
    gpHtmlImInTemplate
  );

function IsHeadContentElement(const Name: string): Boolean;
begin
  Result := (Name = 'base') or (Name = 'basefont') or (Name = 'bgsound') or (Name = 'link') or
    (Name = 'meta') or (Name = 'noscript') or (Name = 'noframes') or (Name = 'script') or
    (Name = 'style') or (Name = 'template') or (Name = 'title');
end;

function IsWhitespaceOnly(const S: string): Boolean;
begin
  for var C in S do
    if (C <> ' ') and (C <> #9) and (C <> #10) and (C <> #13) and (C <> #12) then
      Exit(False);
  Result := True;
end;

function IsBlockCloseP(const Name: string): Boolean;
begin
  // a block-level start tag closes an open <p> (WHATWG "close a p element")
  Result := (Name = 'address') or (Name = 'article') or (Name = 'aside') or (Name = 'blockquote') or
    (Name = 'center') or (Name = 'details') or (Name = 'dialog') or (Name = 'dir') or (Name = 'div') or
    (Name = 'dl') or (Name = 'fieldset') or (Name = 'figcaption') or (Name = 'figure') or (Name = 'footer') or
    (Name = 'form') or (Name = 'h1') or (Name = 'h2') or (Name = 'h3') or (Name = 'h4') or (Name = 'h5') or
    (Name = 'h6') or (Name = 'header') or (Name = 'hgroup') or (Name = 'hr') or (Name = 'main') or
    (Name = 'menu') or (Name = 'nav') or (Name = 'ol') or (Name = 'p') or (Name = 'pre') or
    (Name = 'section') or (Name = 'table') or (Name = 'ul');
end;

function IsPEndName(const Name: string): Boolean;
begin
  Result := IsBlockCloseP(Name);
end;

// ---------- PLAN 23.d: table structure helpers ----------

function IsTableContextElement(const Name: string): Boolean; inline;
begin
  // Elements that can be direct children of <table> (and switch to a table sub-mode)
  Result := (Name = 'caption') or (Name = 'colgroup') or (Name = 'col') or
    (Name = 'tbody') or (Name = 'thead') or (Name = 'tfoot') or
    (Name = 'tr') or (Name = 'td') or (Name = 'th') or (Name = 'table');
end;

function IsCellElement(const Name: string): Boolean; inline;
begin
  Result := (Name = 'td') or (Name = 'th');
end;

function IsTableBodyElement(const Name: string): Boolean; inline;
begin
  Result := (Name = 'tbody') or (Name = 'thead') or (Name = 'tfoot');
end;

function IsColumnGroupElement(const Name: string): Boolean; inline;
begin
  Result := (Name = 'colgroup') or (Name = 'col');
end;

function IsTableStructureElement(const Name: string): Boolean; inline;
begin
  Result := IsTableContextElement(Name);
end;

function IsFosterParentingElement(const Name: string): Boolean; inline;
begin
  // Elements that are foster-parented (moved out of a table context) when they
  // appear where they are not allowed. style/script/template are inserted
  // directly instead of foster-parented (they are raw-text / parser-inserted).
  Result := not IsTableContextElement(Name) and not SameText(Name, 'style') and
    not SameText(Name, 'script') and not SameText(Name, 'template');
end;

class function TGpHtmlTreeBuilder.Build(const ASource: string): TGpHtmlNode;
var
  Tokens: TArray<TGpHtmlToken>;
  Document, Html, Head, Body, Element, Child, Match: TGpHtmlNode;
  Stack: TList;
  Formatting: TList;   // PLAN 23.c
  Mode: TGpHtmlInsertionMode;
  TemplateMode: TGpHtmlInsertionMode;   // PLAN 23.e: saved mode before entering <template>
  TemplateModes: TList<TGpHtmlInsertionMode>;  // PLAN 23.e: nested template mode stack
  TokIdx, N2: Integer;
  LName: string;
  T: TGpHtmlToken;
  Reprocess: Boolean;


  function Top: TGpHtmlNode;
  begin
    if Stack.Count = 0 then Result := Document else Result := TGpHtmlNode(Stack[Stack.Count - 1]);
  end;

  procedure Pop;
  begin
    if Stack.Count > 0 then Stack.Delete(Stack.Count - 1);
  end;

  function HasInScope(const AName: string): Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := TGpHtmlNode(Stack[J]);
      if N.Name = AName then Exit(True);
      if (N.Name = 'applet') or (N.Name = 'caption') or (N.Name = 'html') or
         (N.Name = 'table') or (N.Name = 'td') or (N.Name = 'th') or (N.Name = 'marquee') or
         (N.Name = 'object') or (N.Name = 'button') then
        Exit(False);
    end;
    Result := False;
  end;

  procedure GenerateImpliedEndTags(const AExcept: string);
  begin
    while Stack.Count > 0 do
    begin
      var N := Top.Name;
      if N = AExcept then Break;
      if (N = 'dd') or (N = 'dt') or (N = 'li') or (N = 'optgroup') or (N = 'option') or
         (N = 'p') or (N = 'rb') or (N = 'rp') or (N = 'rt') or (N = 'rtc') then
        Pop
      else
        Break;
    end;
  end;

  procedure CloseP;
  begin
    GenerateImpliedEndTags('p');
    while Stack.Count > 0 do
    begin
      var IsP := Top.Name = 'p';
      Pop;
      if IsP then Break;
    end;
  end;

  procedure PopUntil(const AName: string);
  begin
    Match := nil;
    for var K := Stack.Count - 1 downto 0 do
      if TGpHtmlNode(Stack[K]).Name = AName then
      begin
        Match := TGpHtmlNode(Stack[K]);
        Break;
      end;
    if Match <> nil then
    begin
      while (Stack.Count > 0) and (Top <> Match) do Pop;
      Pop;
    end;
  end;

  procedure InsertElement(const AName: string; const AAttrs: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean);
  begin
    Element := TGpHtmlNode.Create(gpHtmlElement, AName);
    Element.FAttributes := Copy(AAttrs, 0, Length(AAttrs));
    Element.FSelfClosing := ASelfClosing or IsVoidElement(AName);
    Top.AppendChild(Element);
    if not Element.FSelfClosing then
      Stack.Add(Element);
  end;

  procedure InsertText(const AData: string);
  begin
    if AData = '' then Exit;
    Top.AppendChild(TGpHtmlNode.Create(gpHtmlText, '', AData));
  end;

  procedure EnsureHtml;
  begin
    if Html = nil then
    begin
      Html := TGpHtmlNode.Create(gpHtmlElement, 'html');
      Document.AppendChild(Html);
      Stack.Add(Html);
    end;
  end;

  procedure EnsureHead;
  begin
    if Head = nil then
    begin
      Head := TGpHtmlNode.Create(gpHtmlElement, 'head');
      Html.AppendChild(Head);
    end;
  end;

  procedure EnsureBody;
  begin
    if Body = nil then
    begin
      Body := TGpHtmlNode.Create(gpHtmlElement, 'body');
      Html.AppendChild(Body);
    end;
  end;

  procedure ResetStackToHtml;
  begin
    Stack.Clear;
    Stack.Add(Html);
  end;

  procedure MergeAttributes(const Target: TGpHtmlNode; const AAttrs: TArray<TGpHtmlAttribute>);
  var
    K2: Integer;
  begin
    for var A in AAttrs do
    begin
      var Found := False;
      for K2 := 0 to Length(Target.FAttributes) - 1 do
        if Target.FAttributes[K2].Name = A.Name then
        begin
          Found := True;
          Break;
        end;
      if not Found then
      begin
        SetLength(Target.FAttributes, Length(Target.FAttributes) + 1);
        Target.FAttributes[High(Target.FAttributes)] := A;
      end;
    end;
  end;

  procedure CloseHead;
  begin
    EnsureHead;
    ResetStackToHtml;
    Mode := gpHtmlImAfterHead;
  end;

  procedure EnterBody;
  begin
    EnsureBody;
    if (Stack.Count = 0) or (Top <> Body) then Stack.Add(Body);
    Mode := gpHtmlImInBody;
  end;

  procedure CloseBody;
  begin
    while Stack.Count > 1 do Pop;   // trim to <html>
    Mode := gpHtmlImAfterBody;
  end;

  // ---------- PLAN 23.c (staged): active formatting + simplified adoption agency ----------
  function IsFormattingElement(const AName: string): Boolean;
  begin
    Result := (AName = 'a') or (AName = 'b') or (AName = 'big') or (AName = 'code') or
      (AName = 'em') or (AName = 'font') or (AName = 'i') or (AName = 'nobr') or
      (AName = 's') or (AName = 'small') or (AName = 'strike') or (AName = 'strong') or
      (AName = 'tt') or (AName = 'u');
  end;

  procedure AdoptionAgency(const ASubject: string);
  var
    J, FmtIdx, StackIdx: Integer;
    F: TGpHtmlNode;
  begin
    FmtIdx := -1;
    for J := Formatting.Count - 1 downto 0 do
      if (TGpHtmlNode(Formatting[J]) <> nil) and (TGpHtmlNode(Formatting[J]).Name = ASubject) then
      begin
        FmtIdx := J;
        Break;
      end;
    if FmtIdx < 0 then
    begin
      PopUntil(ASubject);   // not in active formatting: ordinary end tag
      Exit;
    end;
    F := TGpHtmlNode(Formatting[FmtIdx]);
    StackIdx := -1;
    for J := Stack.Count - 1 downto 0 do
      if TGpHtmlNode(Stack[J]) = F then
      begin
        StackIdx := J;
        Break;
      end;
    if StackIdx < 0 then
    begin
      Formatting.Delete(FmtIdx);   // formatting element not in stack
      Exit;
    end;
    // simplified adoption agency: pop through the formatting element + drop it
    while Stack.Count - 1 >= StackIdx do Pop;
    Formatting.Delete(FmtIdx);
  end;

  procedure ProcInBody(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      // end tags (mismatch tolerance)
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'p' then
        begin
          if HasInScope('p') then CloseP
          else begin InsertElement('p', nil, False); CloseP; end;
          Exit;
        end;
        if (LName = 'li') or (LName = 'dt') or (LName = 'dd') or (LName = 'option') or (LName = 'button') then
        begin
          PopUntil(LName);
          Exit;
        end;
        if LName = 'br' then
        begin
          InsertElement('br', nil, True);
          Exit;
        end;
        if IsVoidElement(LName) then Exit;   // ignore `</x>` for voids
        if IsFormattingElement(LName) then
        begin
          AdoptionAgency(LName);   // PLAN 23.c
          Exit;
        end;
        PopUntil(LName);
      end;
      Exit;
    end;
    // start tags
    if LName = 'p' then
    begin
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'li' then
    begin
      N2 := Stack.Count - 1;
      while N2 >= 0 do
      begin
        var Nn := TGpHtmlNode(Stack[N2]).Name;
        if Nn = 'li' then begin while Stack.Count - 1 >= N2 do Pop; Break; end;
        if IsVoidElement(Nn) then Break;
        Dec(N2);
      end;
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'dt') or (LName = 'dd') then
    begin
      N2 := Stack.Count - 1;
      while N2 >= 0 do
      begin
        var Nn := TGpHtmlNode(Stack[N2]).Name;
        if (Nn = 'dt') or (Nn = 'dd') then begin while Stack.Count - 1 >= N2 do Pop; Break; end;
        if IsVoidElement(Nn) then Break;
        Dec(N2);
      end;
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'option' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'button' then
    begin
      if HasInScope('button') then
      begin
        GenerateImpliedEndTags('');
        PopUntil('button');
      end;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if IsBlockCloseP(LName) and HasInScope('p') then CloseP;
    if LName = 'table' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTable;
      Exit;
    end;
    if LName = 'template' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      TemplateMode := Mode;
      Mode := gpHtmlImInTemplate;
      Exit;
    end;
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
    if IsFormattingElement(LName) and not AT.SelfClosing then
      Formatting.Add(Element);   // PLAN 23.c
  end;

  // ---------- PLAN 23.d: table insertion modes + foster parenting ----------

  function FindTableInStack: TGpHtmlNode;
  var
    I: Integer;
  begin
    Result := nil;
    for I := Stack.Count - 1 downto 0 do
      if SameText(TGpHtmlNode(Stack[I]).Name, 'table') then
      begin
        Result := TGpHtmlNode(Stack[I]);
        Exit;
      end;
  end;

  procedure FosterParentNode(const ANode: TGpHtmlNode);
  var
    Table: TGpHtmlNode;
    Parent: TGpHtmlNode;
    Prev: TGpHtmlNode;
    I, J: Integer;
  begin
    Table := FindTableInStack;
    if Table = nil then Exit;
    Parent := Table.FParent;
    if Parent = nil then Exit;

    // Text nodes: merge with the previous sibling if it is text directly before the table
    if ANode.Kind = TGpHtmlNodeKind.gpHtmlText then
    begin
      Prev := nil;
      for I := 0 to Length(Parent.FChildren) - 1 do
        if Parent.FChildren[I] = Table then
        begin
          if I > 0 then Prev := Parent.FChildren[I - 1];
          Break;
        end;
      if (Prev <> nil) and (Prev.Kind = TGpHtmlNodeKind.gpHtmlText) then
      begin
        Prev.FData := Prev.FData + ANode.FData;
        ANode.Free;
        Exit;
      end;
    end;

    // Insert ANode before Table in Parent's children
    if ANode.FParent <> nil then
      ANode.FParent.RemoveChild(ANode);
    for I := 0 to Length(Parent.FChildren) - 1 do
      if Parent.FChildren[I] = Table then
      begin
        SetLength(Parent.FChildren, Length(Parent.FChildren) + 1);
        for J := High(Parent.FChildren) downto I + 1 do
          Parent.FChildren[J] := Parent.FChildren[J - 1];
        Parent.FChildren[I] := ANode;
        ANode.FParent := Parent;
        Break;
      end;
  end;

  // Pop from the stack down to (and keeping) the <table> element. Used when a
  // table structure element appears inside a <select> that is inside a table.
  procedure PopToTableKeep;
  var
    N: string;
  begin
    while Stack.Count > 0 do
    begin
      N := TGpHtmlNode(Stack[Stack.Count - 1]).Name;
      if SameText(N, 'table') then Break;
      Pop;
    end;
  end;

  // Pop from the stack until (and including) the <table> element.
  procedure PopUntilTable;
  begin
    while Stack.Count > 0 do
    begin
      Pop;
      if (Stack.Count > 0) and SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'table') then
      begin
        Pop;   // pop the table itself
        Break;
      end;
    end;
    // After the loop the popped table is no longer on the stack; the node above
    // it (if any) is the new top. If the stack is empty, Top returns Document.
  end;

  procedure CloseTable;
  begin
    PopUntilTable;
    Mode := gpHtmlImAfterBody;
  end;

  function CurrentTableChild(const AName: string): TGpHtmlNode;
  // Find the last child of the current table with the given name, or nil.
  var
    Table: TGpHtmlNode;
    I: Integer;
  begin
    Result := nil;
    Table := FindTableInStack;
    if Table = nil then Exit;
    for I := Length(Table.FChildren) - 1 downto 0 do
      if SameText(Table.FChildren[I].Name, AName) then
      begin
        Result := Table.FChildren[I];
        Exit;
      end;
  end;

  procedure ProcInTable(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      FosterParentNode(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        // Mismatched end tags in table context are ignored
        Exit;
      end;
      Exit;
    end;
    // start tags
    if LName = 'caption' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInCaption;
      Exit;
    end;
    if LName = 'colgroup' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInColumnGroup;
      Exit;
    end;
    if LName = 'col' then
    begin
      if (Stack.Count = 0) or not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'colgroup') then
        InsertElement('colgroup', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInColumnGroup;
      Exit;
    end;
    if IsTableBodyElement(LName) then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTableBody;
      Exit;
    end;
    if LName = 'tr' then
    begin
      if (Stack.Count = 0) or (not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tbody') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'thead') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tfoot')) then
        InsertElement('tbody', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInRow;
      Exit;
    end;
    if IsCellElement(LName) then
    begin
      if (Stack.Count = 0) or (not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tbody') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'thead') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tfoot')) then
        InsertElement('tbody', nil, False);
      if not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tr') then
        InsertElement('tr', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if LName = 'table' then
    begin
      PopUntilTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTable;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Foster parent select before the table, push onto stack, switch to in-select-in-table
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      FosterParentNode(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInSelectInTable;
      Exit;
    end;
    // style / script / template: insert directly into table
    if (LName = 'style') or (LName = 'script') or (LName = 'template') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    // Anything else: foster parent, push onto stack, switch to in-body so
    // subsequent content lands inside the foster-parented element
    if IsFosterParentingElement(LName) then
    begin
      Element := TGpHtmlNode.Create(gpHtmlElement, LName);
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := AT.SelfClosing;
      FosterParentNode(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInBody;
      Exit;
    end;
  end;

  procedure ProcInTableBody(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      // Text directly in tbody/thead/tfoot (not in a cell) is foster-parented
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      FosterParentNode(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if IsTableBodyElement(LName) then
        begin
          PopUntil(LName);
          Mode := gpHtmlImInTable;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit; // ignore mismatched end tags
      end;
      Exit;
    end;
    // start tags
    if LName = 'tr' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInRow;
      Exit;
    end;
    if IsTableBodyElement(LName) then
    begin
      // Nested tbody/thead/tfoot closes the current one
      PopUntil(LName);
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if IsCellElement(LName) then
    begin
      // <td>/<th> directly in table body: create implicit tr
      if not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tr') then
        InsertElement('tr', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table structure element in table body: close body, reprocess in table
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if LName = 'table' then
    begin
      CloseTable;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Foster parent select before the table
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      FosterParentNode(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInSelectInTable;
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') or (LName = 'template') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if IsFosterParentingElement(LName) then
    begin
      // Process as in body: insert into current context
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
  end;

  procedure ProcInRow(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      // Text directly in tr (not in a cell) is foster-parented
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      FosterParentNode(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'tr' then
        begin
          PopUntil('tr');
          Mode := gpHtmlImInTableBody;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit;
      end;
      Exit;
    end;
    // start tags
    if IsCellElement(LName) then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if LName = 'tr' then
    begin
      // New tr closes the previous tr
      PopUntil('tr');
      InsertElement('tr', nil, False);
      Mode := gpHtmlImInRow;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table structure element in row: close row, close table body, reprocess in table
      PopUntil('tr');
      // Pop the table body element if present, to get back to <table> context
      if (Stack.Count > 0) and IsTableBodyElement(TGpHtmlNode(Stack[Stack.Count - 1]).Name) then
        Pop;
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if LName = 'table' then
    begin
      CloseTable;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Foster parent select before the table
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      FosterParentNode(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInSelectInTable;
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') or (LName = 'template') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if IsFosterParentingElement(LName) then
    begin
      // Process as in body: insert into current context
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
  end;

  procedure ProcInCell(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlCData then
    begin
      Top.AppendChild(TGpHtmlNode.Create(gpHtmlCData, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if IsCellElement(LName) then
        begin
          PopUntil(LName);
          Mode := gpHtmlImInRow;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit;
      end;
      Exit;
    end;
    // start tags
    if IsCellElement(LName) then
    begin
      // New cell closes the previous cell
      PopUntil(LName);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table structure element in cell: close cell, reprocess in row
      PopUntil(LName);
      // We popped the cell. Now we're in row context. Reprocess in row mode.
      Mode := gpHtmlImInRow;
      Reprocess := True;
      Exit;
    end;
    if LName = 'table' then
    begin
      CloseTable;
      Exit;
    end;
    if LName = 'select' then
    begin
      // <select> inside a cell is inserted directly into the cell
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      Top.AppendChild(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInSelectInTable;
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') or (LName = 'template') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if IsFosterParentingElement(LName) then
    begin
      // Process as in body: insert into current context
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
  end;

  procedure ProcInTemplate(const AT: TGpHtmlToken);
  // PLAN 23.e: <template> insertion mode. Elements go into the template's
  // content (as children of the template element). Only <template> itself is
  // allowed to close back out to TemplateMode.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'template' then
        begin
          PopUntil('template');
          // Restore the template mode saved when we entered this template level
          if TemplateModes.Count > 0 then
          begin
            TemplateMode := TemplateModes[TemplateModes.Count - 1];
            TemplateModes.Delete(TemplateModes.Count - 1);
          end;
          Mode := TemplateMode;
          Exit;
        end;
        // Other end tags inside template: pop until matching element (like in body)
        PopUntil(LName);
        Exit;
      end;
      Exit;
    end;
    // start tags
    if LName = 'template' then
    begin
      // Entering a template: save current template mode, switch to template mode
      TemplateModes.Add(TemplateMode);
      TemplateMode := Mode;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTemplate;
      Exit;
    end;
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
  end;

  procedure ProcInCaption(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'caption' then
        begin
          PopUntil('caption');
          Mode := gpHtmlImInTable;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit;
      end;
      Exit;
    end;
    // start tags: most elements go into caption; table elements close caption
    if IsTableStructureElement(LName) then
    begin
      // Close caption, reprocess in table mode
      PopUntil('caption');
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if LName = 'select' then
    begin
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      Top.AppendChild(Element);
      Stack.Add(Element);
      Mode := gpHtmlImInSelectInTable;
      Exit;
    end;
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
  end;

  procedure ProcInColumnGroup(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      FosterParentNode(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'colgroup' then
        begin
          PopUntil('colgroup');
          Mode := gpHtmlImInTable;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit;
      end;
      Exit;
    end;
    if LName = 'col' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'table' then
    begin
      CloseTable;
      Exit;
    end;
    if LName = 'template' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    // Anything else: close colgroup, reprocess in table
    Mode := gpHtmlImInTable;
    Reprocess := True;
  end;

  procedure ProcInColumn(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlComment then
    begin
      FosterParentNode(TGpHtmlNode.Create(gpHtmlComment, '', AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'col' then
        begin
          PopUntil('col');
          Mode := gpHtmlImInColumnGroup;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        Exit;
      end;
      Exit;
    end;
    // Any start tag in column mode: close col, reprocess in column group
    if LName = 'template' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    while Stack.Count > 0 do
    begin
      Pop;
      if SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'col') then Break;
    end;
    Mode := gpHtmlImInColumnGroup;
    Reprocess := True;
  end;

  procedure ProcInSelectInTable(const AT: TGpHtmlToken);
  // <select> is open inside a table context. Table structure elements close the
  // select and the table, then reprocess. Other elements go into the select.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
    begin
      if LName = 'select' then
      begin
        PopUntil('select');
        Mode := gpHtmlImInTable;
        Exit;
      end;
      if LName = 'table' then
      begin
        CloseTable;
        Exit;
      end;
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      // Text, etc.: process as in body (into select)
      if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
        InsertText(AT.Data);
      Exit;
    end;
    // start tags
    if LName = 'table' then
    begin
      // New table: close select and table, insert new table after old one
      PopUntilTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTable;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table structure element: pop down to table (keep table), reprocess in table mode
      PopToTableKeep;
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Nested select: close current select, then insert new one
      PopUntil('select');
      Element := TGpHtmlNode.Create(gpHtmlElement, 'select');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      Top.AppendChild(Element);
      Stack.Add(Element);
      Exit;
    end;
    // Anything else: process as in body (into select, which is the current top)
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
  end;

begin
  Tokens := TGpHtmlTokenizer.Tokenize(ASource);
  Document := TGpHtmlNode.Create(gpHtmlDocument);
  Stack := TList.Create;
  Formatting := TList.Create;   // PLAN 23.c
  Mode := gpHtmlImInitial;
  TemplateMode := gpHtmlImInitial;
  TemplateModes := TList<TGpHtmlInsertionMode>.Create;
  Html := nil; Head := nil; Body := nil;
  try
    TokIdx := 0;
    while TokIdx < Length(Tokens) do
    begin
      T := Tokens[TokIdx];
      Inc(TokIdx);
      if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Break;
      LName := LowerCase(T.Name);

      // ---- global handling independent of mode ----
      if T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction then Continue;
      // `<html>` start tag merges attributes onto the existing <html>
      if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'html') then
      begin
        if Mode = gpHtmlImInitial then Mode := gpHtmlImBeforeHtml;
        if Mode = gpHtmlImBeforeHtml then begin EnsureHtml; Mode := gpHtmlImBeforeHead; end;
        EnsureHtml;
        MergeAttributes(Html, T.Attributes);
        Continue;
      end;
      if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'html') then
      begin
        if Mode = gpHtmlImInBody then CloseBody;
        Continue;
      end;
      if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'head') then
      begin
        if Mode = gpHtmlImInHead then CloseHead;
        Continue;
      end;
      // `<body>` start tag: close head, enter body, merge attributes; never re-insert
      if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'body') then
      begin
        if Mode = gpHtmlImInitial then Mode := gpHtmlImBeforeHtml;
        EnsureHtml;
        if Mode <> gpHtmlImInBody then
        begin
          EnsureHead;
          CloseHead;
        end;
        EnterBody;
        MergeAttributes(Body, T.Attributes);   // first-wins; merge onto <body>
        Continue;
      end;
      if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'body') then
      begin
        if Mode = gpHtmlImInBody then CloseBody;
        Continue;
      end;

      // reprocess loop (a token may need re-dispatch after a mode change)
      Reprocess := True;
      while Reprocess do
      begin
        Reprocess := False;
        case Mode of
          // ---- initial ----
          gpHtmlImInitial:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then Break;
              if T.Kind = TGpHtmlTokenKind.gpHtmlDoctype then
              begin
                Child := TGpHtmlNode.Create(gpHtmlDoctype, T.Name, T.Data);
                Document.AppendChild(Child);
                Mode := gpHtmlImBeforeHtml;
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Document.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              Mode := gpHtmlImBeforeHtml;
              Reprocess := True;
            end;

          // ---- before html ----
          gpHtmlImBeforeHtml:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then Break;
              EnsureHtml;
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Document.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              // `<html>` token itself is consumed (attrs ignored, staged)
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'html') then
              begin
                Mode := gpHtmlImBeforeHead;
                Reprocess := True;   // harmless; before-head will synthesize head
                Break;
              end;
              Mode := gpHtmlImBeforeHead;
              Reprocess := True;
            end;

          // ---- before head ----
          gpHtmlImBeforeHead:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then Break;
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'html') then Break;
              EnsureHead;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'head') then
              begin
                ResetStackToHtml;
                Stack.Add(Head);
                Mode := gpHtmlImInHead;
                Break;
              end;
              // implicit head
              ResetStackToHtml;
              Stack.Add(Head);
              Mode := gpHtmlImInHead;
              Reprocess := True;
            end;

          // ---- in head ----
          gpHtmlImInHead:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                // whitespace in head, or character data inside <title>/<style>/<script>/<noscript>/<noframes>
                if IsWhitespaceOnly(T.Data) or (Top.Name = 'title') or (Top.Name = 'style') or
                   (Top.Name = 'script') or (Top.Name = 'noscript') or (Top.Name = 'noframes') then
                begin
                  InsertText(T.Data);
                  Break;
                end;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
              begin
                if (LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
                   (LName = 'link') or (LName = 'meta') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  Break;
                end;
                if (LName = 'title') or (LName = 'style') or (LName = 'script') or
                   (LName = 'noscript') or (LName = 'noframes') or (LName = 'template') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  Break;
                end;
                if LName = 'head' then Break;   // ignore nested <head>
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
              begin
                if (LName = 'title') or (LName = 'style') or (LName = 'script') or
                   (LName = 'noscript') or (LName = 'noframes') or (LName = 'template') then
                begin
                  PopUntil(LName);
                  Break;
                end;
                if LName = 'head' then
                begin
                  CloseHead;
                  Break;
                end;
              end;
              // anything else: close head, reprocess in after-head -> body
              CloseHead;
              Mode := gpHtmlImAfterHead;
              Reprocess := True;
            end;

          // ---- after head ----
          gpHtmlImAfterHead:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then
              begin
                InsertText(T.Data);
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'body') then
              begin
                EnterBody;
                Break;
              end;
              // reprocess in body
              EnterBody;
              Reprocess := True;
            end;

          // ---- in body ----
          gpHtmlImInBody:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Top.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlCData then
              begin
                Top.AppendChild(TGpHtmlNode.Create(gpHtmlCData, '', T.Data));
                Break;
              end;
              ProcInBody(T);
            end;

          // ---- after body ----
          gpHtmlImAfterBody:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then Break;   // ignore ws after body
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Document.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              // anything else: reprocess in body (staged)
              Mode := gpHtmlImInBody;
              EnsureBody;
              if (Stack.Count = 0) or (Top <> Body) then Stack.Add(Body);
              Reprocess := True;
            end;

          // ---- PLAN 23.d: table modes ----
          gpHtmlImInTable:
            ProcInTable(T);
          gpHtmlImInTableBody:
            ProcInTableBody(T);
          gpHtmlImInRow:
            ProcInRow(T);
          gpHtmlImInCell:
            ProcInCell(T);
          gpHtmlImInCaption:
            ProcInCaption(T);
          gpHtmlImInColumnGroup:
            ProcInColumnGroup(T);
          gpHtmlImInColumn:
            ProcInColumn(T);
          gpHtmlImInSelectInTable, gpHtmlImInSelectInTableBody, gpHtmlImInSelectInRow,
          gpHtmlImInSelectInCell:
            ProcInSelectInTable(T);
          gpHtmlImInTemplate:
            ProcInTemplate(T);

          // ---- after after body ----
          gpHtmlImAfterAfterBody, gpHtmlImAfterAfterFrameset:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
              begin
                Document.AppendChild(TGpHtmlNode.Create(gpHtmlComment, '', T.Data));
                Break;
              end;
              Mode := gpHtmlImAfterBody;
              Reprocess := True;
            end;
        end;
      end;
    end;

    while Stack.Count > 0 do Pop;
    EnsureHtml; EnsureHead; EnsureBody;
    Result := Document;
  except
    Document.Free;
    Stack.Free;
    Formatting.Free;
    TemplateModes.Free;
    raise;
  end;
  Stack.Free;
  Formatting.Free;
  TemplateModes.Free;
end;

end.
