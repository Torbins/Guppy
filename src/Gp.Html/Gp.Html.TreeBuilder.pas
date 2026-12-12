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
  Gp.Collections, Gp.Html.Tokenizer;

type
  TGpHtmlNodeEnumerator = class;

  TGpHtmlNodeKind = (gpHtmlDocument, gpHtmlElement, gpHtmlText, gpHtmlComment, gpHtmlDoctype, gpHtmlCData, gpHtmlDocumentFragment, gpHtmlProcessingInstruction);

  TGpHtmlNode = class(TGpTree)
  private
    FKind: TGpHtmlNodeKind;
    FName: string;
    FData: string;
    FAttributes: TArray<TGpHtmlAttribute>;
    FSelfClosing: Boolean;
    FNamespaceURI: string;
    FPublicId: string;
    FSystemId: string;
    FHasPublicId: Boolean;
    FHasSystemId: Boolean;
    function GetChildCount: Integer; inline;
    function GetChild(Index: Integer): TGpHtmlNode; inline;
    function GetChildrenSnapshot: TArray<TGpHtmlNode>;
    function GetParentNode: TGpHtmlNode; inline;
    function GetTextContent: string;
  public
    constructor Create(const AKind: TGpHtmlNodeKind; const AName: string = ''; const AData: string = '');
    function AppendChild(ANode: TGpHtmlNode): TGpHtmlNode;
    function InsertChildAt(ANode: TGpHtmlNode; AIndex: Integer): TGpHtmlNode;
    function RemoveChild(ANode: TGpHtmlNode): TGpHtmlNode;
    procedure Clear;
    function FindAttribute(const AName: string; out AValue: string): Boolean;
    function HasAttribute(const AName: string): Boolean; inline;
    function FirstChild: TGpHtmlNode; inline;
    function LastChild: TGpHtmlNode; inline;
    function GetEnumerator: TGpHtmlNodeEnumerator;
    property Kind: TGpHtmlNodeKind read FKind;
    property Name: string read FName;
    property NamespaceURI: string read FNamespaceURI;
    property Data: string read FData;
    property Attributes: TArray<TGpHtmlAttribute> read FAttributes;
    property Children: TArray<TGpHtmlNode> read GetChildrenSnapshot;
    property Parent: TGpHtmlNode read GetParentNode;
    property ChildCount: Integer read GetChildCount;
    property Child[Index: Integer]: TGpHtmlNode read GetChild; default;
    property TextContent: string read GetTextContent;
    property SelfClosing: Boolean read FSelfClosing;
    // gpHtmlDoctype only: identifiers from the doctype token.
    property PublicId: string read FPublicId;
    property SystemId: string read FSystemId;
    property HasPublicId: Boolean read FHasPublicId;
    property HasSystemId: Boolean read FHasSystemId;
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
    class function BuildTokens(const ATokens: TArray<TGpHtmlToken>): TGpHtmlNode; static;
    // Context-sensitive HTML fragment parsing (24.a): raw-text initial states;
    // in-table / in-select / in-template + in-body insertion modes; synthetic
    // context scaffolding is removed and children are returned in document order.
    class function BuildFragment(const ASource: string; const AContextTagName: string = '';
      const AContextNamespaceURI: string = ''; const AContextEncoding: string = ''): TGpHtmlNode; static;
  end;

implementation

const
  HtmlNS = 'http://www.w3.org/1999/xhtml';
  MathMLNS = 'http://www.w3.org/1998/Math/MathML';
  SvgNS = 'http://www.w3.org/2000/svg';
  XLinkNS = 'http://www.w3.org/1999/xlink';
  XmlNS = 'http://www.w3.org/XML/1998/namespace';
  XmlnsNS = 'http://www.w3.org/2000/xmlns/';

type
  TGpNameAdjustment = record
    FromName: string;
    ToName: string;
  end;

const
  SvgTagAdjustments: array[0..36] of TGpNameAdjustment = (
    (FromName: 'fefunca'; ToName: 'feFuncA'),
    (FromName: 'fefuncb'; ToName: 'feFuncB'),
    (FromName: 'feblend'; ToName: 'feBlend'),
    (FromName: 'feflood'; ToName: 'feFlood'),
    (FromName: 'feturbulence'; ToName: 'feTurbulence'),
    (FromName: 'femergenode'; ToName: 'feMergeNode'),
    (FromName: 'feimage'; ToName: 'feImage'),
    (FromName: 'femerge'; ToName: 'feMerge'),
    (FromName: 'fetile'; ToName: 'feTile'),
    (FromName: 'fecomposite'; ToName: 'feComposite'),
    (FromName: 'altglyphdef'; ToName: 'altGlyphDef'),
    (FromName: 'glyphref'; ToName: 'glyphRef'),
    (FromName: 'fefuncg'; ToName: 'feFuncG'),
    (FromName: 'fediffuselighting'; ToName: 'feDiffuseLighting'),
    (FromName: 'fespecularlighting'; ToName: 'feSpecularLighting'),
    (FromName: 'altglyph'; ToName: 'altGlyph'),
    (FromName: 'clippath'; ToName: 'clipPath'),
    (FromName: 'textpath'; ToName: 'textPath'),
    (FromName: 'altglyphitem'; ToName: 'altGlyphItem'),
    (FromName: 'animatetransform'; ToName: 'animateTransform'),
    (FromName: 'animatemotion'; ToName: 'animateMotion'),
    (FromName: 'fedisplacementmap'; ToName: 'feDisplacementMap'),
    (FromName: 'animatecolor'; ToName: 'animateColor'),
    (FromName: 'fefuncr'; ToName: 'feFuncR'),
    (FromName: 'fecomponenttransfer'; ToName: 'feComponentTransfer'),
    (FromName: 'fegaussianblur'; ToName: 'feGaussianBlur'),
    (FromName: 'foreignobject'; ToName: 'foreignObject'),
    (FromName: 'feoffset'; ToName: 'feOffset'),
    (FromName: 'fespotlight'; ToName: 'feSpotLight'),
    (FromName: 'fepointlight'; ToName: 'fePointLight'),
    (FromName: 'fedistantlight'; ToName: 'feDistantLight'),
    (FromName: 'lineargradient'; ToName: 'linearGradient'),
    (FromName: 'radialgradient'; ToName: 'radialGradient'),
    (FromName: 'fedropshadow'; ToName: 'feDropShadow'),
    (FromName: 'fecolormatrix'; ToName: 'feColorMatrix'),
    (FromName: 'feconvolvematrix'; ToName: 'feConvolveMatrix'),
    (FromName: 'femorphology'; ToName: 'feMorphology')
  );

  SvgAttributeAdjustments: array[0..57] of TGpNameAdjustment = (
    (FromName: 'xchannelselector'; ToName: 'xChannelSelector'),
    (FromName: 'ychannelselector'; ToName: 'yChannelSelector'),
    (FromName: 'calcmode'; ToName: 'calcMode'),
    (FromName: 'specularexponent'; ToName: 'specularExponent'),
    (FromName: 'specularconstant'; ToName: 'specularConstant'),
    (FromName: 'gradienttransform'; ToName: 'gradientTransform'),
    (FromName: 'gradientunits'; ToName: 'gradientUnits'),
    (FromName: 'stddeviation'; ToName: 'stdDeviation'),
    (FromName: 'basefrequency'; ToName: 'baseFrequency'),
    (FromName: 'baseprofile'; ToName: 'baseProfile'),
    (FromName: 'edgemode'; ToName: 'edgeMode'),
    (FromName: 'repeatcount'; ToName: 'repeatCount'),
    (FromName: 'repeatdur'; ToName: 'repeatDur'),
    (FromName: 'spreadmethod'; ToName: 'spreadMethod'),
    (FromName: 'diffuseconstant'; ToName: 'diffuseConstant'),
    (FromName: 'surfacescale'; ToName: 'surfaceScale'),
    (FromName: 'lengthadjust'; ToName: 'lengthAdjust'),
    (FromName: 'targetx'; ToName: 'targetX'),
    (FromName: 'targety'; ToName: 'targetY'),
    (FromName: 'pathlength'; ToName: 'pathLength'),
    (FromName: 'limitingconeangle'; ToName: 'limitingConeAngle'),
    (FromName: 'markerheight'; ToName: 'markerHeight'),
    (FromName: 'markerwidth'; ToName: 'markerWidth'),
    (FromName: 'maskunits'; ToName: 'maskUnits'),
    (FromName: 'markerunits'; ToName: 'markerUnits'),
    (FromName: 'maskcontentunits'; ToName: 'maskContentUnits'),
    (FromName: 'tablevalues'; ToName: 'tableValues'),
    (FromName: 'primitiveunits'; ToName: 'primitiveUnits'),
    (FromName: 'zoomandpan'; ToName: 'zoomAndPan'),
    (FromName: 'kernelmatrix'; ToName: 'kernelMatrix'),
    (FromName: 'kernelunitlength'; ToName: 'kernelUnitLength'),
    (FromName: 'pointsatx'; ToName: 'pointsAtX'),
    (FromName: 'pointsaty'; ToName: 'pointsAtY'),
    (FromName: 'pointsatz'; ToName: 'pointsAtZ'),
    (FromName: 'numoctaves'; ToName: 'numOctaves'),
    (FromName: 'clippathunits'; ToName: 'clipPathUnits'),
    (FromName: 'glyphref'; ToName: 'glyphRef'),
    (FromName: 'keypoints'; ToName: 'keyPoints'),
    (FromName: 'attributename'; ToName: 'attributeName'),
    (FromName: 'attributetype'; ToName: 'attributeType'),
    (FromName: 'startoffset'; ToName: 'startOffset'),
    (FromName: 'keysplines'; ToName: 'keySplines'),
    (FromName: 'preservealpha'; ToName: 'preserveAlpha'),
    (FromName: 'preserveaspectratio'; ToName: 'preserveAspectRatio'),
    (FromName: 'filterunits'; ToName: 'filterUnits'),
    (FromName: 'keytimes'; ToName: 'keyTimes'),
    (FromName: 'patterntransform'; ToName: 'patternTransform'),
    (FromName: 'patternunits'; ToName: 'patternUnits'),
    (FromName: 'patterncontentunits'; ToName: 'patternContentUnits'),
    (FromName: 'stitchtiles'; ToName: 'stitchTiles'),
    (FromName: 'systemlanguage'; ToName: 'systemLanguage'),
    (FromName: 'textlength'; ToName: 'textLength'),
    (FromName: 'requiredfeatures'; ToName: 'requiredFeatures'),
    (FromName: 'requiredextensions'; ToName: 'requiredExtensions'),
    (FromName: 'viewtarget'; ToName: 'viewTarget'),
    (FromName: 'viewbox'; ToName: 'viewBox'),
    (FromName: 'refx'; ToName: 'refX'),
    (FromName: 'refy'; ToName: 'refY')
  );

