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
  Gp.Collections, Gp.Html.Tokenizer, Gp.Dom;

type
  // PLAN 23.g: the builder constructs Gp.Dom nodes directly (no separate
  // intermediate tree / conversion copy). Build returns a finished
  // TGpDocument; BuildFragment returns a TGpDocumentFragment whose
  // children are the fragment children in document order.
  TGpHtmlTreeBuilder = record
  public
    // PLAN 23.b: document tree construction with WHATWG insertion modes
    // (staged subset); implied <html>/<head>/<body>; implied end tags.
    class function Build(const ASource: string; const AScriptingEnabled: Boolean = False;
      const AAllowDeclarativeShadowRoots: Boolean = True): TGpDocument; static;
    class procedure ActivateDeclarativeShadowRoots(ARoot: TGpNode); static;
    class function BuildTokens(const ATokens: TArray<TGpHtmlToken>; const AIsFragment: Boolean = False;
      const AFragRootName: string = ''; const AFragRootNS: string = '';
      const AScriptingEnabled: Boolean = False;
      const AAllowDeclarativeShadowRoots: Boolean = True): TGpDocument; static;
    // Context-sensitive HTML fragment parsing (24.a): raw-text initial states;
    // in-table / in-select / in-template + in-body insertion modes; synthetic
    // context scaffolding is removed and children are returned in document order.
    class function BuildFragment(const ASource: string; const AContextTagName: string = '';
      const AContextNamespaceURI: string = ''; const AContextEncoding: string = '';
      const AScriptingEnabled: Boolean = False): TGpDocumentFragment; static;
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

function NewDoctypeNode(const AToken: TGpHtmlToken): TGpDocumentType;
begin
  Result := TGpDocumentType.Create(AToken.Name, AToken.Data);
  Result.PublicId := AToken.PublicId;
  Result.SystemId := AToken.SystemId;
  Result.HasPublicId := AToken.HasPublicId;
  Result.HasSystemId := AToken.HasSystemId;
end;

{ Comment-node creation shared with processing-instruction tokens:
  insertion modes handle PI tokens like comments, at the same location. }
function NewCommentOrPiNode(const AToken: TGpHtmlToken): TGpNode;
begin
  if AToken.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction then
    Result := TGpProcessingInstruction.Create(AToken.Name, AToken.Data)
  else
    Result := TGpComment.Create(AToken.Data);
end;

{ Effective parent for tree-builder insertions: children of a template
  element live in its content fragment, not in its child list. }
function EffParent(const AParent: TGpNode): TGpNode;
begin
  Result := AParent;
  if AParent is TGpTemplateElement then
    Result := TGpTemplateElement(AParent).ParserContent;
end;

function AppendNode(const AParent, AChild: TGpNode): TGpNode;
begin
  Result := EffParent(AParent).AppendChild(AChild);
end;

function InsertNodeAt(const AParent, AChild: TGpNode; AIndex: Integer): TGpNode;
var
  P: TGpNode;
begin
  P := EffParent(AParent);
  if (AIndex >= 0) and (AIndex < P.ChildCount) then
    Result := P.InsertBefore(AChild, P.Child[AIndex])
  else
    Result := P.AppendChild(AChild);
end;

{ WHATWG "insert a character": append to the preceding text node when the
  adjusted insertion location is at the end of a node whose last child is
  text, instead of creating a new text node. }
procedure AppendTextTo(const AParent: TGpNode; const AData: string);
var
  P, Last: TGpNode;
begin
  if AData = '' then Exit;
  P := EffParent(AParent);
  if P.ChildCount > 0 then
  begin
    Last := P.Child[P.ChildCount - 1];
    if Last.Kind = gpNodeText then
    begin
      Last.Data := Last.Data + AData;
      Exit;
    end;
  end;
  P.AppendChild(TGpText.Create(AData));
end;

