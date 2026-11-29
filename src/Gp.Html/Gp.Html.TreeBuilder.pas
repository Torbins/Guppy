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
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Gp.Html.Tokenizer,
  Gp.Html.Entities;

type
  TGpHtmlNodeEnumerator = class;

  TGpHtmlNodeKind = (
    gpHtmlDocument,
    gpHtmlElement,
    gpHtmlText,
    gpHtmlComment,
    gpHtmlDoctype,
    gpHtmlCData,
    gpHtmlDocumentFragment
  );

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
    class function Build(const ASource: string): TGpHtmlNode; static;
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
  if Length(FChildren) = 0 then Result := nil else Result := FChildren[0];
end;

function TGpHtmlNode.LastChild: TGpHtmlNode;
begin
  if Length(FChildren) = 0 then Result := nil else Result := FChildren[High(FChildren)];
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

class function TGpHtmlTreeBuilder.Build(const ASource: string): TGpHtmlNode;
var
  Tokens: TArray<TGpHtmlToken>;
  Document: TGpHtmlNode;
  Stack: TList;
  Current: TGpHtmlNode;
  I, J, TopMatch: Integer;
  Element, Child: TGpHtmlNode;
begin
  Tokens := TGpHtmlTokenizer.Tokenize(ASource);
  Document := TGpHtmlNode.Create(gpHtmlDocument);
  Stack := TList.Create;
  try
    Stack.Add(Document);
    for var T in Tokens do
    begin
      Current := TGpHtmlNode(Stack[Stack.Count - 1]);
      case T.Kind of
        gpHtmlEOF: Break;
        TGpHtmlTokenKind.gpHtmlDoctype:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlDoctype, T.Name, T.Data);
            Document.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlText:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlText, '', TGpHtmlEntities.DecodeText(T.Data));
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
            for I := 0 to Length(Element.FAttributes) - 1 do
              Element.FAttributes[I].Value := TGpHtmlEntities.DecodeAttribute(Element.FAttributes[I].Value);
            Element.FSelfClosing := T.SelfClosing or IsVoidElement(T.Name);
            Current.AppendChild(Element);
            if not Element.FSelfClosing then
              Stack.Add(Element);
          end;
        gpHtmlEndTag:
          begin
            TopMatch := -1;
            for J := Stack.Count - 1 downto 1 do
              if SameText(TGpHtmlNode(Stack[J]).Name, T.Name) then
              begin
                TopMatch := J;
                Break;
              end;
            if TopMatch >= 1 then
            begin
              while Stack.Count - 1 >= TopMatch do
                Stack.Delete(Stack.Count - 1);
            end;
          end;
      end;
    end;
    Result := Document;
  except
    Document.Free;
    raise;
  end;
  Stack.Free;
end;

end.