function AdjustName(const AName: string; const AAdjustments: array of TGpNameAdjustment): string;
begin
  Result := AName;
  for var I := Low(AAdjustments) to High(AAdjustments) do
    if AAdjustments[I].FromName = AName then
      Exit(AAdjustments[I].ToName);
end;

function AdjustSvgTagName(const AName: string): string; inline;
begin
  Result := AdjustName(AName, SvgTagAdjustments);
end;

function AdjustSvgAttributeName(const AName: string): string; inline;
begin
  Result := AdjustName(AName, SvgAttributeAdjustments);
end;

function PrepareForeignAttributes(const ANamespaceURI: string;
  const AAttrs: TArray<TGpHtmlAttribute>): TArray<TGpHtmlAttribute>;
var
  SourceName: string;
begin
  Result := Copy(AAttrs, 0, Length(AAttrs));
  for var I := 0 to High(Result) do
  begin
    SourceName := Result[I].Name;
    Result[I].NamespaceURI := '';
    Result[I].Prefix := '';
    Result[I].LocalName := SourceName;

    if (ANamespaceURI = MathMLNS) and (SourceName = 'definitionurl') then
    begin
      Result[I].Name := 'definitionURL';
      Result[I].LocalName := 'definitionURL';
    end
    else if (ANamespaceURI = SvgNS) then
      Result[I].Name := AdjustSvgAttributeName(SourceName);

    if (SourceName = 'xlink:actuate') or (SourceName = 'xlink:arcrole') or
       (SourceName = 'xlink:href') or (SourceName = 'xlink:role') or
       (SourceName = 'xlink:show') or (SourceName = 'xlink:title') or
       (SourceName = 'xlink:type') then
    begin
      Result[I].NamespaceURI := XLinkNS;
      Result[I].Prefix := 'xlink';
      Result[I].LocalName := Copy(SourceName, Pos(':', SourceName) + 1, MaxInt);
    end
    else if (SourceName = 'xml:lang') or (SourceName = 'xml:space') then
    begin
      Result[I].NamespaceURI := XmlNS;
      Result[I].Prefix := 'xml';
      Result[I].LocalName := Copy(SourceName, Pos(':', SourceName) + 1, MaxInt);
    end
    else if SourceName = 'xmlns' then
    begin
      Result[I].NamespaceURI := XmlnsNS;
      Result[I].Prefix := '';
      Result[I].LocalName := 'xmlns';
    end
    else if SourceName = 'xmlns:xlink' then
    begin
      Result[I].NamespaceURI := XmlnsNS;
      Result[I].Prefix := 'xmlns';
      Result[I].LocalName := 'xlink';
    end
    else if (ANamespaceURI = SvgNS) or (ANamespaceURI = MathMLNS) then
    begin
      // AdjustSvgAttributeName leaves unaffected names unchanged.
      Result[I].LocalName := Result[I].Name;
    end
    else
      Result[I].LocalName := SourceName;
  end;
end;

function IsVoidElement(const Name: string): Boolean; inline;
begin
  Result := (Name = 'area') or (Name = 'base') or (Name = 'br') or (Name = 'col') or
    (Name = 'embed') or (Name = 'hr') or (Name = 'img') or (Name = 'input') or
    (Name = 'link') or (Name = 'meta') or (Name = 'param') or (Name = 'source') or
    (Name = 'track') or (Name = 'wbr');
end;

function NewDoctypeNode(const AToken: TGpHtmlToken): TGpHtmlNode;
begin
  Result := TGpHtmlNode.Create(gpHtmlDoctype, AToken.Name, AToken.Data);
  Result.FPublicId := AToken.PublicId;
  Result.FSystemId := AToken.SystemId;
  Result.FHasPublicId := AToken.HasPublicId;
  Result.FHasSystemId := AToken.HasSystemId;
end;

{ Comment-node creation shared with processing-instruction tokens:
  insertion modes handle PI tokens like comments, at the same location. }
function NewCommentOrPiNode(const AToken: TGpHtmlToken): TGpHtmlNode;
begin
  if AToken.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction then
    Result := TGpHtmlNode.Create(gpHtmlProcessingInstruction, AToken.Name, AToken.Data)
  else
    Result := TGpHtmlNode.Create(gpHtmlComment, '', AToken.Data);
end;

function FindFirstNamed(const ANode: TGpHtmlNode; const AName: string): TGpHtmlNode;
begin
  Result := nil;
  if ANode = nil then Exit;
  if (ANode.Kind = gpHtmlElement) and SameText(ANode.Name, AName) then Exit(ANode);
  for var C in ANode do
  begin
    Result := FindFirstNamed(C, AName);
    if Result <> nil then Exit;
  end;
end;

constructor TGpHtmlNode.Create(const AKind: TGpHtmlNodeKind; const AName: string; const AData: string);
begin
  inherited Create;
  FKind := AKind;
  FName := AName;
  FData := AData;
  FAttributes := nil;
  FSelfClosing := False;
  FNamespaceURI := '';
  if FKind = gpHtmlElement then
    FNamespaceURI := HtmlNS;
end;

procedure TGpHtmlNode.Clear;
begin
  BaseClear;
end;

function TGpHtmlNode.AppendChild(ANode: TGpHtmlNode): TGpHtmlNode;
begin
  if ANode = nil then
    Exit(nil);
  BaseAddChild(ANode);
  Result := ANode;
end;

function TGpHtmlNode.InsertChildAt(ANode: TGpHtmlNode; AIndex: Integer): TGpHtmlNode;
begin
  if ANode = nil then
    Exit(nil);
  BaseInsertChildAt(ANode, AIndex);
  Result := ANode;
end;

function TGpHtmlNode.RemoveChild(ANode: TGpHtmlNode): TGpHtmlNode;
var
  I: Integer;
begin
  Result := nil;
  I := BaseChildIndex(ANode);
  if I < 0 then
    Exit;
  Result := BaseRemoveChildAt(I) as TGpHtmlNode;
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
  Result := BaseChildCount;
end;

function TGpHtmlNode.GetChild(Index: Integer): TGpHtmlNode;
begin
  Result := BaseChild(Index) as TGpHtmlNode;
end;

function TGpHtmlNode.GetChildrenSnapshot: TArray<TGpHtmlNode>;
var
  I, N: Integer;
begin
  N := BaseChildCount;
  SetLength(Result, N);
  for I := 0 to N - 1 do
    Result[I] := BaseChild(I) as TGpHtmlNode;
end;

function TGpHtmlNode.GetParentNode: TGpHtmlNode;
begin
  Result := BaseParent as TGpHtmlNode;
end;

function TGpHtmlNode.FirstChild: TGpHtmlNode;
begin
  if BaseChildCount = 0 then
    Result := nil
  else
    Result := BaseChild(0) as TGpHtmlNode;
end;

function TGpHtmlNode.LastChild: TGpHtmlNode;
begin
  if BaseChildCount = 0 then
    Result := nil
  else
    Result := BaseChild(BaseChildCount - 1) as TGpHtmlNode;
end;

function TGpHtmlNode.GetEnumerator: TGpHtmlNodeEnumerator;
begin
  Result := TGpHtmlNodeEnumerator.Create(GetChildrenSnapshot);
end;

function TGpHtmlNode.GetTextContent: string;
var
  I: Integer;
begin
  Result := '';
  if FKind = gpHtmlText then
    Exit(FData);
  if FKind = TGpHtmlNodeKind.gpHtmlCData then
    Exit(FData);
  for I := 0 to BaseChildCount - 1 do
    Result := Result + (BaseChild(I) as TGpHtmlNode).TextContent;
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

function IsRawTextFragmentContext(const AName: string): Boolean; inline;
begin
  Result :=
    (AName = 'title') or (AName = 'textarea') or
    (AName = 'style') or (AName = 'xmp') or (AName = 'iframe') or
    (AName = 'noembed') or (AName = 'noframes') or
    (AName = 'script') or (AName = 'plaintext');
end;

function TokenizeSource(const ASource: string): TArray<TGpHtmlToken>;
var
  Tokenizer: TGpHtmlTokenizer;
begin
  Tokenizer.Reset;
  Result := Tokenizer.Feed(ASource);
  for var T in Tokenizer.EOF do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
  end;
end;

function BuildFragmentTemplate(const ASource: string): TGpHtmlNode;
var
  SourceTokens: TArray<TGpHtmlToken>;
  Tokens: TArray<TGpHtmlToken>;
  Built, ContextRoot: TGpHtmlNode;
  EOFToken: TGpHtmlToken;
  TemplateDepth: Integer;

  procedure AddToken(const AToken: TGpHtmlToken);
  begin
    SetLength(Tokens, Length(Tokens) + 1);
    Tokens[High(Tokens)] := AToken;
  end;

begin
  Result := TGpHtmlNode.Create(gpHtmlDocument);
  SourceTokens := TokenizeSource(ASource);
  TemplateDepth := 0;

  AddToken(TGpHtmlToken.StartTag('body', nil, False));
  AddToken(TGpHtmlToken.StartTag('template', nil, False));
  for var T in SourceTokens do
  begin
    if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Continue;
    // Fragment case: a source <frameset> start tag is ignored.
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(T.Name, 'frameset') then
      Continue;
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(T.Name, 'template') then
    begin
      Inc(TemplateDepth);
      AddToken(T);
      Continue;
    end;
    if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(T.Name, 'template') then
    begin
      if TemplateDepth = 0 then Continue;   // would close only the synthetic context
      Dec(TemplateDepth);
      AddToken(T);
      Continue;
    end;
    AddToken(T);
  end;
  AddToken(TGpHtmlToken.EndTag('template'));
  EOFToken := TGpHtmlToken.Text('');
  EOFToken.Kind := TGpHtmlTokenKind.gpHtmlEOF;
  AddToken(EOFToken);

  Built := TGpHtmlTreeBuilder.BuildTokens(Tokens);
  try
    ContextRoot := FindFirstNamed(Built, 'template');
    if ContextRoot <> nil then
      while ContextRoot.ChildCount > 0 do
      begin
        var C := ContextRoot.Child[0];
        ContextRoot.RemoveChild(C);
        Result.AppendChild(C);
      end;
  finally
    Built.Free;
  end;
end;