{ Snapshot of a node's effective children (template contents included). }
function EffectiveChildren(const ANode: TGpNode): TArray<TGpNode>;
begin
  Result := nil;
  for var C in EffParent(ANode).ChildNodes do
    Result := Result + [C];
end;

function FindFirstNamed(const ANode: TGpNode; const AName: string): TGpNode;
begin
  Result := nil;
  if ANode = nil then Exit;
  if (ANode.Kind = gpNodeElement) and SameText(ANode.Name, AName) then Exit(ANode);
  for var C in EffectiveChildren(ANode) do
  begin
    Result := FindFirstNamed(C, AName);
    if Result <> nil then Exit;
  end;
end;

{ Namespace-aware search (fragment context roots are synthetic elements in a
  known namespace; a foreign element with the same local name must not match). }
function FindFirstNamedNS(const ANode: TGpNode; const AName: string;
  const ANamespaceURI: string): TGpNode;
begin
  Result := nil;
  if ANode = nil then Exit;
  if (ANode.Kind = gpNodeElement) and SameText(ANode.Name, AName) and
     ((ANode.NamespaceURI = ANamespaceURI) or (ANode.NamespaceURI = '')) then
    Exit(ANode);
  for var C in EffectiveChildren(ANode) do
  begin
    Result := FindFirstNamedNS(C, AName, ANamespaceURI);
    if Result <> nil then Exit;
  end;
end;

function NewElement(const AName: string; const ANamespaceURI: string = HtmlNS): TGpElement;
begin
  // Tag factory (26.b): HTML-namespace template/input/a/img/... dispatch
  // to their TGpHTML* subclasses; foreign content stays plain TGpElement.
  Result := TGpElement.CreateForTag(AName, ANamespaceURI);
end;

{ Token attributes -> Dom attribute records (the rules the former
  TGpDocument.FromNode conversion applied). }
function ConvertAttrs(const AAttrs: TArray<TGpHtmlAttribute>;
  const AElementNS: string): TArray<TGpAttrInit>;
var
  I: Integer;
begin
  SetLength(Result, Length(AAttrs));
  for I := 0 to High(AAttrs) do
  begin
    Result[I].Value := AAttrs[I].Value;
    Result[I].HasValue := AAttrs[I].HasValue;
    Result[I].NamespaceURI := AAttrs[I].NamespaceURI;
    Result[I].Prefix := AAttrs[I].Prefix;
    Result[I].LocalName := AAttrs[I].LocalName;
    if (AAttrs[I].NamespaceURI = '') and
       ((AElementNS = HtmlNS) or (AElementNS = '')) then
      Result[I].Name := LowerCase(AAttrs[I].Name)
    else
      Result[I].Name := AAttrs[I].Name;
    if Result[I].LocalName = '' then
      Result[I].LocalName := Result[I].Name;
  end;
end;

function NewElementWithAttrs(const AName: string; const ANamespaceURI: string;
  const AAttrs: TArray<TGpHtmlAttribute>): TGpElement;
begin
  Result := NewElement(AName, ANamespaceURI);
  Result.AssignAttributes(ConvertAttrs(AAttrs, ANamespaceURI));
end;

function IsRawTextFragmentContext(const AName: string; const AScriptingEnabled: Boolean = False): Boolean; inline;
begin
  Result :=
    (AName = 'title') or (AName = 'textarea') or
    (AName = 'style') or (AName = 'xmp') or (AName = 'iframe') or
    (AName = 'noembed') or (AName = 'noframes') or
    (AName = 'script') or (AName = 'plaintext') or
    (AScriptingEnabled and (AName = 'noscript'));
end;

function TokenizeSource(const ASource: string; const AScriptingEnabled: Boolean = False): TArray<TGpHtmlToken>;
var
  Tokenizer: TGpHtmlTokenizer;
begin
  Tokenizer.Reset;
  Tokenizer.ScriptingEnabled := AScriptingEnabled;
  Result := Tokenizer.Feed(ASource);
  for var T in Tokenizer.EOF do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
  end;
end;

function IsWhitespaceOnly(const S: string): Boolean; forward;
function WhitespaceCharsOnly(const S: string): string; forward;

function BuildFragmentTemplate(const ASource: string; const AScriptingEnabled: Boolean = False): TGpDocumentFragment;
var
  SourceTokens: TArray<TGpHtmlToken>;
  Tokens: TArray<TGpHtmlToken>;
  Built, ContextRoot: TGpNode;
  EOFToken: TGpHtmlToken;
  TemplateDepth: Integer;

  procedure AddToken(const AToken: TGpHtmlToken);
  begin
    SetLength(Tokens, Length(Tokens) + 1);
    Tokens[High(Tokens)] := AToken;
  end;

begin
  Result := TGpDocumentFragment.Create;
  SourceTokens := TokenizeSource(ASource, AScriptingEnabled);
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

  Built := TGpHtmlTreeBuilder.BuildTokens(Tokens, True, '', '', AScriptingEnabled);
  try
    ContextRoot := FindFirstNamedNS(Built, 'template', HtmlNS);
    if ContextRoot <> nil then
      for var C in EffectiveChildren(ContextRoot) do
      begin
        C.Parent.RemoveChild(C);
        AppendNode(Result, C);
      end;
  finally
    Built.Free;
  end;
end;

function BuildFragmentFull(const ASource, APrefix, ASuffix, AContextTagName: string;
  const AScriptingEnabled: Boolean = False): TGpDocumentFragment;
var
  Built: TGpNode;
  ContextRoot: TGpNode;
  PrefixTokens, SourceTokens, FilteredSourceTokens, SuffixTokens, Tokens: TArray<TGpHtmlToken>;
  EOFToken: TGpHtmlToken;
  ProtectedNames: TArray<string>;
  ProtectedDepths: TArray<Integer>;
  TableDepth: Integer;
  SelectDepth: Integer;
  ForeignDepth: Integer;
  TemplateDepth: Integer;

  procedure AddFiltered(const AToken: TGpHtmlToken);
  begin
    if (AToken.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(AToken.Name, 'table') then
      Inc(TableDepth)
    else if (AToken.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(AToken.Name, 'table') and
            (TableDepth > 0) then
      Dec(TableDepth);
    if (AToken.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and
       (SameText(AToken.Name, 'svg') or SameText(AToken.Name, 'math')) then
      Inc(ForeignDepth)
    else if (AToken.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and
            (SameText(AToken.Name, 'svg') or SameText(AToken.Name, 'math')) and
            (ForeignDepth > 0) then
      Dec(ForeignDepth);
    if (AToken.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(AToken.Name, 'select') then
      Inc(SelectDepth)
    else if (AToken.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(AToken.Name, 'select') and
            (SelectDepth > 0) then
      Dec(SelectDepth);
    if (AToken.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(AToken.Name, 'template') then
      Inc(TemplateDepth)
    else if (AToken.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(AToken.Name, 'template') and
            (TemplateDepth > 0) then
      Dec(TemplateDepth);
    SetLength(FilteredSourceTokens, Length(FilteredSourceTokens) + 1);
    FilteredSourceTokens[High(FilteredSourceTokens)] := AToken;
  end;

  // Table-structure start tags that the real fragment insertion mode would
  // ignore at the top level (the scope element they check for is not in the
  // fragment stack) are dropped by the caller when not inside a real nested
  // table opened by the source.
  function DropFragmentStructureStart(const ACtx, AName: string): Boolean;
  var
    Ctx, Nm: string;
  begin
    Ctx := LowerCase(ACtx);
    Nm := LowerCase(AName);
    Result := False;
    if (Ctx = 'tbody') or (Ctx = 'thead') or (Ctx = 'tfoot') then
      Result := (Nm = 'caption') or (Nm = 'col') or (Nm = 'colgroup') or
        (Nm = 'tbody') or (Nm = 'thead') or (Nm = 'tfoot');
    if Ctx = 'tr' then
      Result := (Nm = 'caption') or (Nm = 'col') or (Nm = 'colgroup') or
        (Nm = 'tbody') or (Nm = 'thead') or (Nm = 'tfoot') or (Nm = 'tr');
    if (Ctx = 'td') or (Ctx = 'th') or (Ctx = 'caption') then
      Result := (Nm = 'caption') or (Nm = 'col') or (Nm = 'colgroup') or
        (Nm = 'tbody') or (Nm = 'thead') or (Nm = 'tfoot') or (Nm = 'tr') or
        (Nm = 'td') or (Nm = 'th');
    if Ctx = 'colgroup' then
      Result := (Nm = 'caption') or (Nm = 'colgroup') or (Nm = 'tbody') or
        (Nm = 'thead') or (Nm = 'tfoot') or (Nm = 'tr') or (Nm = 'td') or
        (Nm = 'th') or (Nm = 'table');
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
  Result := TGpDocumentFragment.Create;
  PrefixTokens := TokenizeSource(APrefix);
  SourceTokens := TokenizeSource(ASource, AScriptingEnabled);
  SuffixTokens := TokenizeSource(ASuffix);
  FilteredSourceTokens := nil;
  TableDepth := 0;
  SelectDepth := 0;
  ForeignDepth := 0;
  TemplateDepth := 0;
  for var P in PrefixTokens do
    if P.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
      AddProtectedName(P.Name);
  for var T in SourceTokens do
  begin
    if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Continue;
    // Fragment case: a source <frameset> start tag is ignored (except in
    // an html fragment context, where it is parsed as in a document).
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(T.Name, 'frameset') and
       not SameText(AContextTagName, 'html') then
      Continue;
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (TableDepth = 0) and
       (ForeignDepth = 0) and DropFragmentStructureStart(AContextTagName, T.Name) then
      Continue;
    // In a select fragment context, input (and a nested select start) is
    // ignored when no source-opened select is in scope.
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(AContextTagName, 'select') and
       (SelectDepth = 0) and (SameText(T.Name, 'input') or
       SameText(T.Name, 'select')) then
      Continue;
    // In a colgroup fragment context only <col>/<template> starts and
    // whitespace characters have an effect at the top level.
    if SameText(AContextTagName, 'colgroup') and (TableDepth = 0) and
       (ForeignDepth = 0) and (TemplateDepth = 0) then
    begin
      if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and not SameText(T.Name, 'col') and
         not SameText(T.Name, 'template') then
        Continue;
      if T.Kind = TGpHtmlTokenKind.gpHtmlText then
      begin
        if IsWhitespaceOnly(T.Data) then
          AddFiltered(T)
        else
          AddFiltered(TGpHtmlToken.Text(WhitespaceCharsOnly(T.Data)));
        Continue;
      end;
    end;
    var PI := ProtectedIndex(T.Name);
    if (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (PI >= 0) and
       SameText(T.Name, 'body') and (ProtectedDepths[PI] = 0) then
      Continue;   // a source <body> start is ignored in fragment contexts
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

  Built := TGpHtmlTreeBuilder.BuildTokens(Tokens, True, '', '', AScriptingEnabled);
  try
    ContextRoot := FindFirstNamedNS(Built, AContextTagName, HtmlNS);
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
                AppendNode(Result, InnerChild);
              end;
            end
            else
              AppendNode(Result, C);
        end
        else
          while ContextRoot.ChildCount > 0 do
          begin
            var InnerChild := ContextRoot.Child[0];
            ContextRoot.RemoveChild(InnerChild);
            AppendNode(Result, InnerChild);
          end;
      end
      else
      begin
        // Foster-parented table output can be inserted before the synthetic
        // table, rather than inside ContextRoot. It precedes ContextRoot's output.
        // (Only when the scaffolding actually contained a table element.)
        var TableRoot: TGpNode := nil;
        var AfterTable: TArray<TGpNode>;
        if ProtectedIndex('table') >= 0 then
          TableRoot := FindFirstNamedNS(Built, 'table', HtmlNS);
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
              var Fostered: TArray<TGpNode>;
              for var I := 0 to TablePos - 1 do
              begin
                SetLength(Fostered, Length(Fostered) + 1);
                Fostered[High(Fostered)] := TableParent.Child[I];
              end;
              for var C in Fostered do
                AppendNode(Result, C);
            end;
            if TablePos >= 0 then
              for var I := TablePos + 1 to TableParent.ChildCount - 1 do
              begin
                SetLength(AfterTable, Length(AfterTable) + 1);
                AfterTable[High(AfterTable)] := TableParent.Child[I];
              end;
          end;
        end;
        if SameText(AContextTagName, 'html') then
        begin
          // The html context root holds head/body (synthesized at EOF) plus
          // other nodes; the fragment result is head, body, then the rest.
          var SnapHtml := EffectiveChildren(ContextRoot);
          for var Pass := 0 to 1 do
            for var C in SnapHtml do
              if ((Pass = 0) = ((C.Name = 'head') or (C.Name = 'body'))) and
                 (C.Parent = ContextRoot) then
              begin
                C.Parent.RemoveChild(C);
                AppendNode(Result, C);
              end;
        end
        else
          while ContextRoot.ChildCount > 0 do
          begin
            var C := ContextRoot.Child[0];
            ContextRoot.RemoveChild(C);
            AppendNode(Result, C);
          end;
        for var C in AfterTable do
          AppendNode(Result, C);
      end;
    end;
  finally
    Built.Free;
  end;
end;

function TokenizeFragmentSource(const ASource: string; const AContextTagName: string;
  const AScriptingEnabled: Boolean = False): TArray<TGpHtmlToken>;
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
  if not IsRawTextFragmentContext(ContextName, AScriptingEnabled) then
    Exit(TokenizeSource(ASource, AScriptingEnabled));

  // Reuse the tokenizer's content-model states by supplying the real context
  // start tag. The synthetic start/end tags are removed from the returned tokens.
  Synthetic := '<' + ContextName + '>' + ASource;
  if ContextName <> 'plaintext' then
    Synthetic := Synthetic + '</' + ContextName + '>';

  Wrapped := TokenizeSource(Synthetic, AScriptingEnabled);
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

  // Index of the synthetic suffix end tag (the last matching end tag).
  var LastCtxEnd := -1;
  for var K := 0 to High(Wrapped) do
    if (Wrapped[K].Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(Wrapped[K].Name, ContextName) then
      LastCtxEnd := K;

  while I < Length(Wrapped) do
  begin
    if Wrapped[I].Kind = TGpHtmlTokenKind.gpHtmlEOF then Break;
    if (Wrapped[I].Kind = TGpHtmlTokenKind.gpHtmlEndTag) and SameText(Wrapped[I].Name, ContextName) then
    begin
      if I >= LastCtxEnd then Break;
      // In a script fragment, a matching end tag before the synthetic
      // suffix is content, not the end of the fragment.
      if ContextName = 'script' then
      begin
        AddToken(TGpHtmlToken.Text('</' + LowerCase(Wrapped[I].Name) + '>'));
        Inc(I);
        Continue;
      end;
      Break;
    end;
    AddToken(Wrapped[I]);
    Inc(I);
  end;

  EOFToken := TGpHtmlToken.Text('');
  EOFToken.Kind := TGpHtmlTokenKind.gpHtmlEOF;
  AddToken(EOFToken);
end;

function BuildFragmentForeign(const ASource, AContextTagName, AContextNamespaceURI,
  AContextEncoding: string; const AScriptingEnabled: Boolean = False): TGpDocumentFragment;
var
  Built, ContextRoot: TGpNode;
  ContextName, Prefix, Suffix, RootName, ContextAttributes, EscapedEncoding: string;
  AllTokens: TArray<TGpHtmlToken>;

  procedure AppendToks(const APart: TArray<TGpHtmlToken>);
  begin
    for var T in APart do
      if T.Kind <> TGpHtmlTokenKind.gpHtmlEOF then
      begin
        SetLength(AllTokens, Length(AllTokens) + 1);
        AllTokens[High(AllTokens)] := T;
      end;
  end;

begin
  Result := TGpDocumentFragment.Create;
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
  // Tokenize prefix/source/suffix separately so tokenizer content states
  // (e.g. plaintext) cannot swallow the synthetic suffix markup.
  AppendToks(TokenizeSource('<body>' + Prefix));
  // Drop source end tags that would close only the synthetic context/root
  // elements (they are not in the fragment stack in the spec algorithm).
  var CtxDepthF := 0;
  var RootDepthF := 0;
  for var T in TokenizeSource(ASource, AScriptingEnabled) do
  begin
    if T.Kind = TGpHtmlTokenKind.gpHtmlEOF then Continue;
    if T.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if SameText(T.Name, ContextName) then Inc(CtxDepthF);
      if SameText(T.Name, RootName) then Inc(RootDepthF);
      AppendToks([T]);
      Continue;
    end;
    if T.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
    begin
      if SameText(T.Name, ContextName) then
      begin
        if CtxDepthF = 0 then Continue;
        Dec(CtxDepthF);
      end;
      if SameText(T.Name, RootName) then
      begin
        if RootDepthF = 0 then Continue;
        Dec(RootDepthF);
      end;
    end;
    AppendToks([T]);
  end;
  AppendToks(TokenizeSource(Suffix + '</body>'));
  var EofTok := TGpHtmlToken.Text('');
  EofTok.Kind := TGpHtmlTokenKind.gpHtmlEOF;
  SetLength(AllTokens, Length(AllTokens) + 1);
  AllTokens[High(AllTokens)] := EofTok;
  var FragNS := SvgNS;
  if AContextNamespaceURI = MathMLNS then FragNS := MathMLNS;
  Built := TGpHtmlTreeBuilder.BuildTokens(AllTokens, True, RootName, FragNS, AScriptingEnabled);
  try
    ContextRoot := FindFirstNamedNS(Built, ContextName, AContextNamespaceURI);
    if ContextRoot <> nil then
    begin
      while ContextRoot.ChildCount > 0 do
      begin
        var C := ContextRoot.Child[0];
        ContextRoot.RemoveChild(C);
        AppendNode(Result, C);
      end;
      // Siblings following the context element and its foreign ancestors
      // (after a matching end tag or a breakout) are also fragment output.
      var Node := ContextRoot;
      while Node.Parent <> nil do
      begin
        var ParentNode := Node.Parent;
        var NodePos := -1;
        for var I := 0 to ParentNode.ChildCount - 1 do
          if ParentNode.Child[I] = Node then
          begin
            NodePos := I;
            Break;
          end;
        if NodePos >= 0 then
        begin
          var After: TArray<TGpNode>;
          for var I := NodePos + 1 to ParentNode.ChildCount - 1 do
          begin
            SetLength(After, Length(After) + 1);
            After[High(After)] := ParentNode.Child[I];
          end;
          for var C in After do
            AppendNode(Result, C);
        end;
        if SameText(ParentNode.Name, 'body') and (ParentNode.NamespaceURI = HtmlNS) then Break;
        Node := ParentNode;
      end;
    end;
  finally
    Built.Free;
  end;
end;

class function TGpHtmlTreeBuilder.BuildFragment(const ASource: string; const AContextTagName: string;
  const AContextNamespaceURI: string; const AContextEncoding: string;
  const AScriptingEnabled: Boolean): TGpDocumentFragment;
var
  Tokens: TArray<TGpHtmlToken>;
  Document: TGpDocumentFragment;
  ContextRoot: TGpNode;
  Stack: TList<TGpNode>;

  Current: TGpNode;
  J, TopMatch, FragBase: Integer;
  Element, Child: TGpNode;
  SyntheticTokens: TArray<TGpHtmlToken>;
  DivDepth: Integer;
  ContextName: string;
  SkipLF: Boolean;

  procedure AddSynthetic(const AToken: TGpHtmlToken);
  begin
    SetLength(SyntheticTokens, Length(SyntheticTokens) + 1);
    SyntheticTokens[High(SyntheticTokens)] := AToken;
  end;

begin
  ContextName := LowerCase(AContextTagName);

  if (AContextNamespaceURI = SvgNS) or (AContextNamespaceURI = MathMLNS) then
    Exit(BuildFragmentForeign(ASource, ContextName, AContextNamespaceURI, AContextEncoding, AScriptingEnabled));

  // Fragment contexts handled by the full insertion-mode machinery. Synthetic
  // ancestors/context tags are removed; only their parsed children are returned.
  if ContextName = 'select' then
    Exit(BuildFragmentFull(ASource, '<select>', '</select>', 'select', AScriptingEnabled));
  if ContextName = 'template' then
    Exit(BuildFragmentTemplate(ASource, AScriptingEnabled));
  if ContextName = 'table' then
    Exit(BuildFragmentFull(ASource, '<table>', '</table>', 'table', AScriptingEnabled));
  if ContextName = 'caption' then
    Exit(BuildFragmentFull(ASource, '<table><caption>', '</caption></table>', 'caption', AScriptingEnabled));
  if ContextName = 'colgroup' then
    Exit(BuildFragmentFull(ASource, '<table><colgroup>', '</colgroup></table>', 'colgroup', AScriptingEnabled));
  if (ContextName = 'tbody') or (ContextName = 'thead') or (ContextName = 'tfoot') then
    Exit(BuildFragmentFull(ASource, '<table><' + ContextName + '>', '</' + ContextName + '></table>', ContextName, AScriptingEnabled));
  if ContextName = 'tr' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr>', '</tr></tbody></table>', 'tr', AScriptingEnabled));
  if ContextName = 'td' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr><td>', '</td></tr></tbody></table>', 'td', AScriptingEnabled));
  if ContextName = 'th' then
    Exit(BuildFragmentFull(ASource, '<table><tbody><tr><th>', '</th></tr></tbody></table>', 'th', AScriptingEnabled));
  // body/head/html contexts need the real insertion-mode machinery (the
  // simple loop below would materialize the source's own body/html tags).
  if (ContextName = 'body') or (ContextName = 'head') or (ContextName = 'html') then
    Exit(BuildFragmentFull(ASource, '<' + ContextName + '>', '</' + ContextName + '>', ContextName, AScriptingEnabled));

  Tokens := TokenizeFragmentSource(ASource, AContextTagName, AScriptingEnabled);
  if ContextName = 'div' then
  begin
    // In-body fragment contexts share the document insertion-mode machinery.
    // A synthetic <div> supplies the context; its children are returned, not it.
    Result := TGpDocumentFragment.Create;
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
      if (Tok.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and SameText(Tok.Name, 'body') then
        Continue;   // ignored in in-body fragment parsing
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

    var BuiltDoc := BuildTokens(SyntheticTokens, True, '', '', AScriptingEnabled);
    try
      ContextRoot := FindFirstNamedNS(BuiltDoc, 'div', HtmlNS);
      if ContextRoot <> nil then
        while ContextRoot.ChildCount > 0 do
        begin
          Child := ContextRoot.Child[0];
          ContextRoot.RemoveChild(Child);
          AppendNode(Result, Child);
        end;
    finally
      BuiltDoc.Free;
    end;
    Exit;
  end;
  Document := TGpDocumentFragment.Create;
  Stack := TList<TGpNode>.Create;
  ContextRoot := nil;
  FragBase := 0;
  try
    Stack.Add(Document);
    // PLAN 24.a: synthetic context element (not part of output); children go inside it
    if AContextTagName <> '' then
    begin
      ContextRoot := NewElement(LowerCase(AContextTagName));
      Stack.Add(ContextRoot);
      FragBase := 1;
    end;
    SkipLF := False;
    for var T in Tokens do
    begin
      Current := Stack[Stack.Count - 1];
      var CurText := T.Data;
      if SkipLF then
      begin
        SkipLF := False;
        if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and (Length(CurText) > 0) and (CurText[1] = #10) then
          CurText := Copy(CurText, 2, MaxInt);
      end;
      case T.Kind of
        gpHtmlEOF:
          Break;
        TGpHtmlTokenKind.gpHtmlDoctype:
          begin
            Child := NewDoctypeNode(T);
            AppendNode(Document, Child);
          end;
        TGpHtmlTokenKind.gpHtmlText:
          begin
            AppendTextTo(Current, StringReplace(CurText, #0, '', [rfReplaceAll]));
          end;
        TGpHtmlTokenKind.gpHtmlComment, TGpHtmlTokenKind.gpHtmlProcessingInstruction:
          begin
            Child := NewCommentOrPiNode(T);
            AppendNode(Current, Child);
          end;
        TGpHtmlTokenKind.gpHtmlCData:
          begin
            Child := TGpCData.Create(T.Data);
            AppendNode(Current, Child);
          end;
        gpHtmlStartTag:
          begin
            var EName := T.Name;
            // In-body insertion mode ignores table-structure, frame and
            // head start tags (the contexts reaching this loop are in-body).
            if SameText(EName, 'caption') or SameText(EName, 'col') or
               SameText(EName, 'colgroup') or SameText(EName, 'body') or
               SameText(EName, 'html') or
               (SameText(EName, 'frame') and not SameText(ContextName, 'frameset')) or
               SameText(EName, 'head') or SameText(EName, 'tbody') or
               SameText(EName, 'td') or SameText(EName, 'tfoot') or
               SameText(EName, 'th') or SameText(EName, 'thead') or
               SameText(EName, 'tr') then
              Continue;
            if SameText(EName, 'image') then EName := 'img';
            if SameText(EName, 'pre') or SameText(EName, 'listing') or
               SameText(EName, 'textarea') then
              SkipLF := True;
            Element := NewElementWithAttrs(EName, HtmlNS, T.Attributes);
            AppendNode(Current, Element);
            if not (IsVoidElement(EName) or SameText(EName, 'keygen') or
                    SameText(EName, 'basefont') or SameText(EName, 'bgsound')) then
              Stack.Add(Element);
          end;
        gpHtmlEndTag:
          begin
            // PLAN 24.a: `</context>` (matching the synthetic context root) ignored:
            // PopUntil searches only within FragBase+1.., so context root can't match.
            TopMatch := -1;
            // search only within context (not past ContextRoot at index FragBase)
            for J := Stack.Count - 1 downto FragBase + 1 do
              if SameText(Stack[J].Name, T.Name) then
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
        AppendNode(Document, C);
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
    gpHtmlImInTemplate,
    // Scripting-disabled <noscript> in head
    gpHtmlImInHeadNoscript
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

function WhitespaceCharsOnly(const S: string): string;
begin
  Result := '';
  for var C in S do
    if (C = ' ') or (C = #9) or (C = #10) or (C = #13) or (C = #12) then
      Result := Result + C;
end;

function LeadingWhitespace(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and ((S[I] = ' ') or (S[I] = #9) or (S[I] = #10) or
    (S[I] = #13) or (S[I] = #12)) do
    Inc(I);
  Result := Copy(S, 1, I - 1);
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

// WHATWG initial insertion mode: a DOCTYPE token matching these conditions
// sets quirks mode (compared ASCII case-insensitively).
function IsQuirksDoctype(const AToken: TGpHtmlToken): Boolean;
const
  QuirksPublicExact: array[0..2] of string = (
    '-//w3o//dtd w3 html strict 3.0//en//',
    '-/w3c/dtd html 4.0 transitional/en',
    'html');
  QuirksPublicPrefixes: array[0..54] of string = (
    '+//silmaril//dtd html pro v0r11 19970101//',
    '-//as//dtd html 3.0 aswedit + extensions//',
    '-//advasoft ltd//dtd html 3.0 aswedit + extensions//',
    '-//ietf//dtd html 2.0 level 1//',
    '-//ietf//dtd html 2.0 level 2//',
    '-//ietf//dtd html 2.0 strict level 1//',
    '-//ietf//dtd html 2.0 strict level 2//',
    '-//ietf//dtd html 2.0 strict//',
    '-//ietf//dtd html 2.0//',
    '-//ietf//dtd html 2.1e//',
    '-//ietf//dtd html 3.0//',
    '-//ietf//dtd html 3.2 final//',
    '-//ietf//dtd html 3.2//',
    '-//ietf//dtd html 3//',
    '-//ietf//dtd html level 0//',
    '-//ietf//dtd html level 1//',
    '-//ietf//dtd html level 2//',
    '-//ietf//dtd html level 3//',
    '-//ietf//dtd html strict level 0//',
    '-//ietf//dtd html strict level 1//',
    '-//ietf//dtd html strict level 2//',
    '-//ietf//dtd html strict level 3//',
    '-//ietf//dtd html strict//',
    '-//ietf//dtd html//',
    '-//metrius//dtd metrius presentational//',
    '-//microsoft//dtd internet explorer 2.0 html strict//',
    '-//microsoft//dtd internet explorer 2.0 html//',
    '-//microsoft//dtd internet explorer 2.0 tables//',
    '-//microsoft//dtd internet explorer 3.0 html strict//',
    '-//microsoft//dtd internet explorer 3.0 html//',
    '-//microsoft//dtd internet explorer 3.0 tables//',
    '-//netscape comm. corp.//dtd html//',
    '-//netscape comm. corp.//dtd strict html//',
    '-//o''reilly and associates//dtd html 2.0//',
    '-//o''reilly and associates//dtd html extended 1.0//',
    '-//o''reilly and associates//dtd html extended relaxed 1.0//',
    '-//sq//dtd html 2.0 hotmetal + extensions//',
    '-//softquad software//dtd hotmetal pro 6.0::19990601::extensions to html 4.0//',
    '-//softquad//dtd hotmetal pro 4.0::19971010::extensions to html 4.0//',
    '-//spyglass//dtd html 2.0 extended//',
    '-//sun microsystems corp.//dtd hotjava html//',
    '-//sun microsystems corp.//dtd hotjava strict html//',
    '-//w3c//dtd html 3 1995-03-24//',
    '-//w3c//dtd html 3.2 draft//',
    '-//w3c//dtd html 3.2 final//',
    '-//w3c//dtd html 3.2//',
    '-//w3c//dtd html 3.2s draft//',
    '-//w3c//dtd html 4.0 frameset//',
    '-//w3c//dtd html 4.0 transitional//',
    '-//w3c//dtd html experimental 19960712//',
    '-//w3c//dtd html experimental 970421//',
    '-//w3c//dtd w3 html//',
    '-//w3o//dtd w3 html 3.0//',
    '-//webtechs//dtd mozilla html 2.0//',
    '-//webtechs//dtd mozilla html//'
  );
var
  Pub: string;
begin
  Result := False;
  if AToken.ForceQuirks then Exit(True);
  if LowerCase(AToken.Name) <> 'html' then Exit(True);
  Pub := LowerCase(AToken.PublicId);
  if SameText(AToken.SystemId, 'http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd') then
    Exit(True);
  for var Exact in QuirksPublicExact do
    if Pub = Exact then Exit(True);
  for var Prefix in QuirksPublicPrefixes do
    if Pub.StartsWith(Prefix) then Exit(True);
  if AToken.SystemId = '' then
    if Pub.StartsWith('-//w3c//dtd html 4.01 frameset//') or
       Pub.StartsWith('-//w3c//dtd html 4.01 transitional//') then
      Exit(True);
end;

// WHATWG initial insertion mode: limited-quirks conditions (ASCII
// case-insensitive). Only reached when not quirks.
function IsLimitedQuirksDoctype(const AToken: TGpHtmlToken): Boolean;
var
  Pub: string;
begin
  Pub := LowerCase(AToken.PublicId);
  Result :=
    Pub.StartsWith('-//w3c//dtd xhtml 1.0 frameset//') or
    Pub.StartsWith('-//w3c//dtd xhtml 1.0 transitional//') or
    ((AToken.SystemId <> '') and
     (Pub.StartsWith('-//w3c//dtd html 4.01 frameset//') or
      Pub.StartsWith('-//w3c//dtd html 4.01 transitional//')));
end;

function DocumentModeForDoctype(const AToken: TGpHtmlToken): TGpDocumentMode;
begin
  if IsQuirksDoctype(AToken) then
    Result := gpDocQuirks
  else if IsLimitedQuirksDoctype(AToken) then
    Result := gpDocLimitedQuirks
  else
    Result := gpDocNoQuirks;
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

class procedure TGpHtmlTreeBuilder.ActivateDeclarativeShadowRoots(ARoot: TGpNode);
begin
  var Index := 0;
  while Index < ARoot.ChildCount do
  begin
    var Child := ARoot.Child[Index];
    if Child is TGpTemplateElement then
    begin
      var Template := TGpTemplateElement(Child);
      var Shadow: TGpShadowRoot := nil;
      if (ARoot is TGpElement) and Template.HasAttributeNS('', 'shadowrootmode') then
        Shadow := TGpElement(ARoot).AttachDeclarativeShadow(Template);
      if Shadow <> nil then
      begin
        while Template.Content.FirstChild <> nil do
          Shadow.AppendChild(Template.Content.FirstChild);
        var Before := Template.PreviousSibling;
        var After := Template.NextSibling;
        ARoot.RemoveChild(Template).Free;
        if (Before is TGpText) and (After is TGpText) then
        begin
          Before.Data := Before.Data + After.Data;
          ARoot.RemoveChild(After).Free;
        end;
        ActivateDeclarativeShadowRoots(Shadow);
        Continue;
      end
      else
        ActivateDeclarativeShadowRoots(Template.Content);
    end
    else if Child is TGpElement then
      ActivateDeclarativeShadowRoots(Child);
    Inc(Index);
  end;
end;

class function TGpHtmlTreeBuilder.Build(const ASource: string; const AScriptingEnabled,
  AAllowDeclarativeShadowRoots: Boolean): TGpDocument;
begin
  Result := BuildTokens(TokenizeSource(ASource, AScriptingEnabled), False, '', '',
    AScriptingEnabled, AAllowDeclarativeShadowRoots);
end;

class function TGpHtmlTreeBuilder.BuildTokens(const ATokens: TArray<TGpHtmlToken>; const AIsFragment: Boolean;
  const AFragRootName: string; const AFragRootNS: string;
  const AScriptingEnabled, AAllowDeclarativeShadowRoots: Boolean): TGpDocument;
var
  Tokens: TArray<TGpHtmlToken>;
  Document: TGpDocument;
  Html, Head, Body, Element: TGpElement;
  Child, Match: TGpNode;
  Stack: TList<TGpNode>;
  Formatting: TList<TGpNode>;   // PLAN 23.c
  DeclarativeTemplates: TObjectList<TGpTemplateElement>;
  Mode: TGpHtmlInsertionMode;
  TemplateModes: TList<TGpHtmlInsertionMode>;  // PLAN 23.e: mode saved per open <template> level
  FramesetOk: Boolean;   // WHATWG frameset-ok flag (initially "ok")
  SkipNextLF: Boolean;   // ignore a leading LF after <pre>/<listing>/<textarea>
  IsQuirks: Boolean;     // Document mode (quirks suppresses the p/table rule)
  FormPointer: TGpNode;  // WHATWG form element pointer (non-owning)
  FosterParent: Boolean; // foster-parenting flag for in-body processing in table modes
  AfterHeadReturn: Boolean; // rawtext element opened from after-head; restore mode on its end tag
  TokIdx, N2: Integer;
  LName: string;
  T: TGpHtmlToken;
  Reprocess: Boolean;


  function Top: TGpNode;
  begin
    if Stack.Count = 0 then Result := Document else Result := Stack[Stack.Count - 1];
  end;

  procedure Pop;
  begin
    if Stack.Count > 0 then Stack.Delete(Stack.Count - 1);
  end;

  // WHATWG scope markers: the default-scope element list (HTML applet,
  // caption, html, table, td, th, marquee, object, select, template; MathML
  // mi/mo/mn/ms/mtext/annotation-xml; SVG foreignObject/desc/title), plus
  // button for button scope.
  function IsScopeMarker(const ANode: TGpNode; const AButton: Boolean): Boolean;
  begin
    if ANode.NamespaceURI = MathMLNS then
      Exit((ANode.Name = 'mi') or (ANode.Name = 'mo') or (ANode.Name = 'mn') or
        (ANode.Name = 'ms') or (ANode.Name = 'mtext') or (ANode.Name = 'annotation-xml'));
    if ANode.NamespaceURI = SvgNS then
      Exit((ANode.Name = 'foreignObject') or (ANode.Name = 'desc') or (ANode.Name = 'title'));
    if AButton and (ANode.Name = 'button') then Exit(True);
    Result := (ANode.Name = 'applet') or (ANode.Name = 'caption') or
      (ANode.Name = 'html') or (ANode.Name = 'table') or (ANode.Name = 'td') or
      (ANode.Name = 'th') or (ANode.Name = 'marquee') or (ANode.Name = 'object') or
      (ANode.Name = 'select') or (ANode.Name = 'template');
  end;

  function IsHtmlNodeNamed(const ANode: TGpNode; const AName: string): Boolean;
  begin
    Result := (ANode.Name = AName) and
      ((ANode.NamespaceURI = HtmlNS) or (ANode.NamespaceURI = ''));
  end;

  // Button scope.
  function HasInScope(const AName: string): Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := Stack[J];
      if IsHtmlNodeNamed(N, AName) then Exit(True);
      if IsScopeMarker(N, True) then Exit(False);
    end;
    Result := False;
  end;

  // Default scope (no button marker); used by most end-tag rules.
  function HasInDefaultScope(const AName: string): Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := Stack[J];
      if IsHtmlNodeNamed(N, AName) then Exit(True);
      if IsScopeMarker(N, False) then Exit(False);
    end;
    Result := False;
  end;

  // Default-scope search for a specific element (form end-tag rule).
  function HasNodeInDefaultScope(const ANode: TGpNode): Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := Stack[J];
      if N = ANode then Exit(True);
      if IsScopeMarker(N, False) then Exit(False);
    end;
    Result := False;
  end;

  // List-item scope: default scope markers plus ol/ul (for </li>).
  function HasInListItemScope(const AName: string): Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := Stack[J];
      if IsHtmlNodeNamed(N, AName) then Exit(True);
      if IsScopeMarker(N, False) or IsHtmlNodeNamed(N, 'ol') or
         IsHtmlNodeNamed(N, 'ul') then
        Exit(False);
    end;
    Result := False;
  end;

  // Default-scope search for a ruby element (template is a scope boundary).
  function HasRubyInScope: Boolean;
  begin
    for var J := Stack.Count - 1 downto 0 do
    begin
      var N := Stack[J];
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
      if Stack[K].Name = AName then
      begin
        Match := Stack[K];
        Break;
      end;
    if Match <> nil then
    begin
      while (Stack.Count > 0) and (Top <> Match) do Pop;
      Pop;
    end;
  end;

  procedure FosterParentNode(const ANode: TGpNode); forward;
  function FindTableInStack: TGpNode; forward;

  // Insert an HTML element and push it on the stack. The token's
  // self-closing flag is ignored for HTML elements (it is acknowledged
  // only for void and foreign elements); APopImmediately is for the
  // insert-and-pop rules (basefont/bgsound/link/meta/keygen).
  procedure InsertElement(const AName: string; const AAttrs: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean;
    const APopImmediately: Boolean = False);
  begin
    Element := NewElementWithAttrs(AName, HtmlNS, AAttrs);
    if FosterParent and ((Top.Name = 'table') or (Top.Name = 'tbody') or
       (Top.Name = 'thead') or (Top.Name = 'tfoot') or (Top.Name = 'tr')) then
      FosterParentNode(Element)
    else
      AppendNode(Top, Element);
    if not IsVoidElement(AName) and not APopImmediately then
      Stack.Add(Element);
  end;

  // HTML tree-construction dispatcher: choose HTML vs foreign insertion.
  function IsMathMLTextIntegrationPoint(const ANode: TGpNode): Boolean;
  begin
    Result := (ANode <> nil) and (ANode.NamespaceURI = MathMLNS) and
      ((ANode.Name = 'mi') or (ANode.Name = 'mo') or (ANode.Name = 'mn') or
       (ANode.Name = 'ms') or (ANode.Name = 'mtext'));
  end;

  function FindAttributeValue(const ANode: TGpNode; const AName: string; out AValue: string): Boolean;
  begin
    AValue := '';
    if (ANode = nil) or not (ANode is TGpElement) then Exit(False);
    Result := TGpElement(ANode).GetAttribute(AName, AValue);
  end;

  function IsHtmlIntegrationPoint(const ANode: TGpNode): Boolean;
  var
    Encoding: string;
  begin
    Result := False;
    if ANode = nil then Exit;
    if ANode.NamespaceURI = SvgNS then
      Exit((ANode.Name = 'foreignObject') or (ANode.Name = 'desc') or (ANode.Name = 'title'));
    if ANode.NamespaceURI <> MathMLNS then Exit;
    if ANode.Name = 'annotation-xml' then
    begin
      if FindAttributeValue(ANode, 'encoding', Encoding) then
        Result := SameText(Encoding, 'text/html') or SameText(Encoding, 'application/xhtml+xml');
    end;
  end;

  function ShouldProcessInHTML(const AT: TGpHtmlToken): Boolean;
  var
    CurrentNode: TGpNode;
  begin
    Result := True;
    if Stack.Count = 0 then Exit;
    CurrentNode := Stack[Stack.Count - 1];
    if (CurrentNode = nil) or (CurrentNode.NamespaceURI = HtmlNS) then Exit;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlEOF then Exit;

    if IsMathMLTextIntegrationPoint(CurrentNode) then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
      begin
        if (AT.Name <> 'mglyph') and (AT.Name <> 'malignmark') then Exit;
      end
      else if (AT.Kind = TGpHtmlTokenKind.gpHtmlText) or (AT.Kind = TGpHtmlTokenKind.gpHtmlCData) then
        Exit;
    end;

    if (CurrentNode.NamespaceURI = MathMLNS) and (CurrentNode.Name = 'annotation-xml') and
       (AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (AT.Name = 'svg') then
      Exit;

    if IsHtmlIntegrationPoint(CurrentNode) then
      if (AT.Kind = TGpHtmlTokenKind.gpHtmlStartTag) or (AT.Kind = TGpHtmlTokenKind.gpHtmlText) or
         (AT.Kind = TGpHtmlTokenKind.gpHtmlCData) then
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

  // The synthetic root element of a foreign fragment (the context element
  // is not in the fragment stack in the spec algorithm; it acts as the
  // adjusted current node, so breakouts/end tags stop there).
  function IsFragRootNode(const ANode: TGpNode): Boolean;
  begin
    Result := (AFragRootName <> '') and (ANode <> nil) and
      SameText(ANode.Name, AFragRootName) and (ANode.NamespaceURI = AFragRootNS);
  end;

  procedure PopForeignContentToHtml;
  var
    CurrentNode: TGpNode;
  begin
    while Stack.Count > 0 do
    begin
      CurrentNode := Stack[Stack.Count - 1];
      if CurrentNode = nil then
      begin
        Pop;
        Continue;
      end;
      if (CurrentNode.NamespaceURI = HtmlNS) or IsMathMLTextIntegrationPoint(CurrentNode) or
         IsHtmlIntegrationPoint(CurrentNode) or IsFragRootNode(CurrentNode) then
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
    CurrentNode, Node: TGpNode;
    CurrentNamespace, EndName: string;
    Data: string;
  begin
    Result := False;
    case AT.Kind of
      TGpHtmlTokenKind.gpHtmlText:
        begin
          // Non-whitespace foreign text clears the frameset-ok flag.
          for var Ch in AT.Data do
            if (Ch <> ' ') and (Ch <> #9) and (Ch <> #10) and (Ch <> #13) and
               (Ch <> #12) and (Ch <> #0) then
              FramesetOk := False;
          Data := StringReplace(AT.Data, #0, #$FFFD, [rfReplaceAll]);
          // A <plaintext> element in foreign content does not switch the
          // tokenizer to the plaintext state: a following </plaintext> in
          // the text closes it (tokenizer limitation workaround).
          if Top.Name = 'plaintext' then
          begin
            var PlainPos := Pos('</plaintext>', LowerCase(Data));
            if PlainPos > 0 then
            begin
              InsertText(Copy(Data, 1, PlainPos - 1));
              Pop;
              var Rest := Copy(Data, PlainPos + Length('</plaintext>'), MaxInt);
              if Rest <> '' then InsertText(Rest);
              Exit;
            end;
          end;
          InsertText(Data);
        end;
      TGpHtmlTokenKind.gpHtmlComment, TGpHtmlTokenKind.gpHtmlProcessingInstruction:
        AppendNode(Top, NewCommentOrPiNode(AT));
      TGpHtmlTokenKind.gpHtmlDoctype:
        ; // ignored in foreign content
      TGpHtmlTokenKind.gpHtmlCData:
        begin
          for var Ch in AT.Data do
            if (Ch <> ' ') and (Ch <> #9) and (Ch <> #10) and (Ch <> #13) and
               (Ch <> #12) and (Ch <> #0) then
              FramesetOk := False;
          InsertText(StringReplace(AT.Data, #0, #$FFFD, [rfReplaceAll]));
        end;
      TGpHtmlTokenKind.gpHtmlStartTag:
        begin
          if IsForeignBreakoutStartTag(AT) then
          begin
            PopForeignContentToHtml;
            Exit(True);
          end;
          CurrentNode := Stack[Stack.Count - 1];
          CurrentNamespace := CurrentNode.NamespaceURI;
          InsertForeignElement(CurrentNamespace, AT.Name, AT.Attributes, AT.SelfClosing);
        end;
      TGpHtmlTokenKind.gpHtmlEndTag:
        begin
          EndName := LowerCase(AT.Name);
          if (EndName = 'br') or (EndName = 'p') then
          begin
            // Pop until the last integration point / HTML element, then
            // reprocess in the HTML insertion mode.
            J := Stack.Count - 1;
            while J >= 0 do
            begin
              Node := Stack[J];
              if (Node.NamespaceURI = HtmlNS) or IsMathMLTextIntegrationPoint(Node) or
                 IsHtmlIntegrationPoint(Node) or IsFragRootNode(Node) then
                Break;
              Dec(J);
            end;
            if J < 0 then Exit;
            while Stack.Count > J + 1 do Pop;
            Exit(True);
          end;
          // Any other end tag: scan down without popping; a foreign match
          // pops to it, an HTML element means reprocess in HTML content.
          J := Stack.Count - 1;
          while J > 0 do
          begin
            Node := Stack[J];
            if (LowerCase(Node.Name) = EndName) and (Node.NamespaceURI <> HtmlNS) then
            begin
              while Stack.Count - 1 >= J do Pop;
              Exit;
            end;
            Dec(J);
            if Stack[J].NamespaceURI = HtmlNS then
              Exit(True); // reprocess in HTML insertion mode (no popping)
          end;
        end;
    end;
  end;

  procedure InsertText(const AData: string);
  begin
    AppendTextTo(Top, AData);
  end;

  procedure EnsureHtml;
  begin
    if Html = nil then
    begin
      Html := NewElement('html');
      AppendNode(Document, Html);
      Stack.Add(Html);
    end;
  end;

  procedure EnsureHead;
  begin
    if Head = nil then
    begin
      Head := NewElement('head');
      AppendNode(Html, Head);
    end;
  end;

  procedure EnsureBody;
  begin
    if Body = nil then
    begin
      Body := NewElement('body');
      AppendNode(Html, Body);
    end;
  end;

  procedure ResetStackToHtml;
  begin
    Stack.Clear;
    Stack.Add(Html);
  end;

  procedure MergeAttributes(const Target: TGpElement; const AAttrs: TArray<TGpHtmlAttribute>);
  begin
    Target.AppendMissingAttributes(ConvertAttrs(AAttrs, Target.NamespaceURI));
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

  // ---------- PLAN 23.c: active formatting + adoption agency ----------

  procedure InsertForeignElement(const ANamespaceURI, AName: string;
    const AAttrs: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean;
    const AFosterParent: Boolean);
  var
    LocalName: string;
  begin
    LocalName := AName;
    if ANamespaceURI = SvgNS then
      LocalName := AdjustSvgTagName(LocalName);
    Element := NewElementWithAttrs(LocalName, ANamespaceURI,
      PrepareForeignAttributes(ANamespaceURI, AAttrs));
    if AFosterParent then
      FosterParentNode(Element)
    else
      AppendNode(Top, Element);
    if not ASelfClosing then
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
      (AName = 'nav') or (AName = 'noembed') or (AName = 'noframes') or
      (AName = 'noscript') or (AName = 'object') or (AName = 'ol') or (AName = 'p') or
      (AName = 'param') or (AName = 'plaintext') or (AName = 'pre') or (AName = 'script') or
      (AName = 'search') or (AName = 'section') or (AName = 'select') or (AName = 'source') or
      (AName = 'style') or (AName = 'summary') or (AName = 'table') or (AName = 'tbody') or
      (AName = 'td') or (AName = 'template') or (AName = 'textarea') or (AName = 'tfoot') or
      (AName = 'th') or (AName = 'thead') or (AName = 'title') or (AName = 'tr') or
      (AName = 'track') or (AName = 'ul') or (AName = 'wbr') or (AName = 'xmp');
  end;

  // Special category, namespace-aware: the HTML list plus MathML
  // mi/mo/mn/ms/mtext/annotation-xml and SVG foreignObject/desc/title.
  function IsSpecialNode(const ANode: TGpNode): Boolean;
  begin
    if ANode.NamespaceURI = MathMLNS then
      Exit((ANode.Name = 'mi') or (ANode.Name = 'mo') or (ANode.Name = 'mn') or
        (ANode.Name = 'ms') or (ANode.Name = 'mtext') or (ANode.Name = 'annotation-xml'));
    if ANode.NamespaceURI = SvgNS then
      Exit((ANode.Name = 'foreignObject') or (ANode.Name = 'desc') or (ANode.Name = 'title'));
    Result := IsSpecialElement(ANode.Name);
  end;

  function IsFosterParentingParent(const AName: string): Boolean;
  begin
    Result := (AName = 'table') or (AName = 'tbody') or (AName = 'tfoot') or
      (AName = 'thead') or (AName = 'tr');
  end;

  function FindInStack(const ANode: TGpNode): Integer;
  var
    J: Integer;
  begin
    Result := -1;
    for J := Stack.Count - 1 downto 0 do
      if Stack[J] = ANode then
        Exit(J);
  end;

  function FindInFormattingList(const ANode: TGpNode): Integer;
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
    Node: TGpNode;
  begin
    Result := -1;
    for J := Formatting.Count - 1 downto 0 do
    begin
      Node := Formatting[J];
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
      var Node := Formatting[Formatting.Count - 1];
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
      if Stack[J].Name = 'template' then
        Exit(J);
  end;

  function ElementInStackAboveTemplate(const AName: string): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := Stack.Count - 1 downto 0 do
    begin
      if Stack[J].Name = 'template' then Break;
      if Stack[J].Name = AName then Exit(True);
    end;
  end;

  // WHATWG "in head" template start-tag rules, shared by every insertion
  // mode that can start a template: save the current mode on the template
  // mode stack, insert the element with an active-formatting marker, and
  // switch to "in template".
  procedure EnterTemplate(const AToken: TGpHtmlToken);
  begin
    FramesetOk := False;
    TemplateModes.Add(Mode);
    var Template := TGpTemplateElement(NewElementWithAttrs('template', HtmlNS, AToken.Attributes));
    var Host := Top;
    var Shadow: TGpShadowRoot := nil;
    if AAllowDeclarativeShadowRoots and not AIsFragment and (Stack.Count > 1) and
      (Host is TGpElement) and Template.HasAttributeNS('', 'shadowrootmode') then
      Shadow := TGpElement(Host).AttachDeclarativeShadow(Template);
    if Shadow <> nil then
    begin
      // The template stays on the stack as a scope marker but is never inserted.
      DeclarativeTemplates.Add(Template);
      Template.RedirectParserContent(Shadow);
    end
    else if FosterParent and IsFosterParentingParent(Host.Name) then
      FosterParentNode(Template)
    else
      AppendNode(Host, Template);
    Stack.Add(Template);
    Element := Template;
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
      if Stack[J].Name = 'table' then
      begin
        HasTableInScopeRoot := True;
        Break;
      end;
      if Stack[J].Name = 'template' then Break;
    end;
    if not HasTableInScopeRoot then Exit;
    while (Stack.Count > 0) and (Top.Name <> 'table') do Pop;
  end;

  function CloneElementForAdoption(const Src: TGpNode): TGpNode;
  begin
    Result := Src.Clone(False);
  end;

  procedure RemoveFromParent(const ANode: TGpNode);
  begin
    if (ANode <> nil) and (ANode.Parent <> nil) then
      ANode.Parent.RemoveChild(ANode);
  end;

  procedure InsertNodeAtLocation(const AParent: TGpNode; const ANode: TGpNode);
  var
    J: Integer;
    HasTable: Boolean;
  begin
    if ANode = nil then Exit;
    if not IsFosterParentingParent(AParent.Name) then
    begin
      AppendNode(AParent, ANode);
      Exit;
    end;
    HasTable := False;
    for J := Stack.Count - 1 downto 0 do
      if Stack[J].Name = 'table' then
      begin
        HasTable := True;
        Break;
      end;
    if HasTable then
      FosterParentNode(ANode)
    else
      AppendNode(AParent, ANode);
  end;

  function AttributesEqual(const A, B: TGpAttrInit): Boolean;
  begin
    Result := (A.Name = B.Name) and (A.Value = B.Value) and (A.HasValue = B.HasValue);
  end;

  function AttributeListsEqual(const A, B: TArray<TGpAttrInit>): Boolean;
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
    Node: TGpNode;
  begin
    Candidate := -1;
    Count := 0;
    for J := Formatting.Count - 1 downto 0 do
    begin
      Node := Formatting[J];
      if Node = nil then Break;
      if (Node.Name = AName) and AttributeListsEqual(TGpElement(Node).AttributeInits,
         ConvertAttrs(AAttributes, Node.NamespaceURI)) then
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
    Entry, MostRecent, Current, NewNode: TGpNode;
  begin
    if Formatting.Count = 0 then Exit;
    MostRecent := Formatting[Formatting.Count - 1];
    if (MostRecent = nil) or (FindInStack(MostRecent) >= 0) then Exit;

    EntryPos := Formatting.Count - 1;
    LastPos := EntryPos;
    while True do
    begin
      Dec(EntryPos);
      if EntryPos = -1 then Break;
      if Formatting[EntryPos] = nil then Break;
      if FindInStack(Formatting[EntryPos]) >= 0 then Break;
    end;

    while EntryPos < LastPos do
    begin
      Inc(EntryPos);
      Entry := Formatting[EntryPos];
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
    Node: TGpNode;
  begin
    for J := Stack.Count - 1 downto 0 do
    begin
      Node := Stack[J];
      if Node.Name = AName then
      begin
        GenerateImpliedEndTags(AName);
        while Stack.Count - 1 >= J do Pop;
        Exit;
      end;
      if IsSpecialNode(Node) then Exit;
    end;
  end;

  function AdoptionAgency(const ASubject: string): Boolean;
  var
    J, InnerLoopCounter, OuterLoopCounter: Integer;
    FormattingEltListPos, FormattingEltStackPos, FurthestBlockPos: Integer;
    NodeListPos, NodePos, Bookmark: Integer;
    BookmarkMoved: Boolean;
    FormattingElt, FurthestBlock, CommonAncestor: TGpNode;
    Node, LastNode, CloneNode, FormattingClone: TGpNode;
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

      FormattingElt := Formatting[FormattingEltListPos];
      FormattingEltStackPos := FindInStack(FormattingElt);
      if FormattingEltStackPos < 0 then
      begin
        Formatting.Delete(FormattingEltListPos);
        Exit;
      end;

      ScopeOk := True;
      for J := Stack.Count - 1 downto FormattingEltStackPos + 1 do
        if IsScopeMarker(Stack[J], False) then
        begin
          ScopeOk := False;
          Break;
        end;
      if not ScopeOk then Exit;

      FurthestBlockPos := FormattingEltStackPos + 1;
      while FurthestBlockPos <= Stack.Count - 1 do
      begin
        if IsSpecialNode(Stack[FurthestBlockPos]) then Break;
        Inc(FurthestBlockPos);
      end;

      if FurthestBlockPos > Stack.Count - 1 then
      begin
        while Stack.Count - 1 >= FormattingEltStackPos do Pop;
        Formatting.Delete(FormattingEltListPos);
        Exit;
      end;

      FurthestBlock := Stack[FurthestBlockPos];
      if FormattingEltStackPos = 0 then
        CommonAncestor := nil
      else
        CommonAncestor := Stack[FormattingEltStackPos - 1];
      Bookmark := FormattingEltListPos;
      BookmarkMoved := False;

      NodePos := FurthestBlockPos;
      LastNode := FurthestBlock;
      InnerLoopCounter := 0;

      while True do
      begin
        Inc(InnerLoopCounter);
        Dec(NodePos);
        if NodePos = FormattingEltStackPos then Break;
        if (NodePos < 0) or (NodePos >= Stack.Count) then Break;

        Node := Stack[NodePos];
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

        if not BookmarkMoved then
        begin
          Bookmark := NodeListPos + 1;
          BookmarkMoved := True;
        end;

        CloneNode := CloneElementForAdoption(Node);
        Formatting[NodeListPos] := CloneNode;
        Stack[NodePos] := CloneNode;
        Node := CloneNode;
        AppendNode(Node, LastNode);   // moves LastNode under the replacement clone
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
        AppendNode(FormattingClone, FurthestBlock.Child[0]);
      AppendNode(FurthestBlock, FormattingClone);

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
  procedure CloseTable; forward;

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
        if LName = 'body' then
        begin
          if HasInDefaultScope('body') then Mode := gpHtmlImAfterBody;
          Exit;
        end;
        if LName = 'html' then
        begin
          if HasInDefaultScope('body') then
          begin
            Mode := gpHtmlImAfterBody;
            Reprocess := True;
          end;
          Exit;
        end;
        if LName = 'p' then
        begin
          if HasInScope('p') then CloseP
          else begin InsertElement('p', nil, False); CloseP; end;
          Exit;
        end;
        if LName = 'li' then
        begin
          if HasInListItemScope('li') then
          begin
            GenerateImpliedEndTags('li');
            PopUntil('li');
          end;
          Exit;
        end;
        if (LName = 'dt') or (LName = 'dd') then
        begin
          if HasInDefaultScope(LName) then
          begin
            GenerateImpliedEndTags(LName);
            PopUntil(LName);
          end;
          Exit;
        end;
        if LName = 'option' then
        begin
          if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
          Exit;
        end;
        if LName = 'optgroup' then
        begin
          if (Stack.Count > 0) and (Top.Name = 'option') and
             (Stack.Count > 1) and (Stack[Stack.Count - 2].Name = 'optgroup') then
            Pop;
          if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
          Exit;
        end;
        if LName = 'button' then
        begin
          if HasInScope('button') then
          begin
            GenerateImpliedEndTags('');
            PopUntil('button');
          end;
          Exit;
        end;
        if (LName = 'h1') or (LName = 'h2') or (LName = 'h3') or
           (LName = 'h4') or (LName = 'h5') or (LName = 'h6') then
        begin
          // Heading end tag: if any heading is in scope, generate implied
          // end tags and pop elements until an h1-h6 element has been popped.
          var AnyHeading := False;
          for var HN in Stack do
            if (HN.Name = 'h1') or (HN.Name = 'h2') or (HN.Name = 'h3') or
               (HN.Name = 'h4') or (HN.Name = 'h5') or (HN.Name = 'h6') then
              AnyHeading := True;
          if AnyHeading and (HasInDefaultScope('h1') or HasInDefaultScope('h2') or HasInDefaultScope('h3') or
             HasInDefaultScope('h4') or HasInDefaultScope('h5') or HasInDefaultScope('h6')) then
          begin
            GenerateImpliedEndTags('');
            while Stack.Count > 0 do
            begin
              var Popped := Top.Name;
              Pop;
              if (Popped = 'h1') or (Popped = 'h2') or (Popped = 'h3') or
                 (Popped = 'h4') or (Popped = 'h5') or (Popped = 'h6') then Break;
            end;
          end;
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
          if HasInDefaultScope(LName) then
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
        if LName = 'form' then
        begin
          if FindTemplateInStack >= 0 then
          begin
            if HasInDefaultScope('form') then
            begin
              GenerateImpliedEndTags('');
              PopUntil('form');
            end;
          end
          else
          begin
            var FormNode := FormPointer;
            FormPointer := nil;
            if (FormNode <> nil) and HasNodeInDefaultScope(FormNode) then
            begin
              GenerateImpliedEndTags('');
              var FormPos := FindInStack(FormNode);
              if FormPos >= 0 then Stack.Delete(FormPos);
            end;
          end;
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        if (LName = 'address') or (LName = 'article') or (LName = 'aside') or
           (LName = 'blockquote') or (LName = 'center') or (LName = 'details') or
           (LName = 'dialog') or (LName = 'dir') or (LName = 'div') or
           (LName = 'dl') or (LName = 'fieldset') or (LName = 'figcaption') or
           (LName = 'figure') or (LName = 'footer') or (LName = 'header') or
           (LName = 'hgroup') or (LName = 'listing') or (LName = 'main') or
           (LName = 'menu') or (LName = 'nav') or (LName = 'ol') or
           (LName = 'pre') or (LName = 'search') or (LName = 'section') or
           (LName = 'summary') or (LName = 'ul') or (LName = 'form') then
        begin
          if HasInDefaultScope(LName) then
          begin
            GenerateImpliedEndTags('');
            PopUntil(LName);
          end;
          Exit;
        end;
        // Any other end tag: scan down; a special-category element stops
        // the scan (the token is ignored).
        AnyOtherEndTag(LName);
      end;
      Exit;
    end;
    // start tags
    // In-body rule: an <image> start tag is changed to <img> and reprocessed.
    if LName = 'image' then LName := 'img';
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
    // In-body rule: table-structure start tags are ignored when no table is
    // open; with a table open (foster-parented content) they are handled by
    // the in-table rules. <frame>/<head> starts are always ignored here.
    if (LName = 'frame') or (LName = 'head') then Exit;
    if (LName = 'caption') or (LName = 'col') or (LName = 'colgroup') or
       (LName = 'tbody') or (LName = 'td') or (LName = 'tfoot') or
       (LName = 'th') or (LName = 'thead') or (LName = 'tr') then
    begin
      if FindTableInStack <> nil then ProcInTable(AT);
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
      // Scan down: an earlier <li> is closed, but the scan stops at the
      // first special-category element (address/div/p/search/ul/...).
      N2 := Stack.Count - 1;
      while N2 >= 0 do
      begin
        var Nn := Stack[N2].Name;
        if Nn = 'li' then begin while Stack.Count - 1 >= N2 do Pop; Break; end;
        if IsSpecialNode(Stack[N2]) and (Nn <> 'address') and (Nn <> 'div') and (Nn <> 'p') then Break;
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
        var Nn := Stack[N2].Name;
        if (Nn = 'dt') or (Nn = 'dd') then begin while Stack.Count - 1 >= N2 do Pop; Break; end;
        if IsSpecialNode(Stack[N2]) and (Nn <> 'address') and (Nn <> 'div') and (Nn <> 'p') then Break;
        Dec(N2);
      end;
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'option' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'optgroup' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      ReconstructActiveFormatting;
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
    if LName = 'form' then
    begin
      if (FormPointer <> nil) and (FindTemplateInStack < 0) then Exit;
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      if FindTemplateInStack < 0 then FormPointer := Element;
      Exit;
    end;
    // A <table> start tag closes an open <p> only when not in quirks mode.
    if IsBlockCloseP(LName) and HasInScope('p') and
       not ((LName = 'table') and IsQuirks) then CloseP;
    if LName = 'plaintext' then
    begin
      if HasInScope('p') then CloseP;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'body' then
    begin
      // Reached only on reprocess paths (the global shortcut handles the
      // common case): ignored unless the second element is the body.
      if (Stack.Count < 2) or not IsHtmlNodeNamed(Stack[1], 'body') or
         (FindTemplateInStack >= 0) then Exit;
      FramesetOk := False;
      MergeAttributes(TGpElement(Stack[1]), AT.Attributes);
      Exit;
    end;
    if LName = 'frameset' then
    begin
      // Spec: ignore when frameset-ok is not ok, in a fragment case (the
      // second stack element is not the body), or with a template open.
      if not FramesetOk then Exit;
      if FindTemplateInStack >= 0 then Exit;
      if (Stack.Count < 2) or (Stack[1].Name <> 'body') then Exit;
      if Body = nil then Exit;
      if Body.Parent <> nil then
        Body.Parent.RemoveChild(Body);
      FormPointer := nil;   // the freed subtree may contain the form element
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
        var ActiveA := Formatting[ActiveAPos];
        AdoptionAgency('a');
        var StackPos := FindInStack(ActiveA);
        if StackPos >= 0 then Stack.Delete(StackPos);
        var FmtPos := FindInFormattingList(ActiveA);
        if FmtPos >= 0 then Formatting.Delete(FmtPos);
      end;
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Formatting.Add(Element);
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
      Formatting.Add(Element);
      Exit;
    end;
    if IsFormattingElement(LName) then
    begin
      ReconstructActiveFormatting;
      if (LName <> 'a') and (LName <> 'nobr') then
        MaybeForgetEarlierDuplicateFormattingElement(LName, AT.Attributes);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Formatting.Add(Element);   // PLAN 23.c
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
    // Head-content elements are processed by the in-head rules in body:
    // base/basefont/bgsound/link/meta are inserted and popped at once;
    // script/style/title/noframes use the generic raw-text/RCDATA
    // algorithm (inserted and left open for their end tag).
    if (LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
       (LName = 'link') or (LName = 'meta') then
    begin
      InsertElement(LName, AT.Attributes, True, True);
      Exit;
    end;
    if (LName = 'br') or (LName = 'img') or (LName = 'hr') or (LName = 'input') or
       (LName = 'embed') or (LName = 'area') or (LName = 'wbr') or (LName = 'keygen') or
       (LName = 'param') or (LName = 'source') or (LName = 'track') then
      ReconstructActiveFormatting;
    if (LName = 'pre') or (LName = 'listing') or (LName = 'textarea') then
      SkipNextLF := True;
    // Ordinary elements (span, menuitem, unknown elements, ...) reconstruct
    // the active formatting elements before insertion; block-level and
    // raw-text elements reaching here do not.
    if (LName = 'xmp') or (not IsBlockCloseP(LName) and not (LName = 'iframe') and
       not (LName = 'textarea') and not (LName = 'script') and not (LName = 'style') and
       not (LName = 'title') and not (LName = 'noframes') and
       not (AScriptingEnabled and (LName = 'noscript'))) then
      ReconstructActiveFormatting;
    InsertElement(LName, AT.Attributes, AT.SelfClosing, LName = 'keygen');
  end;

  // ---------- PLAN 23.d: table insertion modes + foster parenting ----------

  // WHATWG "table scope": search stops at html, table, or template
  // elements (the element being searched for counts if met first).
  function HasInTableScope(const AName: string): Boolean;
  var
    J: Integer;
    N: TGpNode;
  begin
    Result := False;
    for J := Stack.Count - 1 downto 0 do
    begin
      N := Stack[J];
      if IsHtmlNodeNamed(N, AName) then Exit(True);
      if IsHtmlNodeNamed(N, 'html') or IsHtmlNodeNamed(N, 'table') or
         IsHtmlNodeNamed(N, 'template') then Exit;
    end;
  end;

  function FindTableInStack: TGpNode;
  var
    I: Integer;
  begin
    Result := nil;
    for I := Stack.Count - 1 downto 0 do
      if SameText(Stack[I].Name, 'table') then
      begin
        Result := Stack[I];
        Exit;
      end;
  end;

  procedure FosterParentNode(const ANode: TGpNode);
  var
    Table: TGpNode;
    Parent: TGpNode;
    Prev: TGpNode;
    I: Integer;
  begin
    // If the last template is above the last table on the stack, the
    // adjusted insertion location is inside the template contents.
    for var J := Stack.Count - 1 downto 0 do
    begin
      if Stack[J].Name = 'template' then
      begin
        AppendNode(Stack[J], ANode);
        Exit;
      end;
      if Stack[J].Name = 'table' then Break;
    end;
    Table := FindTableInStack;
    if Table = nil then
    begin
      // No table open (e.g. table modes inside template contents): the
      // adjusted insertion location is inside the current node.
      AppendNode(Top, ANode);
      Exit;
    end;
    Parent := Table.Parent;
    if Parent = nil then
    begin
      AppendNode(Top, ANode);
      Exit;
    end;

    // Text nodes: merge with the previous sibling if it is text directly before the table
    if ANode.Kind = gpNodeText then
    begin
      Prev := nil;
      for I := 0 to Parent.ChildCount - 1 do
        if Parent.Child[I] = Table then
        begin
          if I > 0 then Prev := Parent.Child[I - 1];
          Break;
        end;
      if (Prev <> nil) and (Prev.Kind = gpNodeText) then
      begin
        Prev.Data := Prev.Data + ANode.Data;
        ANode.Free;
        Exit;
      end;
    end;

    // Insert ANode before Table in Parent's children
    for I := 0 to Parent.ChildCount - 1 do
      if Parent.Child[I] = Table then
      begin
        InsertNodeAt(Parent, ANode, I);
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
      N := Stack[Stack.Count - 1].Name;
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
      var IsTable := SameText(Top.Name, 'table');
      Pop;
      if IsTable then Break;
    end;
  end;

  procedure ResetInsertionMode; forward;

  procedure CloseTable;
  begin
    if not HasInTableScope('table') then Exit;
    PopUntilTable;
    ResetInsertionMode;
  end;

  function CurrentTableChild(const AName: string): TGpNode;
  // Find the last child of the current table with the given name, or nil.
  var
    Table: TGpNode;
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

  // Non-whitespace character data in a table context: reconstruct active
  // formatting elements, then insert at the adjusted location.
  procedure InsertTableText(const AData: string);
  begin
    ReconstructActiveFormatting;
    if IsFosterParentingParent(Top.Name) then
      FosterParentNode(TGpText.Create(AData))
    else
      InsertText(AData);
  end;

  procedure ProcInTable(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      // Character tokens go into the current node when it is not a table
      // context element (e.g. text of a <style>/<script> in the table).
      if not IsFosterParentingParent(Top.Name) then
      begin
        if not ((Top.Name = 'style') or (Top.Name = 'script') or (Top.Name = 'title') or
           (Top.Name = 'noframes')) then
          ReconstructActiveFormatting;
        InsertText(AT.Data);
      end
      else if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        InsertTableText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if (LName = 'style') or (LName = 'script') then
        begin
          PopUntil(LName);
          Exit;
        end;
        if LName = 'table' then
        begin
          CloseTable;
          Exit;
        end;
        if (LName = 'body') or (LName = 'html') or IsTableStructureElement(LName) then
          Exit;   // ignored in table
        // Any other end tag: process as in body with foster parenting.
        FosterParent := True;
        ProcInBody(AT);
        FosterParent := False;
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
      if (Stack.Count = 0) or not SameText(Stack[Stack.Count - 1].Name, 'colgroup') then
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
      if (Stack.Count = 0) or (not SameText(Stack[Stack.Count - 1].Name, 'tbody') and
        not SameText(Stack[Stack.Count - 1].Name, 'thead') and
        not SameText(Stack[Stack.Count - 1].Name, 'tfoot')) then
        InsertElement('tbody', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInRow;
      Exit;
    end;
    if IsCellElement(LName) then
    begin
      ClearStackBackToTable;
      if (Stack.Count = 0) or (not SameText(Stack[Stack.Count - 1].Name, 'tbody') and
        not SameText(Stack[Stack.Count - 1].Name, 'thead') and
        not SameText(Stack[Stack.Count - 1].Name, 'tfoot')) then
        InsertElement('tbody', nil, False);
      if not SameText(Stack[Stack.Count - 1].Name, 'tr') then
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
      // In-table form: ignored when the form pointer is set; otherwise
      // inserted into the table, set as the form pointer, and popped.
      if (FormPointer <> nil) and (FindTemplateInStack < 0) then Exit;
      Element := NewElement('form');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      AppendNode(Top, Element);
      if FindTemplateInStack < 0 then FormPointer := Element;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Foster parent select before the table (unless the current node is
      // not a table-context element), push onto stack, switch mode.
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      if IsFosterParentingParent(Top.Name) then
        FosterParentNode(Element)
      else
        AppendNode(Top, Element);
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
      InsertForeignElement(SvgNS, LName, AT.Attributes, AT.SelfClosing,
        IsFosterParentingParent(Top.Name));
      Exit;
    end;
    if LName = 'math' then
    begin
      InsertForeignElement(MathMLNS, LName, AT.Attributes, AT.SelfClosing,
        IsFosterParentingParent(Top.Name));
      Exit;
    end;
    if LName = 'a' then
    begin
      if FindFormattingBeforeMarker('a') >= 0 then
      begin
        var ActiveAPos := FindFormattingBeforeMarker('a');
        var ActiveA := Formatting[ActiveAPos];
        AdoptionAgency('a');
        var StackPos := FindInStack(ActiveA);
        if StackPos >= 0 then Stack.Delete(StackPos);
        var FmtPos := FindInFormattingList(ActiveA);
        if FmtPos >= 0 then Formatting.Delete(FmtPos);
      end;
      ReconstructActiveFormatting;
      Element := NewElement(LName);
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      if IsFosterParentingParent(Top.Name) then
        FosterParentNode(Element)
      else
        AppendNode(Top, Element);
      Stack.Add(Element);
      Formatting.Add(Element);
      Exit;
    end;
    if LName = 'frameset' then
    begin
      // Process as in body (the in-body frameset rule decides).
      ProcInBody(AT);
      Exit;
    end;
    if LName = 'input' then
    begin
      // Hidden inputs are inserted into the table; other inputs are
      // foster-parented by the anything-else rule below.
      var IsHidden := False;
      for var A in AT.Attributes do
        if SameText(A.Name, 'type') and SameText(A.Value, 'hidden') then
          IsHidden := True;
      if IsHidden then
      begin
        InsertElement(LName, AT.Attributes, True);
        Exit;
      end;
    end;
    // Anything else: process as in body with foster parenting (the mode
    // stays "in table"; insertion goes to the adjusted location).
    if IsFosterParentingElement(LName) then
    begin
      FosterParent := True;
      ProcInBody(AT);
      FosterParent := False;
      Exit;
    end;
  end;

  procedure ProcInTableBody(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if not IsFosterParentingParent(Top.Name) then
      begin
        if not ((Top.Name = 'style') or (Top.Name = 'script') or (Top.Name = 'title') or
           (Top.Name = 'noframes')) then
          ReconstructActiveFormatting;
        InsertText(AT.Data);
      end
      else if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        InsertTableText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if (LName = 'style') or (LName = 'script') then
        begin
          PopUntil(LName);
          Exit;
        end;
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
        // Anything else: process as in table.
        ProcInTable(AT);
        Exit;
      end;
      Exit;
    end;
    // start tags
    if LName = 'tr' then
    begin
      while Stack.Count > 0 do
      begin
        var CtxName3 := Top.Name;
        if (CtxName3 = 'tbody') or (CtxName3 = 'thead') or (CtxName3 = 'tfoot') or
           (CtxName3 = 'template') or (CtxName3 = 'html') then
          Break;
        Pop;
      end;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Mode := gpHtmlImInRow;
      Exit;
    end;
    if IsTableBodyElement(LName) then
    begin
      // Only if a table-body element is in table scope: pop it, reprocess
      // in table. Otherwise the token is ignored (e.g. in template contents
      // with no table-body element open).
      if HasInTableScope('tbody') or HasInTableScope('thead') or HasInTableScope('tfoot') then
      begin
        while Stack.Count > 0 do
        begin
          var PoppedBody := Top.Name;
          Pop;
          if IsTableBodyElement(PoppedBody) then Break;
        end;
        Mode := gpHtmlImInTable;
        Reprocess := True;
      end;
      Exit;
    end;
    if IsCellElement(LName) then
    begin
      while Stack.Count > 0 do
      begin
        var CtxName2 := Top.Name;
        if (CtxName2 = 'tbody') or (CtxName2 = 'thead') or (CtxName2 = 'tfoot') or
           (CtxName2 = 'template') or (CtxName2 = 'html') then
          Break;
        Pop;
      end;
      // <td>/<th> directly in table body: create implicit tr
      if not SameText(Stack[Stack.Count - 1].Name, 'tr') then
        InsertElement('tr', nil, False);
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table structure element in table body: only when a table-body
      // element is in scope (or a nested table start) switch to in-table
      // and reprocess; otherwise ignore the token.
      if (LName = 'table') or HasInTableScope('tbody') or
         HasInTableScope('thead') or HasInTableScope('tfoot') then
      begin
        Mode := gpHtmlImInTable;
        Reprocess := True;
      end;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Foster parent select before the table
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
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
    if (LName = 'form') or (LName = 'frameset') then
    begin
      ProcInTable(AT);
      Exit;
    end;
    if IsFosterParentingElement(LName) then
    begin
      // Process as in table (which fosters and delegates to in-body).
      ProcInTable(AT);
      Exit;
    end;
  end;

  procedure ProcInRow(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if not IsFosterParentingParent(Top.Name) then
      begin
        if not ((Top.Name = 'style') or (Top.Name = 'script') or (Top.Name = 'title') or
           (Top.Name = 'noframes')) then
          ReconstructActiveFormatting;
        InsertText(AT.Data);
      end
      else if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        InsertTableText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if (LName = 'style') or (LName = 'script') then
        begin
          PopUntil(LName);
          Exit;
        end;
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
        // Anything else: process as in table.
        ProcInTable(AT);
        Exit;
      end;
      Exit;
    end;
    // start tags
    if IsCellElement(LName) then
    begin
      while Stack.Count > 0 do
      begin
        var CtxName := Top.Name;
        if (CtxName = 'table') or (CtxName = 'tbody') or (CtxName = 'thead') or
           (CtxName = 'tfoot') or (CtxName = 'tr') or (CtxName = 'template') or
           (CtxName = 'html') then
          Break;
        Pop;
      end;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      InsertMarker;
      Mode := gpHtmlImInCell;
      Exit;
    end;
    if LName = 'tr' then
    begin
      if not HasInTableScope('tr') then Exit;
      PopUntil('tr');
      Mode := gpHtmlImInTableBody;
      Reprocess := True;
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      if not HasInTableScope('tr') then Exit;
      PopUntil('tr');
      ClearStackBackToTable;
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
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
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
    if (LName = 'form') or (LName = 'frameset') then
    begin
      ProcInTable(AT);
      Exit;
    end;
    if IsFosterParentingElement(LName) then
    begin
      // Process as in table (which fosters and delegates to in-body).
      ProcInTable(AT);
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
      AppendNode(Top, NewCommentOrPiNode(AT));
      Exit;
    end;
    if AT.Kind = TGpHtmlTokenKind.gpHtmlCData then
    begin
      AppendNode(Top, TGpCData.Create(AT.Data));
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      if AT.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
      begin
        if IsCellElement(LName) or (LName = 'tr') or IsTableBodyElement(LName) or
           (LName = 'caption') or (LName = 'colgroup') or (LName = 'col') or
           (LName = 'body') or (LName = 'html') or (LName = 'table') then
        begin
          // Close the cell and reprocess the token in row mode.
          if HasInTableScope(LName) then
          begin
            GenerateImpliedEndTags('');
            while Stack.Count > 0 do
            begin
              var PoppedCell := Top;
              Pop;
              if (((PoppedCell.Name = 'td') or (PoppedCell.Name = 'th')) and
                 ((PoppedCell.NamespaceURI = HtmlNS) or (PoppedCell.NamespaceURI = ''))) then Break;
            end;
            ClearActiveFormattingToMarker;
            Mode := gpHtmlImInRow;
            Reprocess := True;
          end;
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
    var CellIsForeign := False;
    for var Ci := Stack.Count - 1 downto 0 do
      if (Stack[Ci].Name = 'td') or (Stack[Ci].Name = 'th') then
      begin
        CellIsForeign := Stack[Ci].NamespaceURI <> HtmlNS;
        Break;
      end;
    if IsCellElement(LName) then
    begin
      // A new cell start tag closes the current cell, then reprocesses
      // in row mode. (A foreign <td> is not a cell: ignore the token.)
      if CellIsForeign then Exit;
      GenerateImpliedEndTags('');
      while Stack.Count > 0 do
      begin
        var PoppedStart := Top;
        Pop;
        if (((PoppedStart.Name = 'td') or (PoppedStart.Name = 'th')) and
           ((PoppedStart.NamespaceURI = HtmlNS) or (PoppedStart.NamespaceURI = ''))) then Break;
      end;
      ClearActiveFormattingToMarker;
      Mode := gpHtmlImInRow;
      Reprocess := True;
      Exit;
    end;
    if IsTableStructureElement(LName) and (LName <> 'table') then
    begin
      // Table structure element in cell: close cell, reprocess in row.
      if CellIsForeign then Exit;
      if HasInTableScope('td') or HasInTableScope('th') then
      begin
        GenerateImpliedEndTags('');
        while Stack.Count > 0 do
        begin
          var PoppedStart2 := Top;
          Pop;
          if (((PoppedStart2.Name = 'td') or (PoppedStart2.Name = 'th')) and
             ((PoppedStart2.NamespaceURI = HtmlNS) or (PoppedStart2.NamespaceURI = ''))) then Break;
        end;
        ClearActiveFormattingToMarker;
        Mode := gpHtmlImInRow;
        Reprocess := True;
      end;
      Exit;
    end;
    if LName = 'select' then
    begin
      // <select> inside a cell is inserted directly into the cell
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      AppendNode(Top, Element);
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
      AppendNode(Top, NewCommentOrPiNode(AT));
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
      AppendNode(Top, NewCommentOrPiNode(AT));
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
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      AppendNode(Top, Element);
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
      if (Top.Name = 'style') or (Top.Name = 'script') or (Top.Name = 'title') or
         (Top.Name = 'noframes') then
        InsertText(AT.Data)
      else if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else if Top.Name = 'colgroup' then
      begin
        var LeadCg := LeadingWhitespace(AT.Data);
        if LeadCg <> '' then InsertText(LeadCg);
        Pop;
        Mode := gpHtmlImInTable;
        var CgTok := AT;
        CgTok.Data := Copy(AT.Data, Length(LeadCg) + 1, MaxInt);
        if CgTok.Data <> '' then ProcInTable(CgTok);
      end;
      // otherwise (e.g. template contents with no colgroup open): ignore
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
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
    // Anything else: only if the current node is a colgroup element do we
    // pop it and reprocess in table; otherwise ignore the token.
    if Top.Name = 'colgroup' then
    begin
      Pop;
      Mode := gpHtmlImInTable;
      Reprocess := True;
    end;
  end;

  procedure ProcInColumn(const AT: TGpHtmlToken);
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if IsWhitespaceOnly(AT.Data) then
        InsertText(AT.Data)
      else
        FosterParentNode(TGpText.Create(AT.Data));
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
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
      if SameText(Stack[Stack.Count - 1].Name, 'col') then Break;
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
      Name := Stack[I].Name;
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
      ReconstructActiveFormatting;
      InsertText(AT.Data);
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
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
             (Stack.Count > 1) and (Stack[Stack.Count - 2].Name = 'optgroup') then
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
        if IsFormattingElement(LName) then
        begin
          if not AdoptionAgency(LName) then AnyOtherEndTag(LName);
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
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'optgroup' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
      ReconstructActiveFormatting;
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
    // Table-structure start tags are ignored in select.
    if IsTableStructureElement(LName) then Exit;
    InsertElement(LName, AT.Attributes, AT.SelfClosing, LName = 'keygen');
    if IsFormattingElement(LName) then Formatting.Add(Element);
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
        ResetInsertionMode;
        Exit;
      end;
      if LName = 'script' then
      begin
        PopUntil('script');
        Exit;
      end;
      if LName = 'option' then
      begin
        if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
        Exit;
      end;
      if LName = 'optgroup' then
      begin
        if (Stack.Count > 0) and (Top.Name = 'option') and
           (Stack.Count > 1) and (Stack[Stack.Count - 2].Name = 'optgroup') then
          Pop;
        if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
        Exit;
      end;
      if IsFormattingElement(LName) then
      begin
        if not AdoptionAgency(LName) then AnyOtherEndTag(LName);
        Exit;
      end;
      if IsTableStructureElement(LName) then
      begin
        // Table-related end tag: pop the select, reset the mode, reprocess.
        PopUntil('select');
        ResetInsertionMode;
        Reprocess := True;
        Exit;
      end;
      Exit;
    end;
    if AT.Kind <> TGpHtmlTokenKind.gpHtmlStartTag then
    begin
      // Text, etc.: process as in body (into select)
      if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
      begin
        ReconstructActiveFormatting;
        InsertText(AT.Data);
      end;
      Exit;
    end;
    // start tags
    if LName = 'template' then
    begin
      EnterTemplate(AT);
      Exit;
    end;
    if IsTableStructureElement(LName) then
    begin
      // Table-related start tag (including <table>): pop the select, reset
      // the insertion mode from the remaining stack, and reprocess.
      PopUntil('select');
      ResetInsertionMode;
      Reprocess := True;
      Exit;
    end;
    if LName = 'select' then
    begin
      // Nested select: close current select, then insert new one
      PopUntil('select');
      Element := NewElement('select');
      Element.AssignAttributes(ConvertAttrs(AT.Attributes, HtmlNS));
      AppendNode(Top, Element);
      Stack.Add(Element);
      Exit;
    end;
    if (LName = 'svg') or (LName = 'math') then
    begin
      ProcInBody(AT);
      Exit;
    end;
    if LName = 'option' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'optgroup' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
      ReconstructActiveFormatting;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'hr' then
    begin
      if (Stack.Count > 0) and (Top.Name = 'option') then Pop;
      if (Stack.Count > 0) and (Top.Name = 'optgroup') then Pop;
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    if LName = 'script' then
    begin
      InsertElement(LName, AT.Attributes, AT.SelfClosing);
      Exit;
    end;
    // Anything else: process as in body (into select, which is the current top)
    InsertElement(LName, AT.Attributes, AT.SelfClosing, LName = 'keygen');
    if IsFormattingElement(LName) then Formatting.Add(Element);
  end;

  procedure ProcInFrameset(const AT: TGpHtmlToken);
  // WHATWG "in frameset" insertion mode.
  begin
    if AT.Kind = TGpHtmlTokenKind.gpHtmlText then
    begin
      if Top.Name = 'noframes' then
        InsertText(AT.Data)
      else
        InsertText(WhitespaceCharsOnly(AT.Data));
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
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
      if Top.Name = 'noframes' then
        InsertText(AT.Data)
      else
        InsertText(WhitespaceCharsOnly(AT.Data));
      Exit;
    end;
    if (AT.Kind = TGpHtmlTokenKind.gpHtmlComment) or (AT.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
    begin
      AppendNode(Top, NewCommentOrPiNode(AT));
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

  // Replace a <selectedcontent> element's children with clones of the
  // selected option's children (first option with a selected attribute,
  // otherwise the first option) in its ancestor <select>.
  procedure MirrorSelectedContent(const ANode: TGpNode);

    function FindOption(const N: TGpNode; const AWantSelected: Boolean): TGpNode;
    begin
      Result := nil;
      if (N.Kind = gpNodeElement) and IsHtmlNodeNamed(N, 'option') then
      begin
        if not AWantSelected then Exit(N);
        if TGpElement(N).HasAttribute('selected') then Exit(N);
      end;
      for var C in EffectiveChildren(N) do
      begin
        Result := FindOption(C, AWantSelected);
        if Result <> nil then Exit;
      end;
    end;

  var
    Sel, Opt: TGpNode;
  begin
    if (ANode.Kind = gpNodeElement) and IsHtmlNodeNamed(ANode, 'selectedcontent') then
    begin
      Sel := ANode.Parent;
      while (Sel <> nil) and not IsHtmlNodeNamed(Sel, 'select') do Sel := Sel.Parent;
      if Sel <> nil then
      begin
        Opt := FindOption(Sel, True);
        if Opt = nil then Opt := FindOption(Sel, False);
        if Opt <> nil then
        begin
          ANode.Clear;
          for var C in EffectiveChildren(Opt) do
            AppendNode(ANode, C.Clone(True));
        end;
      end;
    end;
    for var C in EffectiveChildren(ANode) do
      MirrorSelectedContent(C);
  end;

begin
  Tokens := ATokens;
  Document := TGpDocument.Create;
  Document.ScriptingEnabled := AScriptingEnabled;
  Document.ReadyState := gpReadyLoading;
  Stack := TList<TGpNode>.Create;
  Formatting := TList<TGpNode>.Create;   // PLAN 23.c
  Mode := gpHtmlImInitial;
  TemplateModes := TList<TGpHtmlInsertionMode>.Create;
  DeclarativeTemplates := TObjectList<TGpTemplateElement>.Create;
  FramesetOk := True;
  SkipNextLF := False;
  IsQuirks := False;
  FormPointer := nil;
  FosterParent := False;
  AfterHeadReturn := False;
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

      // Ignore a leading LF immediately after a <pre>, <listing> or
      // <textarea> start tag (the flag is consumed by the next token).
      if SkipNextLF then
      begin
        SkipNextLF := False;
        if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and (Length(T.Data) > 0) and (T.Data[1] = #10) then
        begin
          T.Data := Copy(T.Data, 2, MaxInt);
          if T.Data = '' then Continue;
        end;
      end;

      // ---- global handling independent of mode ----
      // `<html>` start tag merges attributes onto the existing <html>
      // (ignored inside template contents).
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'html') then
      begin
        if FindTemplateInStack >= 0 then Continue;
        if Mode = gpHtmlImInitial then
        begin
          // initial "anything else" (incl. <html>) sets quirks mode
          if not AIsFragment then
          begin
            IsQuirks := True;
            Document.Mode := gpDocQuirks;
          end;
          Mode := gpHtmlImBeforeHtml;
        end;
        if Mode = gpHtmlImBeforeHtml then begin EnsureHtml; Mode := gpHtmlImBeforeHead; end;
        EnsureHtml;
        MergeAttributes(Html, T.Attributes);
        Continue;
      end;
      // `<body>` start tag: close head, enter body, merge attributes; never
      // re-insert (ignored inside template contents).
      if ShouldProcessInHTML(T) and (T.Kind = TGpHtmlTokenKind.gpHtmlStartTag) and (LName = 'body') then
      begin
        if FindTemplateInStack >= 0 then Continue;
        FramesetOk := False;
        if Mode = gpHtmlImInitial then
        begin
          // initial "anything else" (incl. <body>) sets quirks mode
          if not AIsFragment then
          begin
            IsQuirks := True;
            Document.Mode := gpDocQuirks;
          end;
          Mode := gpHtmlImBeforeHtml;
        end;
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
      // `</html>`, `</body>` and `</head>` go through the insertion-mode
      // machinery (initial/before-html/before-head/in-head/after-head all
      // have distinct rules for them).

      if not ShouldProcessInHTML(T) then
        if not ProcForeignContent(T) then
          Continue; // outer

      // A CDATA token processed in HTML content (integration point or HTML
      // current node) is a bogus comment, except at an integration-point
      // foreign element itself, where it is character data (U+0000 dropped).
      if (T.Kind = TGpHtmlTokenKind.gpHtmlCData) and ShouldProcessInHTML(T) then
      begin
        if (Top <> nil) and (Top.NamespaceURI <> HtmlNS) and (Top.NamespaceURI <> '') then
        begin
          T.Kind := TGpHtmlTokenKind.gpHtmlText;
          T.Data := StringReplace(T.Data, #0, '', [rfReplaceAll]);
        end
        else
        begin
          T.Kind := TGpHtmlTokenKind.gpHtmlComment;
          T.Data := '[CDATA[' + T.Data + ']]';
        end;
      end;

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
                AppendNode(Document, Child);
                if not AIsFragment then
                begin
                  IsQuirks := IsQuirksDoctype(T);
                  Document.Mode := DocumentModeForDoctype(T);
                end;
                Mode := gpHtmlImBeforeHtml;
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Document, NewCommentOrPiNode(T));
                Break;
              end;
              if not AIsFragment then
              begin
                IsQuirks := True;   // initial "anything else" sets quirks mode
                Document.Mode := gpDocQuirks;
              end;
              Mode := gpHtmlImBeforeHtml;
              Reprocess := True;
            end;

          // ---- before html ----
          gpHtmlImBeforeHtml:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then Break;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Document, NewCommentOrPiNode(T));
                Break;
              end;
              EnsureHtml;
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
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                // Leading whitespace is ignored in this mode (tokens are
                // processed per character by the spec).
                T.Data := Copy(T.Data, Length(LeadingWhitespace(T.Data)) + 1, MaxInt);
                if T.Data = '' then Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Top, NewCommentOrPiNode(T));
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
                // Mixed token: leading whitespace goes into the head element,
                // the remainder is reprocessed after closing the head.
                var LeadWs := LeadingWhitespace(T.Data);
                if LeadWs <> '' then
                begin
                  InsertText(LeadWs);
                  T.Data := Copy(T.Data, Length(LeadWs) + 1, MaxInt);
                end;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Top, NewCommentOrPiNode(T));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
              begin
                if (LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
                   (LName = 'link') or (LName = 'meta') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing, True);
                  Break;
                end;
                if LName = 'template' then
                begin
                  EnterTemplate(T);
                  Break;
                end;
                if LName = 'noscript' then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  if not AScriptingEnabled then
                    Mode := gpHtmlImInHeadNoscript;
                  Break;
                end;
                if (LName = 'title') or (LName = 'style') or (LName = 'script') or
                   (LName = 'noframes') then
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
                  if AfterHeadReturn and (LName <> 'template') then
                  begin
                    AfterHeadReturn := False;
                    Mode := gpHtmlImAfterHead;
                    var Hp3 := FindInStack(Head);
                    if Hp3 >= 0 then Stack.Delete(Hp3);
                  end;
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

          // ---- in head noscript (scripting disabled) ----
          gpHtmlImInHeadNoscript:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                if (Top.Name = 'style') or (Top.Name = 'script') or (Top.Name = 'title') or
                   (Top.Name = 'noframes') or IsWhitespaceOnly(T.Data) then
                begin
                  InsertText(T.Data);
                  Break;
                end;
                var LeadNs := LeadingWhitespace(T.Data);
                if LeadNs <> '' then
                begin
                  InsertText(LeadNs);
                  T.Data := Copy(T.Data, Length(LeadNs) + 1, MaxInt);
                end;
                Pop;
                Mode := gpHtmlImInHead;
                Reprocess := True;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Top, NewCommentOrPiNode(T));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlDoctype then Break;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'noscript') then
              begin
                PopUntil('noscript');
                Mode := gpHtmlImInHead;
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
              begin
                if (LName = 'basefont') or (LName = 'bgsound') or
                   (LName = 'link') or (LName = 'meta') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing, True);
                  Break;
                end;
                if (LName = 'style') or (LName = 'noframes') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  Break;
                end;
                if (LName = 'head') or (LName = 'noscript') then Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlEndTag then
              begin
                if ((LName = 'style') or (LName = 'script') or (LName = 'title') or
                    (LName = 'noframes')) and (Top.Name = LName) then
                begin
                  Pop;
                  Break;
                end;
                if LName <> 'br' then Break;   // any other end tag: ignore
              end;
              // anything else (incl. </br>): pop the noscript element,
              // switch to in-head, and reprocess. (Text tokens that reach
              // here were already handled and reprocessed above.)
              if T.Kind <> TGpHtmlTokenKind.gpHtmlText then
              begin
                Pop;
                Mode := gpHtmlImInHead;
                Reprocess := True;
              end;
            end;

          // ---- after head ----
          gpHtmlImAfterHead:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then
              begin
                InsertText(T.Data);
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                // Mixed token: leading whitespace is inserted here, the
                // remainder is reprocessed in body below.
                var LeadWs2 := LeadingWhitespace(T.Data);
                if LeadWs2 <> '' then
                begin
                  InsertText(LeadWs2);
                  T.Data := Copy(T.Data, Length(LeadWs2) + 1, MaxInt);
                end;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Top, NewCommentOrPiNode(T));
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
                begin
                  EnterTemplate(T);
                  // Spec: remove the head element from the stack again.
                  var HeadPos := FindInStack(Head);
                  if HeadPos >= 0 then Stack.Delete(HeadPos);
                end
                else if (LName = 'base') or (LName = 'basefont') or (LName = 'bgsound') or
                        (LName = 'link') or (LName = 'meta') then
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing, True);
                  var Hp4 := FindInStack(Head);
                  if Hp4 >= 0 then Stack.Delete(Hp4);
                end
                else
                begin
                  InsertElement(LName, T.Attributes, T.SelfClosing);
                  Mode := gpHtmlImInHead;
                  AfterHeadReturn := True;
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
              // reprocess in body (implied body: frameset-ok becomes "ok")
              FramesetOk := True;
              EnterBody;
              Reprocess := True;
            end;

          // ---- in body ----
          gpHtmlImInBody:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Top, NewCommentOrPiNode(T));
                Break;
              end;
              if T.Kind = TGpHtmlTokenKind.gpHtmlCData then
              begin
                AppendNode(Top, TGpCData.Create(T.Data));
                Break;
              end;
              ProcInBody(T);
            end;

          // ---- after body ----
          gpHtmlImAfterBody:
            begin
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then
              begin
                // Whitespace after </body> is processed as in body, but the
                // insertion mode stays "after body".
                ReconstructActiveFormatting;
                InsertText(T.Data);
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                // Spec: inserted given the html element (not the Document).
                if Html <> nil then
                  AppendNode(Html, NewCommentOrPiNode(T))
                else
                  AppendNode(Document, NewCommentOrPiNode(T));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlEndTag) and (LName = 'html') then
              begin
                Mode := gpHtmlImAfterAfterBody;
                Break;
              end;
              // anything else: parse error, switch back to in-body and
              // reprocess (the stack is unchanged).
              Mode := gpHtmlImInBody;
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
                AppendNode(Document, NewCommentOrPiNode(T));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlText) and IsWhitespaceOnly(T.Data) then
              begin
                ReconstructActiveFormatting;
                InsertText(T.Data);
                Break;
              end;
              Mode := gpHtmlImInBody;
              Reprocess := True;
            end;

          // ---- after after frameset ----
          gpHtmlImAfterAfterFrameset:
            begin
              if T.Kind = TGpHtmlTokenKind.gpHtmlText then
              begin
                if Top.Name = 'noframes' then
                  InsertText(T.Data)
                else
                  InsertText(WhitespaceCharsOnly(T.Data));
                Break;
              end;
              if (T.Kind = TGpHtmlTokenKind.gpHtmlComment) or (T.Kind = TGpHtmlTokenKind.gpHtmlProcessingInstruction) then
              begin
                AppendNode(Document, NewCommentOrPiNode(T));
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
    if (not AIsFragment) and (Mode = gpHtmlImInitial) then
      Document.Mode := gpDocQuirks; // EOF in initial mode: anything-else
    EnsureHtml; EnsureHead;
    if FindFirstNamedNS(Document, 'frameset', HtmlNS) = nil then
      EnsureBody;
    // <selectedcontent> children mirror the selected option's children.
    MirrorSelectedContent(Document);
    Document.ReadyState := gpReadyComplete;
    Document.FinishParsing;
    Result := Document;
  except
    Document.Free;
    Stack.Free;
    Formatting.Free;
    TemplateModes.Free;
    DeclarativeTemplates.Free;
    raise;
  end;
  Stack.Free;
  Formatting.Free;
  TemplateModes.Free;
  DeclarativeTemplates.Free;
end;

end.