function BuildFragmentFull(const ASource, APrefix, ASuffix, AContextTagName: string): TGpHtmlNode;
var
  Built: TGpHtmlNode;
  ContextRoot: TGpHtmlNode;
  PrefixTokens, SourceTokens, FilteredSourceTokens, SuffixTokens, Tokens: TArray<TGpHtmlToken>;
  EOFToken: TGpHtmlToken;
  ProtectedNames: TArray<string>;
  ProtectedDepths: TArray<Integer>;

  procedure AddFiltered(const AToken: TGpHtmlToken);
  begin
    SetLength(FilteredSourceTokens, Length(FilteredSourceTokens) + 1);
    FilteredSourceTokens[High(FilteredSourceTokens)] := AToken;
  end;

  function ProtectedIndex(const AName: string): Integer;
  var
    Name: string;
  begin
    Name := LowerCase(AName);
    for var I := 0 to High(ProtectedNames) do
      if ProtectedNames[I] = Name then Exit(I);
    Result := -1;
  end;

  procedure AddProtectedName(const AName: string);
  var
    Name: string;
  begin
    Name := LowerCase(AName);
    if ProtectedIndex(Name) >= 0 then Exit;
    SetLength(ProtectedNames, Length(ProtectedNames) + 1);
    ProtectedNames[High(ProtectedNames)] := Name;
    SetLength(ProtectedDepths, Length(ProtectedDepths) + 1);
    ProtectedDepths[High(ProtectedDepths)] := 0;
  end;

  procedure AddToken(const AToken: TGpHtmlToken);
  begin
    SetLength(Tokens, Length(Tokens) + 1);
    Tokens[High(Tokens)] := AToken;
  end;

  procedure AppendTokens(const AInput: TArray<TGpHtmlToken>);
  begin
    for var T in AInput do
      if T.Kind <> TGpHtmlTokenKind.gpHtmlEOF then
        AddToken(T);
  end;

begin
  Result := TGpHtmlNode.Create(gpHtmlDocument);
  PrefixTokens := TokenizeSource(APrefix);
  SourceTokens := TokenizeSource(ASource);
  SuffixTokens := TokenizeSource(ASuffix);
  FilteredSourceTokens := nil;
  for var P in PrefixTokens do
    if P.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
      AddProtectedName(P.Name);
  for var T in SourceTokens do
  begin
    if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Continue;
    // Fragment case: a source <frameset> start tag is ignored.
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(T.Name, 'frameset') then
      Continue;
    var PI := ProtectedIndex(T.Name);
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (PI >= 0) and
       SameText(AContextTagName, 'table') and SameText(T.Name, 'table') and
       (ProtectedDepths[PI] = 0) then
      Continue;   // a source <table> in a table fragment context is ignored
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (PI >= 0) then
    begin
      Inc(ProtectedDepths[PI]);
      AddFiltered(T);
      Continue;
    end;
    if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (PI >= 0) then
    begin
      if ProtectedDepths[PI] = 0 then Continue;   // would close only synthetic scaffolding
      Dec(ProtectedDepths[PI]);
      AddFiltered(T);
      Continue;
    end;
    AddFiltered(T);
  end;
  AppendTokens(PrefixTokens);
  AppendTokens(FilteredSourceTokens);
  AppendTokens(SuffixTokens);
  EOFToken := TGpHtmlToken.Text('');
  EOFToken.Kind := TGpHtmlTokenKind.gpHtmlEOF;
  AddToken(EOFToken);

  Built := TGpHtmlTreeBuilder.BuildTokens(Tokens);
  try
    ContextRoot := FindFirstNamed(Built, AContextTagName);
    if ContextRoot <> nil then
    begin
      if SameText(AContextTagName, 'select') then
      begin
        // Re-dispatch can close the synthetic select and insert output into its
        // parent. Return in-context and re-dispatched output in document order.
        if ContextRoot.Parent <> nil then
        begin
          var ContextParent := ContextRoot.Parent;
          var ParentChildren := ContextParent.Children;
          for var C in ParentChildren do
            if C = ContextRoot then
            begin
              while ContextRoot.ChildCount > 0 do
              begin
                var InnerChild := ContextRoot.Child[0];
                ContextRoot.RemoveChild(InnerChild);
                Result.AppendChild(InnerChild);
              end;
            end
            else
              Result.AppendChild(C);
        end
        else
          while ContextRoot.ChildCount > 0 do
          begin
            var InnerChild := ContextRoot.Child[0];
            ContextRoot.RemoveChild(InnerChild);
            Result.AppendChild(InnerChild);
          end;
      end
      else
      begin
        // Foster-parented table output can be inserted before the synthetic
        // table, rather than inside ContextRoot. It precedes ContextRoot's output.
        // (Only when the scaffolding actually contained a table element.)
        var TableRoot: TGpHtmlNode := nil;
        if ProtectedIndex('table') >= 0 then
          TableRoot := FindFirstNamed(Built, 'table');
        if TableRoot <> nil then
        begin
          var TableParent := TableRoot.Parent;
          if TableParent <> nil then
          begin
            var TablePos := -1;
            for var I := 0 to TableParent.ChildCount - 1 do
              if TableParent.Child[I] = TableRoot then
              begin
                TablePos := I;
                Break;
              end;
            if TablePos > 0 then
            begin
              var Fostered: TArray<TGpHtmlNode>;
              for var I := 0 to TablePos - 1 do
              begin
                SetLength(Fostered, Length(Fostered) + 1);
                Fostered[High(Fostered)] := TableParent.Child[I];
              end;
              for var C in Fostered do
                Result.AppendChild(C);
            end;
          end;
        end;
        while ContextRoot.ChildCount > 0 do
        begin
          var C := ContextRoot.Child[0];
          ContextRoot.RemoveChild(C);
          Result.AppendChild(C);
        end;
      end;
    end;
  finally
    Built.Free;
  end;
end;

function TokenizeFragmentSource(const ASource: string; const AContextTagName: string): TArray<TGpHtmlToken>;
var
  ContextName, Synthetic: string;
  Wrapped: TArray<TGpHtmlToken>;
  EOFToken: TGpHtmlToken;
  I: Integer;

  procedure AddToken(const AToken: TGpHtmlToken);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := AToken;
  end;

begin
  Result := nil;
  ContextName := LowerCase(AContextTagName);
  if not IsRawTextFragmentContext(ContextName) then
    Exit(TokenizeSource(ASource));

  // Reuse the tokenizer's content-model states by supplying the real context
  // start tag. The synthetic start/end tags are removed from the returned tokens.
  Synthetic := '<' + ContextName + '>' + ASource;
  if ContextName <> 'plaintext' then
    Synthetic := Synthetic + '</' + ContextName + '>';

  Wrapped := TokenizeSource(Synthetic);
  I := 0;
  while I < Length(Wrapped) do
  begin
    if (Wrapped[I].Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(Wrapped[I].Name, ContextName) then
    begin
      Inc(I);
      Break;
    end;
    Inc(I);
  end;

  while I < Length(Wrapped) do
  begin
    if Wrapped[I].Kind = TGpHtmlTokenKind.gpHtmlEOF then Break;
    if (Wrapped[I].Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(Wrapped[I].Name, ContextName) then Break;
    AddToken(Wrapped[I]);
    Inc(I);
  end;

  EOFToken := TGpHtmlToken.Text('');
  EOFToken.Kind := TGpHtmlTokenKind.gpHtmlEOF;
  AddToken(EOFToken);
end;

function BuildFragmentForeign(const ASource, AContextTagName, AContextNamespaceURI,
  AContextEncoding: string): TGpHtmlNode;
var
  Built, ContextRoot: TGpHtmlNode;
  ContextName, Prefix, Suffix, RootName, SyntheticSource, ContextAttributes, EscapedEncoding: string;
begin
  Result := TGpHtmlNode.Create(gpHtmlDocument);
  ContextName := LowerCase(AContextTagName);
  if AContextNamespaceURI = MathMLNS then
    RootName := 'math'
  else
    RootName := 'svg';
  if ContextName = '' then
    ContextName := RootName;
  ContextAttributes := '';
  if (ContextName = 'annotation-xml') and (AContextEncoding <> '') then
  begin
    EscapedEncoding := StringReplace(AContextEncoding, '&', '&amp;', [rfReplaceAll]);
    EscapedEncoding := StringReplace(EscapedEncoding, '"', '&quot;', [rfReplaceAll]);
    ContextAttributes := ' encoding="' + EscapedEncoding + '"';
  end;
  if ContextName = RootName then
  begin
    Prefix := '<' + RootName + '>';
    Suffix := '</' + RootName + '>';
  end
  else
  begin
    Prefix := '<' + RootName + '><' + ContextName + ContextAttributes + '>';
    Suffix := '</' + ContextName + '></' + RootName + '>';
  end;
  SyntheticSource := '<body>' + Prefix + ASource + Suffix + '</body>';
  Built := TGpHtmlTreeBuilder.BuildTokens(TokenizeSource(SyntheticSource));
  try
    ContextRoot := FindFirstNamed(Built, ContextName);
    if ContextRoot <> nil then
      while ContextRoot.ChildCount > 0 do
      begin
        var C := ContextRoot.Child[0];
        ContextRoot.RemoveChild(C);
        Result.AppendChild(C);
      end;
  finally
    Built.Free;
  end;
end;

class function TGpHtmlTreeBuilder.BuildFragment(const ASource: string; const AContextTagName: string;
  const AContextNamespaceURI: string; const AContextEncoding: string): TGpHtmlNode;
var
  Tokens: TArray<TGpHtmlToken>;
  Document, ContextRoot: TGpHtmlNode;
  Stack: TList;

  Current: TGpHtmlNode;
  J, TopMatch, FragBase: Integer;
  Element, Child: TGpHtmlNode;
  SyntheticTokens: TArray<TGpHtmlToken>;
  DivDepth: Integer;
  ContextName: string;

  procedure AddSynthetic(const AToken: TGpHtmlToken);
  begin
    SetLength(SyntheticTokens, Length(SyntheticTokens) + 1);
    SyntheticTokens[High(SyntheticTokens)] := AToken;
  end;

begin
  ContextName := LowerCase(AContextTagName);

  if (AContextNamespaceURI = SvgNS) or (AContextNamespaceURI = MathMLNS) then
    Exit(BuildFragmentForeign(ASource, ContextName, AContextNamespaceURI, AContextEncoding));

  // Fragment contexts handled by the full insertion-mode machinery. Synthetic
  // ancestors/context tags are removed; only their parsed children are returned.
  if ContextName = 'select' then
    Exit(BuildFragmentFull(ASource, '<select>', '</select>', 'select'));
  if ContextName = 'template' then
    Exit(BuildFragmentTemplate(ASource));
  if ContextName = 'table' then
    Exit(BuildFragmentFull(ASource, '<table>', '</table>', 'table'));
  if ContextName = 'caption' then
    Exit(BuildFragmentFull(ASource, '<table><caption>', '</caption></table>', 'caption'));
  if ContextName = 'colgroup' then
    Exit(BuildFragmentFull(ASource, '<table><colgroup>', '</colgroup></table>', 'colgroup'));
  if (ContextName = 'tbody') or (ContextName = 'thead') or (ContextName = 'tfoot') then
    Exit(BuildFragmentFull(ASource, '<table><' + ContextName + '>', '</' + ContextName + '></table>', ContextName));
  if ContextName = 'tr' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr>', '</tr></tbody></table>', 'tr'));
  if ContextName = 'td' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr><td>', '</td></tr></tbody></table>', 'td'));
  if ContextName = 'th' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr><th>', '</th></tr></tbody></table>', 'th'));
  // body/head/html contexts need the real insertion-mode machinery (the
  // simple loop below would materialize the source's own body/html tags).
  if (ContextName = 'body') or (ContextName = 'head') or (ContextName = 'html') then
    Exit(BuildFragmentFull(ASource, '<' + ContextName + '>', '</' + ContextName + '>', ContextName));

  Tokens := TokenizeFragmentSource(ASource, AContextTagName);
  if ContextName = 'div' then
  begin
    // In-body fragment contexts share the document insertion-mode machinery.
    // A synthetic <div> supplies the context; its children are returned, not it.
    Result := TGpHtmlNode.Create(gpHtmlDocument);
    SyntheticTokens := nil;
    DivDepth := 0;
    AddSynthetic(TGpHtmlToken.StartTag('div', nil, False));
    for var Tok in Tokens do
    begin
      if Tok.Kind = TGpHtmlTokenKind.gpHtmlEOF then Continue;
      // Fragment case: a source <frameset> start tag is ignored (the
      // in-body frameset rules require a body element second on the stack).
      if (Tok.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(Tok.Name, 'frameset') then
        Continue;
      if (Tok.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(Tok.Name, 'div') then
      begin
        AddSynthetic(Tok);
        if not Tok.SelfClosing then Inc(DivDepth);
        Continue;
      end;
      if (Tok.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(Tok.Name, 'div') then
      begin
        if DivDepth = 0 then Continue;   // would close only the synthetic root
        Dec(DivDepth);
        AddSynthetic(Tok);
        Continue;
      end;
      AddSynthetic(Tok);
    end;
    AddSynthetic(TGpHtmlToken.EndTag('div'));
    var EOFToken := TGpHtmlToken.Text('');
    EOFToken.Kind := TGpHtmlTokenKind.gpHtmlEOF;
    AddSynthetic(EOFToken);

    Document := BuildTokens(SyntheticTokens);
    try
      ContextRoot := FindFirstNamed(Document, 'div');
      if ContextRoot <> nil then
        while ContextRoot.ChildCount > 0 do
        begin
          Child := ContextRoot.Child[0];
          ContextRoot.RemoveChild(Child);
          Result.AppendChild(Child);
        end;
    finally
      Document.Free;
    end;
    Exit;
  end;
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
            Child := NewDoctypeNode(T);
            Document.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlText:
          begin
            Child := TGpHtmlNode.Create(TGpHtmlNodeKind.gpHtmlText, '',
              StringReplace(T.Data, #0, '', [rfReplaceAll]));
            Current.AppendChild(Child);
          end;
        TGpHtmlTokenKind.gpHtmlComment, TGpHtmlTokenKind.gpHtmlProcessingInstruction:
          begin
            Child := NewCommentOrPiNode(T);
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
      while ContextRoot.ChildCount > 0 do
      begin
        var C := ContextRoot.Child[0];   // move in original order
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
    gpHtmlImInFrameset, gpHtmlImAfterFrameset, gpHtmlImAfterAfterFrameset,
    // PLAN 23.d: table insertion modes + foster parenting
    gpHtmlImInTable, gpHtmlImInTableBody, gpHtmlImInRow, gpHtmlImInCell,
    gpHtmlImInCaption, gpHtmlImInColumnGroup, gpHtmlImInColumn,
    // PLAN 24.a: in-select + in-select-in-table fragment insertion modes
    gpHtmlImInSelect,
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
    (Name = 'h6') or (Name = 'header') or (Name = 'hgroup') or (Name = 'hr') or (Name = 'listing') or
    (Name = 'main') or (Name = 'menu') or (Name = 'nav') or (Name = 'ol') or (Name = 'p') or
    (Name = 'pre') or (Name = 'search') or (Name = 'section') or (Name = 'summary') or (Name = 'table') or
    (Name = 'ul') or (Name = 'xmp');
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
begin
  Result := BuildTokens(TokenizeSource(ASource));
end;

class function TGpHtmlTreeBuilder.BuildTokens(const ATokens: TArray<TGpHtmlToken>): TGpHtmlNode;
var
  Tokens: TArray<TGpHtmlToken>;
  Document, Html, Head, Body, Element, Child, Match: TGpHtmlNode;
  Stack: TList;
  Formatting: TList;   // PLAN 23.c
  Mode: TGpHtmlInsertionMode;
  TemplateModes: TList<TGpHtmlInsertionMode>;  // PLAN 23.e: mode saved per open <template> level
  FramesetOk: Boolean;   // WHATWG frameset-ok flag (initially "ok")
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

  // Default-scope search for a ruby element (template is a scope boundary).
  function HasRubyInScope: Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := TGpHtmlNode(Stack[J]);
      if N.Name = 'ruby' then Exit(True);
      if (N.Name = 'applet') or (N.Name = 'caption') or (N.Name = 'html') or
         (N.Name = 'table') or (N.Name = 'td') or (N.Name = 'th') or
         (N.Name = 'marquee') or (N.Name = 'object') or (N.Name = 'template') then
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
    for var I := 0 to High(Element.FAttributes) do
      if Element.FAttributes[I].LocalName = '' then
        Element.FAttributes[I].LocalName := Element.FAttributes[I].Name;
    Element.FSelfClosing := ASelfClosing or IsVoidElement(AName);
    Top.AppendChild(Element);
    if not Element.FSelfClosing then
      Stack.Add(Element);
  end;

  // HTML tree-construction dispatcher: choose HTML vs foreign insertion.
  function IsMathMLTextIntegrationPoint(const ANode: TGpHtmlNode): Boolean;
  begin
    Result := (ANode <> nil) and (ANode.FNamespaceURI = MathMLNS) and
      ((ANode.Name = 'mi') or (ANode.Name = 'mo') or (ANode.Name = 'mn') or
       (ANode.Name = 'ms') or (ANode.Name = 'mtext'));
  end;

  function FindAttributeValue(const ANode: TGpHtmlNode; const AName: string; out AValue: string): Boolean;
  begin
    AValue := '';
    if ANode = nil then Exit(False);
    for var A in ANode.FAttributes do
      if A.Name = AName then
      begin
        AValue := A.Value;
        Exit(True);
      end;
    Result := False;
  end;

  function IsHtmlIntegrationPoint(const ANode: TGpHtmlNode): Boolean;
  var
    Encoding: string;
  begin
    Result := False;
    if ANode = nil then Exit;
    if ANode.FNamespaceURI = SvgNS then
      Exit((ANode.Name = 'foreignObject') or (ANode.Name = 'desc') or (ANode.Name = 'title'));
    if ANode.FNamespaceURI <> MathMLNS then Exit;
    if ANode.Name = 'annotation-xml' then
    begin
      if FindAttributeValue(ANode, 'encoding', Encoding) then
        Result := SameText(Encoding, 'text/html') or SameText(Encoding, 'application/xhtml+xml');
    end;
  end;

  function ShouldProcessInHTML(const AT: TGpHtmlToken): Boolean;
  var
    CurrentNode: TGpHtmlNode;
  begin
    Result := True;
    if Stack.Count = 0 then Exit;
    CurrentNode := TGpHtmlNode(Stack[Stack.Count - 1]);
    if (CurrentNode = nil) or (CurrentNode.FNamespaceURI = HtmlNS) then Exit;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlEOF then Exit;

    if IsMathMLTextIntegrationPoint(CurrentNode) then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
      begin
        if (AT.Name <> 'mglyph') and (AT.Name <> 'malignmark') then Exit;
      end
      else if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
        Exit;
    end;

    if (CurrentNode.FNamespaceURI = MathMLNS) and (CurrentNode.Name = 'annotation-xml') and
       (AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (AT.Name = 'svg') then
      Exit;

    if IsHtmlIntegrationPoint(CurrentNode) then
      if (AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag) or (AT.Kind = TGpHtmlTokenKind.gpHtmlText) then
        Exit;

    Result := False;
  end;

  function IsForeignBreakoutStartTag(const AT: TGpHtmlToken): Boolean;
  begin
    Result := False;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then Exit;
    if (AT.Name = 'b') or (AT.Name = 'big') or (AT.Name = 'blockquote') or
       (AT.Name = 'body') or (AT.Name = 'br') or (AT.Name = 'center') or
       (AT.Name = 'code') or (AT.Name = 'dd') or (AT.Name = 'div') or
       (AT.Name = 'dl') or (AT.Name = 'dt') or (AT.Name = 'em') or
       (AT.Name = 'embed') or (AT.Name = 'h1') or (AT.Name = 'h2') or
       (AT.Name = 'h3') or (AT.Name = 'h4') or (AT.Name = 'h5') or
       (AT.Name = 'h6') or (AT.Name = 'head') or (AT.Name = 'hr') or
       (AT.Name = 'i') or (AT.Name = 'img') or (AT.Name = 'li') or
       (AT.Name = 'listing') or (AT.Name = 'menu') or (AT.Name = 'meta') or
       (AT.Name = 'nobr') or (AT.Name = 'ol') or (AT.Name = 'p') or
       (AT.Name = 'pre') or (AT.Name = 'ruby') or (AT.Name = 's') or
       (AT.Name = 'small') or (AT.Name = 'span') or (AT.Name = 'strong') or
       (AT.Name = 'strike') or (AT.Name = 'sub') or (AT.Name = 'sup') or
       (AT.Name = 'table') or (AT.Name = 'tt') or (AT.Name = 'u') or
       (AT.Name = 'ul') or (AT.Name = 'var') then
      Exit(True);
    if AT.Name = 'font' then
      for var A in AT.Attributes do
        if (A.Name = 'color') or (A.Name = 'face') or (A.Name = 'size') then
          Exit(True);
  end;

  procedure PopForeignContentToHtml;
  var
    CurrentNode: TGpHtmlNode;
  begin
    while Stack.Count > 0 do
    begin
      CurrentNode := TGpHtmlNode(Stack[Stack.Count - 1]);
      if CurrentNode = nil then
      begin
        Pop;
        Continue;
      end;
      if (CurrentNode.FNamespaceURI = HtmlNS) or IsMathMLTextIntegrationPoint(CurrentNode) or
         IsHtmlIntegrationPoint(CurrentNode) then
        Break;
      Pop;
    end;
  end;

  procedure InsertText(const AData: string); forward;
  procedure InsertForeignElement(const ANamespaceURI, AName: string;
    const AAttrs: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean;
    const AFosterParent: Boolean = False); forward;

  function ProcForeignContent(const AT: TGpHtmlToken): Boolean; // True: reprocess in HTML
  var
    J: Integer;
    CurrentNode, Node: TGpHtmlNode;
    CurrentNamespace, EndName: string;
    Data: string;
  begin
    Result := False;
    case AT.Kind of
      TGpHtmlTokenKind.gpHtmlText:
        begin
          Data := StringReplace(AT.Data, #0, #$FFFD, [rfReplaceAll]);
          InsertText(Data);
        end;
      TGpHtmlTokenKind.gpHtmlComment, TGpHtmlTokenKind.gpHtmlProcessingInstruction:
        Top.AppendChild(NewCommentOrPiNode(AT));
      TGpHtmlTokenKind.gpHtmlDoctype:
        ; // ignored in foreign content
      TGpHtmlTokenKind.gpHtmlCData:
        InsertText(StringReplace(AT.Data, #0, #$FFFD, [rfReplaceAll]));
      TGpHtmlTokenKind.gpHtmlStartTag:
        begin
          if IsForeignBreakoutStartTag(AT) then
          begin
            PopForeignContentToHtml;
            Exit(True);
          end;
          CurrentNode := TGpHtmlNode(Stack[Stack.Count - 1]);
          CurrentNamespace := CurrentNode.FNamespaceURI;
          InsertForeignElement(CurrentNamespace, AT.Name, AT.Attributes, AT.SelfClosing);
        end;
      TGpHtmlTokenKind.gpHtmlEndTag:
        begin
          EndName := LowerCase(AT.Name);
          J := Stack.Count - 1;
          while J >= 0 do
          begin
            Node := TGpHtmlNode(Stack[J]);
            if LowerCase(Node.Name) = EndName then
            begin
              while Stack.Count - 1 >= J do Pop;
              Exit;
            end;
            if Node.FNamespaceURI = HtmlNS then
              Exit(True); // reprocess in HTML insertion mode
            Dec(J);
          end;
        end;
    end;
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

  // ---------- PLAN 23.c: active formatting + adoption agency ----------
  procedure FosterParentNode(const ANode: TGpHtmlNode); forward;

  procedure InsertForeignElement(const ANamespaceURI, AName: string;
    const AAttrs: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean;
    const AFosterParent: Boolean);
  var
    LocalName: string;
  begin
    LocalName := AName;
    if ANamespaceURI = SvgNS then
      LocalName := AdjustSvgTagName(LocalName);
    Element := TGpHtmlNode.Create(gpHtmlElement, LocalName);
    Element.FNamespaceURI := ANamespaceURI;
    Element.FAttributes := PrepareForeignAttributes(ANamespaceURI, AAttrs);
    Element.FSelfClosing := ASelfClosing;
    if AFosterParent then
      FosterParentNode(Element)
    else
      Top.AppendChild(Element);
    if not Element.FSelfClosing then
      Stack.Add(Element);
  end;

  function IsFormattingElement(const AName: string): Boolean;
  begin
    Result := (AName = 'a') or (AName = 'b') or (AName = 'big') or (AName = 'code') or
      (AName = 'em') or (AName = 'font') or (AName = 'i') or (AName = 'nobr') or
      (AName = 's') or (AName = 'small') or (AName = 'strike') or (AName = 'strong') or
      (AName = 'tt') or (AName = 'u');
  end;

  function IsSpecialElement(const AName: string): Boolean;
  begin
    Result :=
      (AName = 'address') or (AName = 'applet') or (AName = 'area') or (AName = 'article') or
      (AName = 'aside') or (AName = 'base') or (AName = 'basefont') or (AName = 'bgsound') or
      (AName = 'blockquote') or (AName = 'body') or (AName = 'br') or (AName = 'button') or
      (AName = 'caption') or (AName = 'center') or (AName = 'col') or (AName = 'colgroup') or
      (AName = 'dd') or (AName = 'details') or (AName = 'dialog') or (AName = 'dir') or
      (AName = 'div') or (AName = 'dl') or (AName = 'dt') or (AName = 'embed') or
      (AName = 'fieldset') or (AName = 'figcaption') or (AName = 'figure') or (AName = 'footer') or
      (AName = 'form') or (AName = 'frame') or (AName = 'frameset') or (AName = 'h1') or
      (AName = 'h2') or (AName = 'h3') or (AName = 'h4') or (AName = 'h5') or (AName = 'h6') or
      (AName = 'head') or (AName = 'header') or (AName = 'hgroup') or (AName = 'hr') or
      (AName = 'html') or (AName = 'iframe') or (AName = 'img') or (AName = 'input') or
      (AName = 'keygen') or (AName = 'li') or (AName = 'link') or (AName = 'listing') or
      (AName = 'main') or (AName = 'marquee') or (AName = 'menu') or (AName = 'meta') or
      (AName = 'nav') or (AName = 'nobr') or (AName = 'noembed') or (AName = 'noframes') or
      (AName = 'noscript') or (AName = 'object') or (AName = 'ol') or (AName = 'p') or
      (AName = 'param') or (AName = 'plaintext') or (AName = 'pre') or (AName = 'script') or
      (AName = 'search') or (AName = 'section') or (AName = 'select') or (AName = 'source') or
      (AName = 'style') or (AName = 'summary') or (AName = 'table') or (AName = 'tbody') or
      (AName = 'td') or (AName = 'template') or (AName = 'textarea') or (AName = 'tfoot') or
      (AName = 'th') or (AName = 'thead') or (AName = 'title') or (AName = 'tr') or
      (AName = 'track') or (AName = 'ul') or (AName = 'wbr') or (AName = 'xmp');
  end;

  function IsScopeBoundary(const AName: string): Boolean;
  begin
    Result := (AName = 'applet') or (AName = 'caption') or (AName = 'html') or
      (AName = 'table') or (AName = 'td') or (AName = 'th') or (AName = 'marquee') or
      (AName = 'object') or (AName = 'select') or (AName = 'template');
  end;

  function IsFosterParentingParent(const AName: string): Boolean;
  begin
    Result := (AName = 'table') or (AName = 'tbody') or (AName = 'tfoot') or
      (AName = 'thead') or (AName = 'tr');
  end;

  function FindInStack(const ANode: TGpHtmlNode): Integer;
  var
    J: Integer;
  begin
    Result := -1;
    for J := Stack.Count - 1 downto 0 do
      if TGpHtmlNode(Stack[J]) = ANode then
        Exit(J);
  end;

  function FindInFormattingList(const ANode: TGpHtmlNode): Integer;
  var
    J: Integer;
  begin
    Result := -1;
    if ANode = nil then Exit;
    for J := Formatting.Count - 1 downto 0 do
      if Formatting[J] = ANode then
        Exit(J);
  end;

  function FindFormattingBeforeMarker(const AName: string): Integer;
  var
    J: Integer;
    Node: TGpHtmlNode;
  begin
    Result := -1;
    for J := Formatting.Count - 1 downto 0 do
    begin
      Node := TGpHtmlNode(Formatting[J]);
      if Node = nil then Exit;
      if Node.Name = AName then
        Exit(J);
    end;
  end;

  procedure InsertMarker;
  begin
    Formatting.Add(nil);
  end;

  procedure ClearActiveFormattingToMarker;
  begin
    while Formatting.Count > 0 do
    begin
      var Node := TGpHtmlNode(Formatting[Formatting.Count - 1]);
      Formatting.Delete(Formatting.Count - 1);
      if Node = nil then Exit;
    end;
  end;

  function FindTemplateInStack: Integer;
  var
    J: Integer;
  begin
    Result := -1;
    for J := Stack.Count - 1 downto 0 do
      if TGpHtmlNode(Stack[J]).Name = 'template' then
        Exit(J);
  end;

  function ElementInStackAboveTemplate(const AName: string): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := Stack.Count - 1 downto 0 do
    begin
      if TGpHtmlNode(Stack[J]).Name = 'template' then Break;
      if TGpHtmlNode(Stack[J]).Name = AName then Exit(True);
    end;
  end;

  // WHATWG "in head" template start-tag rules, shared by every insertion
  // mode that can start a template: save the current mode on the template
  // mode stack, insert the element with an active-formatting marker, and
  // switch to "in template".
  procedure EnterTemplate(const AToken: TGpHtmlToken);
  begin
    TemplateModes.Add(Mode);
    InsertElement('template', AToken.Attributes, AToken.SelfClosing);
    InsertMarker;
    Mode := gpHtmlImInTemplate;
  end;

  // WHATWG "in head" template end-tag rules: pop up to and including the
  // template element, clear active formatting to its marker, and restore
  // the mode saved when this template level was entered.
  procedure CloseTemplate;
  begin
    if FindTemplateInStack < 0 then Exit;
    PopUntil('template');
    ClearActiveFormattingToMarker;
    if TemplateModes.Count > 0 then
    begin
      Mode := TemplateModes[TemplateModes.Count - 1];
      TemplateModes.Delete(TemplateModes.Count - 1);
    end
    else
      Mode := gpHtmlImInBody;
  end;

  procedure ClearStackBackToTable;
  var
    J: Integer;
    HasTableInScopeRoot: Boolean;
  begin
    HasTableInScopeRoot := False;
    for J := Stack.Count - 1 downto 0 do
    begin
      if TGpHtmlNode(Stack[J]).Name = 'table' then
      begin
        HasTableInScopeRoot := True;
        Break;
      end;
      if TGpHtmlNode(Stack[J]).Name = 'template' then Break;
    end;
    if not HasTableInScopeRoot then Exit;
    while (Stack.Count > 0) and (Top.Name <> 'table') do Pop;
  end;

  function CloneElementForAdoption(const Src: TGpHtmlNode): TGpHtmlNode;
  begin
    Result := TGpHtmlNode.Create(Src.Kind, Src.Name, Src.Data);
    Result.FAttributes := Copy(Src.FAttributes, 0, Length(Src.FAttributes));
    Result.FSelfClosing := Src.FSelfClosing;
    Result.FNamespaceURI := Src.FNamespaceURI;
  end;

  procedure RemoveFromParent(const ANode: TGpHtmlNode);
  begin
    if (ANode <> nil) and (ANode.Parent <> nil) then
      ANode.Parent.RemoveChild(ANode);
  end;

  procedure InsertNodeAtLocation(const AParent: TGpHtmlNode; const ANode: TGpHtmlNode);
  var
    J: Integer;
    HasTable: Boolean;
  begin
    if ANode = nil then Exit;
    if not IsFosterParentingParent(AParent.Name) then
    begin
      AParent.AppendChild(ANode);
      Exit;
    end;
    HasTable := False;
    for J := Stack.Count - 1 downto 0 do
      if TGpHtmlNode(Stack[J]).Name = 'table' then
      begin
        HasTable := True;
        Break;
      end;
    if HasTable then
      FosterParentNode(ANode)
    else
      AParent.AppendChild(ANode);
  end;

  function AttributesEqual(const A, B: TGpHtmlAttribute): Boolean;
  begin
    Result := (A.Name = B.Name) and (A.Value = B.Value) and (A.HasValue = B.HasValue);
  end;

  function AttributeListsEqual(const A, B: TArray<TGpHtmlAttribute>): Boolean;
  var
    I, J: Integer;
    Found: Boolean;
  begin
    Result := False;
    if Length(A) <> Length(B) then Exit;
    for I := 0 to Length(A) - 1 do
    begin
      Found := False;
      for J := 0 to Length(B) - 1 do
        if AttributesEqual(A[I], B[J]) then
        begin
          Found := True;
          Break;
        end;
      if not Found then Exit;
    end;
    Result := True;
  end;

  procedure MaybeForgetEarlierDuplicateFormattingElement(const AName: string; const AAttributes: TArray<TGpHtmlAttribute>);
  var
    Candidate, Count, J: Integer;
    Node: TGpHtmlNode;
  begin
    Candidate := -1;
    Count := 0;
    for J := Formatting.Count - 1 downto 0 do
    begin
      Node := TGpHtmlNode(Formatting[J]);
      if Node = nil then Break;
      if (Node.Name = AName) and AttributeListsEqual(Node.FAttributes, AAttributes) then
      begin
        Candidate := J;
        Inc(Count);
      end;
    end;
    if Count >= 3 then Formatting.Delete(Candidate);
  end;

  procedure ReconstructActiveFormatting;
  var
    EntryPos, LastPos: Integer;
    Entry, MostRecent, Current, NewNode: TGpHtmlNode;
  begin
    if Formatting.Count = 0 then Exit;
    MostRecent := TGpHtmlNode(Formatting[Formatting.Count - 1]);
    if (MostRecent = nil) or (FindInStack(MostRecent) >= 0) then Exit;

    EntryPos := Formatting.Count - 1;
    LastPos := EntryPos;
    while True do
    begin
      Dec(EntryPos);
      if EntryPos = -1 then Break;
      if Formatting[EntryPos] = nil then Break;
      if FindInStack(TGpHtmlNode(Formatting[EntryPos])) >= 0 then Break;
    end;

    while EntryPos < LastPos do
    begin
      Inc(EntryPos);
      Entry := TGpHtmlNode(Formatting[EntryPos]);
      if Entry = nil then Continue;
      Current := Top;
      NewNode := CloneElementForAdoption(Entry);
      InsertNodeAtLocation(Current, NewNode);
      Stack.Add(NewNode);
      Formatting[EntryPos] := NewNode;
    end;
  end;

  procedure AnyOtherEndTag(const AName: string);
  var
    J: Integer;
    Node: TGpHtmlNode;
  begin
    for J := Stack.Count - 1 downto 0 do
    begin
      Node := TGpHtmlNode(Stack[J]);
      if Node.Name = AName then
      begin
        GenerateImpliedEndTags(AName);
        while Stack.Count - 1 >= J do Pop;
        Exit;
      end;
      if IsSpecialElement(Node.Name) then Exit;
    end;
  end;

  function AdoptionAgency(const ASubject: string): Boolean;
  var
    J, InnerLoopCounter, OuterLoopCounter: Integer;
    FormattingEltListPos, FormattingEltStackPos, FurthestBlockPos: Integer;
    NodeListPos, NodePos, Bookmark: Integer;
    FormattingElt, FurthestBlock, CommonAncestor: TGpHtmlNode;
    Node, LastNode, CloneNode, FormattingClone: TGpHtmlNode;
    ScopeOk: Boolean;
  begin
    Result := True;

    // Current node shortcut (WHATWG adoption agency step 1).
    if (Stack.Count > 0) and (Top.Name = ASubject) and (FindInFormattingList(Top) = -1) then
    begin
      Pop;
      Exit;
    end;

    OuterLoopCounter := 0;
    while True do
    begin
      if OuterLoopCounter >= 8 then Exit;
      Inc(OuterLoopCounter);

      FormattingEltListPos := FindFormattingBeforeMarker(ASubject);
      if FormattingEltListPos < 0 then
      begin
        // Signal callers to run the "any other end tag" fallback.
        Result := False;
        Exit;
      end;

      FormattingElt := TGpHtmlNode(Formatting[FormattingEltListPos]);
      FormattingEltStackPos := FindInStack(FormattingElt);
      if FormattingEltStackPos < 0 then
      begin
        Formatting.Delete(FormattingEltListPos);
        Exit;
      end;

      ScopeOk := True;
      for J := Stack.Count - 1 downto FormattingEltStackPos + 1 do
        if IsScopeBoundary(TGpHtmlNode(Stack[J]).Name) then
        begin
          ScopeOk := False;
          Break;
        end;
      if not ScopeOk then Exit;

      FurthestBlockPos := FormattingEltStackPos + 1;
      while FurthestBlockPos <= Stack.Count - 1 do
      begin
        if IsSpecialElement(TGpHtmlNode(Stack[FurthestBlockPos]).Name) then Break;
        Inc(FurthestBlockPos);
      end;

      if FurthestBlockPos > Stack.Count - 1 then
      begin
        while Stack.Count - 1 >= FormattingEltStackPos do Pop;
        Formatting.Delete(FormattingEltListPos);
        Exit;
      end;

      FurthestBlock := TGpHtmlNode(Stack[FurthestBlockPos]);
      if FormattingEltStackPos = 0 then
        CommonAncestor := nil
      else
        CommonAncestor := TGpHtmlNode(Stack[FormattingEltStackPos - 1]);
      Bookmark := FormattingEltListPos;

      NodePos := FurthestBlockPos;
      LastNode := FurthestBlock;
      InnerLoopCounter := 0;

      while True do
      begin
        Inc(InnerLoopCounter);
        Dec(NodePos);
        if NodePos = FormattingEltStackPos then Break;
        if (NodePos < 0) or (NodePos >= Stack.Count) then Break;

        Node := TGpHtmlNode(Stack[NodePos]);
        NodeListPos := FindInFormattingList(Node);

        if (InnerLoopCounter > 3) and (NodeListPos <> -1) then
        begin
          Formatting.Delete(NodeListPos);
          if NodeListPos <= FormattingEltListPos then Dec(FormattingEltListPos);
          if NodeListPos <= Bookmark then Dec(Bookmark);
          NodeListPos := -1;
        end;

        if NodeListPos = -1 then
        begin
          Stack.Delete(NodePos);
          Dec(FurthestBlockPos);
          Continue;
        end;

        if NodePos = FurthestBlockPos then
          Bookmark := NodeListPos + 1;

        CloneNode := CloneElementForAdoption(Node);
        Formatting[NodeListPos] := CloneNode;
        Stack[NodePos] := CloneNode;
        Node := CloneNode;
        Node.AppendChild(LastNode);   // moves LastNode under the replacement clone
        LastNode := Node;
      end;

      if CommonAncestor = nil then
        RemoveFromParent(LastNode)
      else
        InsertNodeAtLocation(CommonAncestor, LastNode);   // moves LastNode to common ancestor location

      FormattingClone := CloneElementForAdoption(FormattingElt);
      // WHATWG step 24-26: move furthestBlock's children into the new formatting clone,
      // then append it to furthestBlock; replace formattingElement in list/stack.
      while FurthestBlock.ChildCount > 0 do
        FormattingClone.AppendChild(FurthestBlock.Child[0]);
      FurthestBlock.AppendChild(FormattingClone);

      if FormattingEltListPos >= 0 then
        Formatting.Delete(FormattingEltListPos);
      if Bookmark < 0 then Bookmark := 0;
      if Bookmark > Formatting.Count then Bookmark := Formatting.Count;
      Formatting.Insert(Bookmark, FormattingClone);

      if FormattingEltStackPos >= 0 then
        Stack.Delete(FormattingEltStackPos);
      if FurthestBlockPos < 0 then FurthestBlockPos := 0;
      if FurthestBlockPos > Stack.Count then FurthestBlockPos := Stack.Count;
      Stack.Insert(FurthestBlockPos, FormattingClone);
    end;
  end;

  procedure ProcInTable(const AT: TGpHtmlToken); forward;
  function FindTableInStack: TGpHtmlNode; forward;

  procedure ProcInBody(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if not IsWhitespaceOnly(AT.Data) then
        FramesetOk := False;
      ReconstructActiveFormatting;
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
          ReconstructActiveFormatting;
          InsertElement('br', nil, True);
          Exit;
        end;
        if IsVoidElement(LName) then Exit;   // ignore `</x>` for voids
        if (LName = 'applet') or (LName = 'marquee') or (LName = 'object') then
        begin
          if HasInScope(LName) then
          begin
            GenerateImpliedEndTags('');
            PopUntil(LName);
            ClearActiveFormattingToMarker;
          end;
          Exit;
        end;
        if IsFormattingElement(LName) then
        begin
          if not AdoptionAgency(LName) then AnyOtherEndTag(LName);   // PLAN 23.c
          Exit;
        end;
        PopUntil(LName);
      end;
      Exit;
    end;
    // start tags
    // Frameset-ok triggers for the start tags named in the in-body rules.
    if (LName = 'pre') or (LName = 'listing') or (LName = 'li') or
       (LName = 'dd') or (LName = 'dt') or (LName = 'button') or
       (LName = 'applet') or (LName = 'marquee') or (LName = 'object') or
       (LName = 'table') or (LName = 'hr') or (LName = 'br') or
       (LName = 'embed') or (LName = 'img') or (LName = 'keygen') or
       (LName = 'wbr') or (LName = 'area') or (LName = 'select') or
       (LName = 'textarea') or (LName = 'xmp') or (LName = 'iframe') or
       (LName = 'option') or (LName = 'optgroup') then
      FramesetOk := False;
    if LName = 'input' then
    begin
      var IsHiddenInput := False;
      for var A in AT.Attributes do
        if SameText(A.Name, 'type') and SameText(A.Value, 'hidden') then
          IsHiddenInput := True;
      if not IsHiddenInput then
        FramesetOk := False;
    end;
    if ((LName = 'td') or (LName = 'th')) and (FindTableInStack <> nil) then
    begin
      ProcInTable(AT);
      Exit;
    end;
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
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if IsBlockCloseP(LName) and HasInScope('p') then CloseP;
    if LName = 'plaintext' then
    begin
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'frameset' then
    begin
      // Spec: ignore when frameset-ok is not ok, in a fragment case (the
      // second stack element is not the body), or with a template open.
      if not FramesetOk then Exit;
      if FindTemplateInStack >= 0 then Exit;
      if (Stack.Count < 2) or (TGpHtmlNode(Stack[1]).Name <> 'body') then Exit;
      if Body = nil then Exit;
      if Body.Parent <> nil then
        Body.Parent.RemoveChild(Body);
      Body.Free;
      Body := nil;
      ResetStackToHtml;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInFrameset;
      Exit;
    end;
    if (LName = 'h1') or (LName = 'h2') or (LName = 'h3') or
       (LName = 'h4') or (LName = 'h5') or (LName = 'h6') then
    begin
      // Spec: after closing p, a current heading element is popped.
      if (Top.Name = 'h1') or (Top.Name = 'h2') or (Top.Name = 'h3') or
         (Top.Name = 'h4') or (Top.Name = 'h5') or (Top.Name = 'h6') then
        Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'rb') or (LName = 'rtc') then
    begin
      if HasRubyInScope then GenerateImpliedEndTags('');
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'rp') or (LName = 'rt') then
    begin
      if HasRubyInScope then GenerateImpliedEndTags('rtc');
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'table' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTable;
      Exit;
    end;
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if LName = 'svg' then
    begin
      InsertForeignElement(SvgNS, LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'math' then
    begin
      InsertForeignElement(MathMLNS, LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'a' then
    begin
      if FindFormattingBeforeMarker('a') >= 0 then
      begin
        var ActiveAPos := FindFormattingBeforeMarker('a');
        var ActiveA := TGpHtmlNode(Formatting[ActiveAPos]);
        AdoptionAgency('a');
        var StackPos := FindInStack(ActiveA);
        if StackPos >= 0 then Stack.Delete(StackPos);
        var FmtPos := FindInFormattingList(ActiveA);
        if FmtPos >= 0 then Formatting.Delete(FmtPos);
      end;
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      if not AT.SelfClosing then Formatting.Add(Element);
      Exit;
    end;
    if LName = 'nobr' then
    begin
      ReconstructActiveFormatting;
      if HasInScope('nobr') then
      begin
        if not AdoptionAgency('nobr') then AnyOtherEndTag('nobr');
        ReconstructActiveFormatting;
      end;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      if not AT.SelfClosing then Formatting.Add(Element);
      Exit;
    end;
    if IsFormattingElement(LName) then
    begin
      ReconstructActiveFormatting;
      if (LName <> 'a') and (LName <> 'nobr') then
        MaybeForgetEarlierDuplicateFormattingElement(LName, AT.Attributes);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      if not AT.SelfClosing then Formatting.Add(Element);   // PLAN 23.c
      Exit;
    end;
    if LName = 'select' then
    begin
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, False);
      Mode := gpHtmlImInSelect;
      Exit;
    end;
    if LName = 'object' then
    begin
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Exit;
    end;
    if (LName = 'applet') or (LName = 'marquee') then
    begin
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Exit;
    end;
    if (LName = 'br') or (LName = 'img') or (LName = 'hr') or (LName = 'input') or
       (LName = 'embed') or (LName = 'area') or (LName = 'wbr') or (LName = 'keygen') or
       (LName = 'param') or (LName = 'source') or (LName = 'track') then
      ReconstructActiveFormatting;
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
  end;

  // ---------- PLAN 23.d: table insertion modes + foster parenting ----------

  // WHATWG "table scope": search stops at html, table, or template
  // elements (the element being searched for counts if met first).
  function HasInTableScope(const AName: string): Boolean;
  var
    J: Integer;
    N: string;
  begin
    Result := False;
    for J := Stack.Count - 1 downto 0 do
    begin
      N := TGpHtmlNode(Stack[J]).Name;
      if N = AName then Exit(True);
      if (N = 'html') or (N = 'table') or (N = 'template') then Exit;
    end;
  end;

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
    I: Integer;
  begin
    Table := FindTableInStack;
    if Table = nil then
    begin
      // No table open (e.g. table modes inside template contents): the
      // adjusted insertion location is inside the current node.
      Top.AppendChild(ANode);
      Exit;
    end;
    Parent := Table.Parent;
    if Parent = nil then
    begin
      Top.AppendChild(ANode);
      Exit;
    end;

    // Text nodes: merge with the previous sibling if it is text directly before the table
    if ANode.Kind = TGpHtmlNodeKind.gpHtmlText then
    begin
      Prev := nil;
      for I := 0 to Parent.ChildCount - 1 do
        if Parent.Child[I] = Table then
        begin
          if I > 0 then Prev := Parent.Child[I - 1];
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
    for I := 0 to Parent.ChildCount - 1 do
      if Parent.Child[I] = Table then
      begin
        Parent.InsertChildAt(ANode, I);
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
    if FindTableInStack = nil then Exit;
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
    if not HasInTableScope('table') then Exit;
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
    for I := Table.ChildCount - 1 downto 0 do
      if SameText(Table.Child[I].Name, AName) then
      begin
        Result := Table.Child[I];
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
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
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
      ClearStackBackToTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Mode := gpHtmlImInCaption;
      Exit;
    end;
    if LName = 'colgroup' then
    begin
      ClearStackBackToTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInColumnGroup;
      Exit;
    end;
    if LName = 'col' then
    begin
      ClearStackBackToTable;
      if (Stack.Count = 0) or not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'colgroup') then
        InsertElement('colgroup', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInColumnGroup;
      Exit;
    end;
    if IsTableBodyElement(LName) then
    begin
      ClearStackBackToTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTableBody;
      Exit;
    end;
    if LName = 'tr' then
    begin
      ClearStackBackToTable;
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
      ClearStackBackToTable;
      if (Stack.Count = 0) or (not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tbody') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'thead') and
        not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tfoot')) then
        InsertElement('tbody', nil, False);
      if not SameText(TGpHtmlNode(Stack[Stack.Count - 1]).Name, 'tr') then
        InsertElement('tr', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if LName = 'table' then
    begin
      if not HasInTableScope('table') then Exit;
      PopUntilTable;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInTable;
      Exit;
    end;
    if LName = 'form' then
    begin
      // In-table form: inserted into the table, then immediately popped
      // (it stays in the tree but is not open; no form pointer staged).
      Element := TGpHtmlNode.Create(gpHtmlElement, 'form');
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := False;
      Top.AppendChild(Element);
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
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'svg' then
    begin
      InsertForeignElement(SvgNS, LName, AT.Attributes, AT.SelfClosing, True);
      Mode := gpHtmlImInBody;
      Exit;
    end;
    if LName = 'math' then
    begin
      InsertForeignElement(MathMLNS, LName, AT.Attributes, AT.SelfClosing, True);
      Mode := gpHtmlImInBody;
      Exit;
    end;
    if LName = 'a' then
    begin
      if FindFormattingBeforeMarker('a') >= 0 then
      begin
        var ActiveAPos := FindFormattingBeforeMarker('a');
        var ActiveA := TGpHtmlNode(Formatting[ActiveAPos]);
        AdoptionAgency('a');
        var StackPos := FindInStack(ActiveA);
        if StackPos >= 0 then Stack.Delete(StackPos);
        var FmtPos := FindInFormattingList(ActiveA);
        if FmtPos >= 0 then Formatting.Delete(FmtPos);
      end;
      ReconstructActiveFormatting;
      Element := TGpHtmlNode.Create(gpHtmlElement, LName);
      Element.FAttributes := Copy(AT.Attributes, 0, Length(AT.Attributes));
      Element.FSelfClosing := AT.SelfClosing;
      FosterParentNode(Element);
      Stack.Add(Element);
      if not AT.SelfClosing then Formatting.Add(Element);
      Mode := gpHtmlImInBody;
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
      if (LName = 'applet') or (LName = 'marquee') or (LName = 'object') then
        InsertMarker;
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
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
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
      InsertMarker;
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
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'svg') or (LName = 'math') then
    begin
      ProcInTable(AT);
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
      else if FindFormattingBeforeMarker('a') >= 0 then
      begin
        ReconstructActiveFormatting;
        InsertText(AT.Data);
      end
      else
        FosterParentNode(TGpHtmlNode.Create(gpHtmlText, '', AT.Data));
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'tr' then
        begin
          if HasInTableScope('tr') then
          begin
            PopUntil('tr');
            Mode := gpHtmlImInTableBody;
          end;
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
      InsertMarker;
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
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'svg') or (LName = 'math') then
    begin
      ProcInTable(AT);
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
      ReconstructActiveFormatting;
      InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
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
          ClearActiveFormattingToMarker;
          Mode := gpHtmlImInRow;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        if IsFormattingElement(LName) then
        begin
          if not AdoptionAgency(LName) then AnyOtherEndTag(LName);
          Exit;
        end;
        if (LName = 'applet') or (LName = 'marquee') or (LName = 'object') then
        begin
          if HasInScope(LName) then
          begin
            GenerateImpliedEndTags('');
            PopUntil(LName);
            ClearActiveFormattingToMarker;
          end;
          Exit;
        end;
        ProcInBody(AT);
        Exit;
      end;
      Exit;
    end;
    // start tags
    if IsCellElement(LName) then
    begin
      // New cell closes the previous cell
      PopUntil(LName);
      ClearActiveFormattingToMarker;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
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
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if (LName = 'style') or (LName = 'script') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    // Anything else is processed using the rules for "in body".
    ProcInBody(AT);
  end;

  procedure ProcInTemplate(const AT: TGpHtmlToken);
  // WHATWG "in template" insertion mode: character/comment/PI tokens are
  // processed as in body (at the template element); head-list start tags
  // and the template end tag as in head; table-structure start tags switch
  // the insertion mode to the matching table mode and are reprocessed;
  // any other start tag switches to "in body" and is reprocessed; any
  // other end tag is ignored unless it closes an element opened inside
  // the template contents.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'template' then
          CloseTemplate
        else if ElementInStackAboveTemplate(LName) then
          PopUntil(LName);
      end;
      Exit;
    end;
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if (LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
       (LName = 'link') or (LName = 'meta') or (LName = 'noframes') or
       (LName = 'script') or (LName = 'style') or (LName = 'title') then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'caption') or (LName = 'colgroup') or
       (LName = 'tbody') or (LName = 'tfoot') or (LName = 'thead') then
    begin
      Mode := gpHtmlImInTable;
      Reprocess := True;
      Exit;
    end;
    if LName = 'col' then
    begin
      Mode := gpHtmlImInColumnGroup;
      Reprocess := True;
      Exit;
    end;
    if LName = 'tr' then
    begin
      Mode := gpHtmlImInTableBody;
      Reprocess := True;
      Exit;
    end;
    if (LName = 'td') or (LName = 'th') then
    begin
      Mode := gpHtmlImInRow;
      Reprocess := True;
      Exit;
    end;
    Mode := gpHtmlImInBody;
    Reprocess := True;
  end;

  procedure ProcInCaption(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      ReconstructActiveFormatting;
      InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'caption' then
        begin
          PopUntil('caption');
          ClearActiveFormattingToMarker;
          Mode := gpHtmlImInTable;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        if IsFormattingElement(LName) then
        begin
          if not AdoptionAgency(LName) then AnyOtherEndTag(LName);
          Exit;
        end;
        ProcInBody(AT);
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
    ProcInBody(AT);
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
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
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
      EnterTemplate(AT);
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
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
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
      EnterTemplate(AT);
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

  procedure ResetInsertionMode;
  var
    I: Integer;
    Name: string;
  begin
    for I := Stack.Count - 1 downto 0 do
    begin
      Name := TGpHtmlNode(Stack[I]).Name;
      if (Name = 'td') or (Name = 'th') then
      begin Mode := gpHtmlImInCell; Exit; end;
      if Name = 'tr' then
      begin Mode := gpHtmlImInRow; Exit; end;
      if (Name = 'tbody') or (Name = 'thead') or (Name = 'tfoot') then
      begin Mode := gpHtmlImInTableBody; Exit; end;
      if Name = 'caption' then
      begin Mode := gpHtmlImInCaption; Exit; end;
      if Name = 'colgroup' then
      begin Mode := gpHtmlImInColumnGroup; Exit; end;
      if Name = 'table' then
      begin Mode := gpHtmlImInTable; Exit; end;
      if Name = 'template' then
      begin Mode := gpHtmlImInTemplate; Exit; end;
      if Name = 'head' then
      begin Mode := gpHtmlImInHead; Exit; end;
      if Name = 'frameset' then
      begin Mode := gpHtmlImInFrameset; Exit; end;
      if (Name = 'body') or (Name = 'html') then
      begin Mode := gpHtmlImInBody; Exit; end;
      if I = 0 then
      begin Mode := gpHtmlImInBody; Exit; end;
    end;
    Mode := gpHtmlImInBody;
  end;

  procedure CloseSelect;
  begin
    PopUntil('select');
    ResetInsertionMode;
  end;

  procedure ProcInSelect(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Exit;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlCData then Exit;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if LName = 'optgroup' then
        begin
          if (Stack.Count > 0) and (Top.Name = 'option') and
             (Stack.Count > 1) and (TGpHtmlNode(Stack[Stack.Count - 2]).Name = 'optgroup') then
            Pop;
          if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
          Exit;
        end;
        if LName = 'option' then
        begin
          if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
          Exit;
        end;
        if LName = 'select' then
        begin
          CloseSelect;
          Exit;
        end;
        if LName = 'script' then
        begin
          PopUntil('script');
          Exit;
        end;
        PopUntil(LName);
      end;
      Exit;
    end;
    // start tags
    if LName = 'option' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'optgroup' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'select' then
    begin
      CloseSelect;
      Exit;
    end;
    if (LName = 'input') or (LName = 'textarea') then
    begin
      if not HasInScope('select') then Exit;
      CloseSelect;
      Reprocess := True;
      Exit;
    end;
    if LName = 'script' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if LName = 'hr' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if (LName = 'svg') or (LName = 'math') then
    begin
      ProcInBody(AT);
      Exit;
    end;
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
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
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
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
    if (LName = 'svg') or (LName = 'math') then
    begin
      ProcInBody(AT);
      Exit;
    end;
    // Anything else: process as in body (into select, which is the current top)
    InsertElement(LName, AT.Attributes, AT.SelfClosing);
  end;

  procedure ProcInFrameset(const AT: TGpHtmlToken);
  // WHATWG "in frameset" insertion mode.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if (Top.Name = 'noframes') or IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Exit;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if (AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'frameset') then
      begin
        if Stack.Count <= 1 then Exit;   // current node is the root html element
        Pop;
        if (Stack.Count = 0) or (Top.Name <> 'frameset') then
          Mode := gpHtmlImAfterFrameset;
      end
      else if (AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'noframes') then
        PopUntil('noframes');
      Exit;
    end;
    if LName = 'frameset' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'frame' then
    begin
      var BeforeCount := Stack.Count;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      if Stack.Count > BeforeCount then Pop;
      Exit;
    end;
    if LName = 'noframes' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    // anything else: ignore
  end;

  procedure ProcInAfterFrameset(const AT: TGpHtmlToken);
  // WHATWG "after frameset" insertion mode.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if (Top.Name = 'noframes') or IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      Top.AppendChild(NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Exit;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if (AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'html') then
        Mode := gpHtmlImAfterAfterFrameset
      else if (AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'noframes') then
        PopUntil('noframes');
      Exit;
    end;
    if LName = 'noframes' then
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
    // anything else: ignore
  end;

begin
  Tokens := ATokens;
  Document := TGpHtmlNode.Create(gpHtmlDocument);
  Stack := TList.Create;
  Formatting := TList.Create;   // PLAN 23.c
  Mode := gpHtmlImInitial;
  TemplateModes := TList<TGpHtmlInsertionMode>.Create;
  FramesetOk := True;
  Html := nil; Head := nil; Body := nil;
  try
    TokIdx := 0;
    while TokIdx < Length(Tokens) do
    begin
      T := Tokens[TokIdx];
      Inc(TokIdx);
      if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Break;
      LName := LowerCase(T.Name);

      // WHATWG tree construction ignores U+0000 character tokens outside
      // foreign content (where they become U+FFFD, in ProcForeignContent).
      if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and ShouldProcessInHTML(T) and
         (Pos(#0, T.Data) > 0) then
        T.Data := StringReplace(T.Data, #0, '', [rfReplaceAll]);

      // ---- global handling independent of mode ----
      // `<html>` start tag merges attributes onto the existing <html>
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'html') then
      begin
        if Mode = gpHtmlImInitial then Mode := gpHtmlImBeforeHtml;
        if Mode = gpHtmlImBeforeHtml then begin EnsureHtml; Mode := gpHtmlImBeforeHead; end;
        EnsureHtml;
        MergeAttributes(Html, T.Attributes);
        Continue;
      end;
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'html') then
      begin
        if Mode = gpHtmlImInBody then CloseBody;
        if Mode = gpHtmlImAfterBody then Mode := gpHtmlImAfterAfterBody;
        Continue;
      end;
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'head') then
      begin
        if Mode = gpHtmlImInHead then CloseHead;
        Continue;
      end;
      // `<body>` start tag: close head, enter body, merge attributes; never re-insert
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'body') then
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
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'body') then
      begin
        if Mode = gpHtmlImInBody then CloseBody;
        Continue;
      end;

      if not ShouldProcessInHTML(T) then
        if not ProcForeignContent(T) then
          Continue; // outer

      // `</template>` is processed by the "in head" rules from whichever
      // insertion mode the template contents switched to.
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and
         (LName = 'template') and (FindTemplateInStack >= 0) then
      begin
        CloseTemplate;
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
                Child := NewDoctypeNode(T);
                Document.AppendChild(Child);
                Mode := gpHtmlImBeforeHtml;
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Document.AppendChild(NewCommentOrPiNode(T));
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Document.AppendChild(NewCommentOrPiNode(T));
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Top.AppendChild(NewCommentOrPiNode(T));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Break;
              // Spec: end tags other than head/body/html/br are ignored here.
              if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName <> 'head') and
                 (LName <> 'body') and (LName <> 'html') and (LName <> 'br') then
                Break;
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Top.AppendChild(NewCommentOrPiNode(T));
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
                if LName = 'template' then
                begin
                  EnterTemplate(T);
                  Break;
                end;
                if (LName = 'title') or (LName = 'style') or (LName = 'script') or
                   (LName = 'noscript') or (LName = 'noframes') then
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
                // Spec: any other end tag in head is ignored (body/html/br
                // fall through to the anything-else reprocess below).
                if (LName <> 'body') and (LName <> 'html') and (LName <> 'br') then
                  Break;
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Top.AppendChild(NewCommentOrPiNode(T));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Break;
              // Spec: end tags other than body/html/br are ignored here.
              if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName <> 'body') and
                 (LName <> 'html') and (LName <> 'br') then
                Break;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and
                 ((LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
                  (LName = 'link') or (LName = 'meta') or (LName = 'noframes') or
                  (LName = 'script') or (LName = 'style') or (LName = 'template') or
                  (LName = 'title')) then
              begin
                // Spec: push the head element pointer element back on the
                // stack, process as in head, then remove it again (staged:
                // for non-template elements the mode stays "in head" until
                // the element's end tag, mirroring the in-head handling).
                if Head = nil then EnsureHead;
                if FindInStack(Head) < 0 then Stack.Add(Head);
                if LName = 'template' then
                  EnterTemplate(T)
                else
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  Mode := gpHtmlImInHead;
                end;
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'frameset') then
              begin
                InsertElement(LName, T.Attributes, T.SelfClosing);
                Mode := gpHtmlImInFrameset;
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Top.AppendChild(NewCommentOrPiNode(T));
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
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                // Spec: inserted given the html element (not the Document).
                if Html <> nil then
                  Html.AppendChild(NewCommentOrPiNode(T))
                else
                  Document.AppendChild(NewCommentOrPiNode(T));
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
          gpHtmlImInSelect:
            ProcInSelect(T);
          gpHtmlImInSelectInTable, gpHtmlImInSelectInTableBody, gpHtmlImInSelectInRow,
          gpHtmlImInSelectInCell:
            ProcInSelectInTable(T);
          gpHtmlImInTemplate:
            ProcInTemplate(T);
          gpHtmlImInFrameset:
            ProcInFrameset(T);
          gpHtmlImAfterFrameset:
            ProcInAfterFrameset(T);

          // ---- after after body ----
          gpHtmlImAfterAfterBody:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Document.AppendChild(NewCommentOrPiNode(T));
                Break;
              end;
              Mode := gpHtmlImAfterBody;
              Reprocess := True;
            end;

          // ---- after after frameset ----
          gpHtmlImAfterAfterFrameset:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                if (Top.Name = 'noframes') or IsWhitespaceOnly(T.Data) then
                  InsertText(T.Data);
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                Document.AppendChild(NewCommentOrPiNode(T));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'noframes') then
              begin
                InsertElement(LName, T.Attributes, T.SelfClosing);
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'noframes') then
              begin
                PopUntil('noframes');
                Break;
              end;
              // anything else: ignore
            end;
        end;
      end;
    end;

    while Stack.Count > 0 do Pop;
    EnsureHtml; EnsureHead;
    if FindFirstNamed(Document, 'frameset') = nil then
      EnsureBody;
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
