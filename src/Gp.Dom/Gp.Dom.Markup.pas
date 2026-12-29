{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Dom.Markup;

// PLAN W2: markup APIs over Gp.Dom — Sanitizer (HTML Sanitizer API),
// DOMParser, XMLSerializer.
//
// Sanitizer: configuration model + "sanitize core" adapted from Firefox
// dom/security/sanitizer/Sanitizer.cpp (MPL-2.0; algorithm structure and
// the built-in safe baseline, no code linked). The built-in safe default
// configuration is generated data (GpSanitizerDefault.inc, from WICG
// sanitizer-api via tools/gen_sanitizer_default.ps1). Deviations: event
// handler attributes are recognised by the `on` prefix (stricter than the
// spec's list); the configuration-modifier methods follow the spec's
// allow/remove structure without its duplicate-attribute normalisation;
// invalid configurations are rejected by TryCreate instead of throwing.
// Element.SetHTML / ShadowRoot.SetHTML / Document.ParseHTML (Gp.Dom) parse
// into an inert detached container, sanitize in safe mode, then insert.
//
// DOMParser: text/html only; XML MIME types return nil (no XML parser).
// XMLSerializer: XML serialization of any node, simplified: namespace
// declarations are emitted where an element's namespace differs from the
// inherited default (or a prefix is not yet declared); no prefix generation
// for unprefixed namespaced attributes beyond xml/xmlns/xlink; the
// well-formed flag is not enforced.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, Gp.Dom;

const
  GpHtmlNamespace = 'http://www.w3.org/1999/xhtml';
  GpSvgNamespace = 'http://www.w3.org/2000/svg';
  GpMathMLNamespace = 'http://www.w3.org/1998/Math/MathML';
  GpXLinkNamespace = 'http://www.w3.org/1999/xlink';

type
  // Element names default to the HTML namespace, attribute names to none.
  TGpSanitizerName = record
    Name: string;
    NamespaceURI: string;
    class function Element(const AName: string;
      const ANamespaceURI: string = GpHtmlNamespace): TGpSanitizerName; static;
    class function Attribute(const AName: string;
      const ANamespaceURI: string = ''): TGpSanitizerName; static;
  end;

  TGpSanitizerNames = TArray<TGpSanitizerName>;

  TGpSanitizerElementConfig = record
    Name: string;
    NamespaceURI: string;
    HasAttributes: Boolean;
    Attributes: TGpSanitizerNames;
    HasRemoveAttributes: Boolean;
    RemoveAttributes: TGpSanitizerNames;
  end;

  // SanitizerConfig. Has* = the list exists (WebIDL dictionary presence).
  // A valid configuration has at most one of Elements/RemoveElements and at
  // most one of Attributes/RemoveAttributes.
  TGpSanitizerConfig = record
    HasElements: Boolean;
    Elements: TArray<TGpSanitizerElementConfig>;
    HasRemoveElements: Boolean;
    RemoveElements: TGpSanitizerNames;
    HasReplaceWithChildrenElements: Boolean;
    ReplaceWithChildrenElements: TGpSanitizerNames;
    HasProcessingInstructions: Boolean;
    ProcessingInstructions: TArray<string>;
    HasRemoveProcessingInstructions: Boolean;
    RemoveProcessingInstructions: TArray<string>;
    HasAttributes: Boolean;
    Attributes: TGpSanitizerNames;
    HasRemoveAttributes: Boolean;
    RemoveAttributes: TGpSanitizerNames;
    Comments: Boolean;
    DataAttributes: Boolean;
    JavascriptURLs: Boolean;
    function IsValid: Boolean;
  end;

  TGpSanitizer = class
  private
    FConfig: TGpSanitizerConfig;
    function FindElementEntry(const ALocalName, ANamespaceURI: string): Integer;
    function AttributeAllowed(AEntry: Integer; const ALocalName, ANamespaceURI: string;
      ASafe: Boolean): Boolean;
    procedure SanitizeChildren(ANode: TGpNode; ASafe: Boolean);
  public
    // The "default" preset: the built-in safe default configuration.
    constructor Create;
    // False (and nil) for an invalid configuration (TypeError in the spec).
    class function TryCreate(const AConfig: TGpSanitizerConfig; out ASanitizer: TGpSanitizer): Boolean; static;
    class function DefaultConfig: TGpSanitizerConfig; static;
    function Get: TGpSanitizerConfig;
    // Configuration modifiers: True when the configuration changed.
    function AllowElement(const AElement: TGpSanitizerElementConfig): Boolean; overload;
    function AllowElement(const AName: string; const ANamespaceURI: string = GpHtmlNamespace): Boolean; overload;
    function RemoveElement(const AName: string; const ANamespaceURI: string = GpHtmlNamespace): Boolean;
    function ReplaceElementWithChildren(const AName: string; const ANamespaceURI: string = GpHtmlNamespace): Boolean;
    function AllowProcessingInstruction(const ATarget: string): Boolean;
    function RemoveProcessingInstruction(const ATarget: string): Boolean;
    function AllowAttribute(const AName: string; const ANamespaceURI: string = ''): Boolean;
    function RemoveAttribute(const AName: string; const ANamespaceURI: string = ''): Boolean;
    function SetComments(AAllow: Boolean): Boolean;
    function SetDataAttributes(AAllow: Boolean): Boolean;
    function SetJavascriptURLs(AAllow: Boolean): Boolean;
    // Removes the built-in safe baseline (base, embed, frame, iframe,
    // object, script; SVG script, use), event handler attributes and
    // javascript: URLs from the configuration.
    function RemoveUnsafe: Boolean;
    // "sanitize core" over ANode's descendants (ANode itself is kept).
    // ASafe applies the safe baseline on top of the configuration.
    procedure Sanitize(ANode: TGpNode; ASafe: Boolean);
  end;

  // DOMParser (W2): caller-owned documents; XML types unsupported (nil).
  TGpDOMParser = class
  public
    function ParseFromString(const AString, AType: string): TGpDocument;
  end;

  // XMLSerializer (W2), see unit header for the simplifications.
  TGpXMLSerializer = class
  public
    function SerializeToString(ANode: TGpNode): string;
  end;

// The unit-owned default ("default" preset) sanitizer.
function GpDefaultSanitizer: TGpSanitizer;

implementation

uses
  Gp.Url;

type
  TGpSanitizerDefaultElement = record
    NS: string;
    Name: string;
    Attrs: string; // space-separated, null namespace
  end;

{$I GpSanitizerDefault.inc}

const
  XmlNamespace = 'http://www.w3.org/XML/1998/namespace';
  XmlnsNamespace = 'http://www.w3.org/2000/xmlns/';

  // Built-in safe baseline: elements removed in safe mode.
  BaselineRemove: array[0..7] of record NS, Name: string; end = (
    (NS: GpHtmlNamespace; Name: 'base'), (NS: GpHtmlNamespace; Name: 'embed'),
    (NS: GpHtmlNamespace; Name: 'frame'), (NS: GpHtmlNamespace; Name: 'iframe'),
    (NS: GpHtmlNamespace; Name: 'object'), (NS: GpHtmlNamespace; Name: 'script'),
    (NS: GpSvgNamespace; Name: 'script'), (NS: GpSvgNamespace; Name: 'use'));

var
  GDefaultSanitizer: TGpSanitizer;

function GpDefaultSanitizer: TGpSanitizer;
begin
  if GDefaultSanitizer = nil then
    GDefaultSanitizer := TGpSanitizer.Create;
  Result := GDefaultSanitizer;
end;

function NormNS(const ANamespaceURI: string): string; inline;
begin
  // Gp.Dom HTML elements created by CreateElement carry '' (= HTML).
  if ANamespaceURI = '' then
    Result := GpHtmlNamespace
  else
    Result := ANamespaceURI;
end;

{ TGpSanitizerName }

class function TGpSanitizerName.Element(const AName, ANamespaceURI: string): TGpSanitizerName;
begin
  Result := Default(TGpSanitizerName);
  Result.Name := AName;
  Result.NamespaceURI := ANamespaceURI;
end;

class function TGpSanitizerName.Attribute(const AName, ANamespaceURI: string): TGpSanitizerName;
begin
  Result := Default(TGpSanitizerName);
  Result.Name := AName;
  Result.NamespaceURI := ANamespaceURI;
end;

function IndexOfName(const AList: TGpSanitizerNames; const AName, ANamespaceURI: string): Integer;
begin
  for Result := 0 to High(AList) do
    if (AList[Result].Name = AName) and (AList[Result].NamespaceURI = ANamespaceURI) then
      Exit;
  Result := -1;
end;

function RemoveName(var AList: TGpSanitizerNames; const AName, ANamespaceURI: string): Boolean;
var
  I: Integer;
begin
  I := IndexOfName(AList, AName, ANamespaceURI);
  Result := I >= 0;
  if Result then
    Delete(AList, I, 1);
end;

procedure AddName(var AList: TGpSanitizerNames; const AName, ANamespaceURI: string);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)].Name := AName;
  AList[High(AList)].NamespaceURI := ANamespaceURI;
end;

function IndexOfString(const AList: TArray<string>; const S: string): Integer;
begin
  for Result := 0 to High(AList) do
    if AList[Result] = S then
      Exit;
  Result := -1;
end;

{ TGpSanitizerConfig }

function TGpSanitizerConfig.IsValid: Boolean;
begin
  Result := not (HasElements and HasRemoveElements) and
    not (HasAttributes and HasRemoveAttributes) and
    not (HasProcessingInstructions and HasRemoveProcessingInstructions);
end;

{ TGpSanitizer }

class function TGpSanitizer.DefaultConfig: TGpSanitizerConfig;
var
  I: Integer;
begin
  Result := Default(TGpSanitizerConfig);
  Result.HasElements := True;
  SetLength(Result.Elements, Length(GpSanitizerDefaultElements));
  for I := 0 to High(GpSanitizerDefaultElements) do
  begin
    Result.Elements[I].Name := GpSanitizerDefaultElements[I].Name;
    Result.Elements[I].NamespaceURI := GpSanitizerDefaultElements[I].NS;
    Result.Elements[I].HasAttributes := True;
    for var A in GpSanitizerDefaultElements[I].Attrs.Split([' '], TStringSplitOptions.ExcludeEmpty) do
      AddName(Result.Elements[I].Attributes, A, '');
  end;
  Result.HasAttributes := True;
  for var A in GpSanitizerDefaultAttributes do
    AddName(Result.Attributes, A, '');
  Result.Comments := False;
  Result.DataAttributes := False;
  Result.JavascriptURLs := False;
end;

constructor TGpSanitizer.Create;
begin
  inherited Create;
  FConfig := DefaultConfig;
end;

class function TGpSanitizer.TryCreate(const AConfig: TGpSanitizerConfig; out ASanitizer: TGpSanitizer): Boolean;
begin
  ASanitizer := nil;
  if not AConfig.IsValid then
    Exit(False);
  ASanitizer := TGpSanitizer.Create;
  ASanitizer.FConfig := AConfig;
  Result := True;
end;

function TGpSanitizer.Get: TGpSanitizerConfig;
begin
  Result := FConfig;
end;

function TGpSanitizer.FindElementEntry(const ALocalName, ANamespaceURI: string): Integer;
begin
  for Result := 0 to High(FConfig.Elements) do
    if (FConfig.Elements[Result].Name = ALocalName) and
       (FConfig.Elements[Result].NamespaceURI = ANamespaceURI) then
      Exit;
  Result := -1;
end;

function TGpSanitizer.AllowElement(const AElement: TGpSanitizerElementConfig): Boolean;
var
  I: Integer;
begin
  Result := RemoveName(FConfig.ReplaceWithChildrenElements, AElement.Name, AElement.NamespaceURI);
  if FConfig.HasElements then
  begin
    I := FindElementEntry(AElement.Name, AElement.NamespaceURI);
    if I < 0 then
    begin
      SetLength(FConfig.Elements, Length(FConfig.Elements) + 1);
      FConfig.Elements[High(FConfig.Elements)] := AElement;
      Exit(True);
    end;
    FConfig.Elements[I] := AElement;
    Exit(True);
  end;
  // Removal mode: per-element attribute lists cannot be expressed.
  if AElement.HasAttributes or AElement.HasRemoveAttributes then
    Exit(False);
  if RemoveName(FConfig.RemoveElements, AElement.Name, AElement.NamespaceURI) then
    Result := True;
end;

function TGpSanitizer.AllowElement(const AName, ANamespaceURI: string): Boolean;
var
  E: TGpSanitizerElementConfig;
begin
  E := Default(TGpSanitizerElementConfig);
  E.Name := AName;
  E.NamespaceURI := ANamespaceURI;
  Result := AllowElement(E);
end;

function TGpSanitizer.RemoveElement(const AName, ANamespaceURI: string): Boolean;
var
  I: Integer;
begin
  Result := RemoveName(FConfig.ReplaceWithChildrenElements, AName, ANamespaceURI);
  if FConfig.HasElements then
  begin
    I := FindElementEntry(AName, ANamespaceURI);
    if I >= 0 then
    begin
      Delete(FConfig.Elements, I, 1);
      Result := True;
    end;
    Exit;
  end;
  if IndexOfName(FConfig.RemoveElements, AName, ANamespaceURI) >= 0 then
    Exit;
  FConfig.HasRemoveElements := True;
  AddName(FConfig.RemoveElements, AName, ANamespaceURI);
  Result := True;
end;

function TGpSanitizer.ReplaceElementWithChildren(const AName, ANamespaceURI: string): Boolean;
var
  I: Integer;
begin
  if (AName = 'html') and (ANamespaceURI = GpHtmlNamespace) then
    Exit(False);
  if IndexOfName(FConfig.ReplaceWithChildrenElements, AName, ANamespaceURI) >= 0 then
    Exit(False);
  RemoveName(FConfig.RemoveElements, AName, ANamespaceURI);
  I := FindElementEntry(AName, ANamespaceURI);
  if I >= 0 then
    Delete(FConfig.Elements, I, 1);
  FConfig.HasReplaceWithChildrenElements := True;
  AddName(FConfig.ReplaceWithChildrenElements, AName, ANamespaceURI);
  Result := True;
end;

function TGpSanitizer.AllowProcessingInstruction(const ATarget: string): Boolean;
var
  I: Integer;
begin
  if FConfig.HasProcessingInstructions then
  begin
    if IndexOfString(FConfig.ProcessingInstructions, ATarget) >= 0 then
      Exit(False);
    FConfig.ProcessingInstructions := FConfig.ProcessingInstructions + [ATarget];
    Exit(True);
  end;
  I := IndexOfString(FConfig.RemoveProcessingInstructions, ATarget);
  Result := I >= 0;
  if Result then
    Delete(FConfig.RemoveProcessingInstructions, I, 1);
end;

function TGpSanitizer.RemoveProcessingInstruction(const ATarget: string): Boolean;
var
  I: Integer;
begin
  if FConfig.HasProcessingInstructions then
  begin
    I := IndexOfString(FConfig.ProcessingInstructions, ATarget);
    Result := I >= 0;
    if Result then
      Delete(FConfig.ProcessingInstructions, I, 1);
    Exit;
  end;
  if IndexOfString(FConfig.RemoveProcessingInstructions, ATarget) >= 0 then
    Exit(False);
  FConfig.HasRemoveProcessingInstructions := True;
  FConfig.RemoveProcessingInstructions := FConfig.RemoveProcessingInstructions + [ATarget];
  Result := True;
end;

function TGpSanitizer.AllowAttribute(const AName, ANamespaceURI: string): Boolean;
begin
  if FConfig.HasAttributes then
  begin
    if IndexOfName(FConfig.Attributes, AName, ANamespaceURI) >= 0 then
      Exit(False);
    AddName(FConfig.Attributes, AName, ANamespaceURI);
    for var I := 0 to High(FConfig.Elements) do
      RemoveName(FConfig.Elements[I].RemoveAttributes, AName, ANamespaceURI);
    Exit(True);
  end;
  Result := RemoveName(FConfig.RemoveAttributes, AName, ANamespaceURI);
end;

function TGpSanitizer.RemoveAttribute(const AName, ANamespaceURI: string): Boolean;
begin
  if FConfig.HasAttributes then
  begin
    Result := RemoveName(FConfig.Attributes, AName, ANamespaceURI);
    for var I := 0 to High(FConfig.Elements) do
      if RemoveName(FConfig.Elements[I].Attributes, AName, ANamespaceURI) then
        Result := True;
    Exit;
  end;
  if IndexOfName(FConfig.RemoveAttributes, AName, ANamespaceURI) >= 0 then
    Exit(False);
  FConfig.HasRemoveAttributes := True;
  AddName(FConfig.RemoveAttributes, AName, ANamespaceURI);
  Result := True;
end;

function TGpSanitizer.SetComments(AAllow: Boolean): Boolean;
begin
  Result := FConfig.Comments <> AAllow;
  FConfig.Comments := AAllow;
end;

function TGpSanitizer.SetDataAttributes(AAllow: Boolean): Boolean;
begin
  Result := FConfig.DataAttributes <> AAllow;
  FConfig.DataAttributes := AAllow;
end;

function TGpSanitizer.SetJavascriptURLs(AAllow: Boolean): Boolean;
begin
  Result := FConfig.JavascriptURLs <> AAllow;
  FConfig.JavascriptURLs := AAllow;
end;

function IsEventHandlerName(const ALocalName: string): Boolean; inline;
begin
  Result := (Length(ALocalName) > 2) and SameText(Copy(ALocalName, 1, 2), 'on');
end;

function TGpSanitizer.RemoveUnsafe: Boolean;
var
  I: Integer;
begin
  Result := False;
  for var B in BaselineRemove do
    if RemoveElement(B.Name, B.NS) then
      Result := True;
  // Event handler content attributes ("on" prefix, null namespace).
  if FConfig.HasAttributes then
  begin
    for I := High(FConfig.Attributes) downto 0 do
      if (FConfig.Attributes[I].NamespaceURI = '') and IsEventHandlerName(FConfig.Attributes[I].Name) then
      begin
        Delete(FConfig.Attributes, I, 1);
        Result := True;
      end;
  end;
  for var E := 0 to High(FConfig.Elements) do
    for I := High(FConfig.Elements[E].Attributes) downto 0 do
      if (FConfig.Elements[E].Attributes[I].NamespaceURI = '') and
         IsEventHandlerName(FConfig.Elements[E].Attributes[I].Name) then
      begin
        Delete(FConfig.Elements[E].Attributes, I, 1);
        Result := True;
      end;
  if FConfig.JavascriptURLs then
  begin
    FConfig.JavascriptURLs := False;
    Result := True;
  end;
end;

function IsBaselineUnsafe(const ALocalName, ANamespaceURI: string): Boolean;
begin
  for var B in BaselineRemove do
    if (B.Name = ALocalName) and (B.NS = ANamespaceURI) then
      Exit(True);
  Result := False;
end;

function TGpSanitizer.AttributeAllowed(AEntry: Integer; const ALocalName, ANamespaceURI: string;
  ASafe: Boolean): Boolean;
var
  Globally, Locally, IsData: Boolean;
begin
  if ASafe and (ANamespaceURI = '') and IsEventHandlerName(ALocalName) then
    Exit(False);
  if (AEntry >= 0) and FConfig.Elements[AEntry].HasRemoveAttributes and
     (IndexOfName(FConfig.Elements[AEntry].RemoveAttributes, ALocalName, ANamespaceURI) >= 0) then
    Exit(False);
  if FConfig.HasAttributes then
  begin
    Globally := IndexOfName(FConfig.Attributes, ALocalName, ANamespaceURI) >= 0;
    Locally := (AEntry >= 0) and FConfig.Elements[AEntry].HasAttributes and
      (IndexOfName(FConfig.Elements[AEntry].Attributes, ALocalName, ANamespaceURI) >= 0);
    IsData := FConfig.DataAttributes and (ANamespaceURI = '') and ALocalName.StartsWith('data-');
    Exit(Globally or Locally or IsData);
  end;
  if (AEntry >= 0) and FConfig.Elements[AEntry].HasAttributes and
     (IndexOfName(FConfig.Elements[AEntry].Attributes, ALocalName, ANamespaceURI) < 0) then
    Exit(False);
  Result := IndexOfName(FConfig.RemoveAttributes, ALocalName, ANamespaceURI) < 0;
end;

function ContainsJavascriptURL(const AValue: string): Boolean;
var
  U: TGpUrl;
  S: string;
  B, E: Integer;
begin
  // Basic URL parser input cleanup: strip leading/trailing C0 controls and
  // spaces, remove ASCII tab/newline anywhere (" java\tscript:" is javascript:).
  B := 1;
  E := Length(AValue);
  while (B <= E) and (AValue[B] <= ' ') do
    Inc(B);
  while (E >= B) and (AValue[E] <= ' ') do
    Dec(E);
  S := Copy(AValue, B, E - B + 1).Replace(#9, '').Replace(#10, '').Replace(#13, '');
  Result := TGpUrl.TryParse(S, U) and SameText(U.Scheme, 'javascript');
end;

// Navigating / animating URL attribute rules of "sanitize an element".
function ShouldRemoveForJavascriptURL(const AElLocal, AElNS, AAttrLocal, AAttrNS,
  AValue: string): Boolean;
begin
  if (((AElNS = GpHtmlNamespace) and ((AElLocal = 'a') or (AElLocal = 'area')) and
       (AAttrLocal = 'href') and (AAttrNS = '')) or
      ((AElNS = GpHtmlNamespace) and ((AElLocal = 'button') or (AElLocal = 'input')) and
       (AAttrLocal = 'formaction') and (AAttrNS = '')) or
      ((AElNS = GpHtmlNamespace) and (AElLocal = 'form') and (AAttrLocal = 'action') and (AAttrNS = '')) or
      ((AElNS = GpHtmlNamespace) and (AElLocal = 'iframe') and (AAttrLocal = 'src') and (AAttrNS = '')) or
      ((AElNS = GpSvgNamespace) and (AElLocal = 'a') and (AAttrLocal = 'href') and
       ((AAttrNS = '') or (AAttrNS = GpXLinkNamespace)))) and
     ContainsJavascriptURL(AValue) then
    Exit(True);
  if (AElNS = GpMathMLNamespace) and (AAttrLocal = 'href') and
     ((AAttrNS = '') or (AAttrNS = GpXLinkNamespace)) and ContainsJavascriptURL(AValue) then
    Exit(True);
  if (AAttrLocal = 'attributeName') and (AAttrNS = '') and (AElNS = GpSvgNamespace) and
     ((AElLocal = 'animate') or (AElLocal = 'animateTransform') or (AElLocal = 'set')) then
    Exit((AValue = 'href') or AValue.EndsWith(':href'));
  Result := False;
end;

procedure TGpSanitizer.SanitizeChildren(ANode: TGpNode; ASafe: Boolean);
var
  Child, Next, FirstMoved, P: TGpNode;
  E: TGpElement;
  Local, NS: string;
  Entry: Integer;
  Remove, Replace: Boolean;
begin
  Child := ANode.FirstChild;
  while Child <> nil do
  begin
    Next := Child.NextSibling;
    case Child.Kind of
      gpNodeDocumentType, gpNodeText, gpNodeCData:
        ;
      gpNodeComment:
        if not FConfig.Comments then
          ANode.DiscardChild(Child);
      gpNodeProcessingInstruction:
        if (FConfig.HasProcessingInstructions and
            (IndexOfString(FConfig.ProcessingInstructions, Child.Name) < 0)) or
           (FConfig.HasRemoveProcessingInstructions and
            (IndexOfString(FConfig.RemoveProcessingInstructions, Child.Name) >= 0)) then
          ANode.DiscardChild(Child);
      gpNodeElement:
        begin
          E := TGpElement(Child);
          Local := E.LocalName;
          NS := NormNS(E.NamespaceURI);
          Remove := False;
          Replace := False;
          Entry := -1;
          if ASafe and IsBaselineUnsafe(Local, NS) then
            Remove := True
          else if IndexOfName(FConfig.ReplaceWithChildrenElements, Local, NS) >= 0 then
            Replace := True
          else if FConfig.HasElements then
          begin
            Entry := FindElementEntry(Local, NS);
            Remove := Entry < 0;
          end
          else
            Remove := IndexOfName(FConfig.RemoveElements, Local, NS) >= 0;
          if Remove then
          begin
            ANode.DiscardChild(Child);
            Child := Next;
            Continue;
          end;
          if Replace then
          begin
            P := Child.Parent;
            FirstMoved := Child.FirstChild;
            while Child.FirstChild <> nil do
              P.InsertBefore(Child.FirstChild, Child);
            P.DiscardChild(Child);
            if FirstMoved <> nil then
              Next := FirstMoved;
            Child := Next;
            Continue;
          end;
          // Keep: filter attributes (last to first).
          var Inits := E.AttributeInits;
          for var I := High(Inits) downto 0 do
          begin
            var AttrLocal := Inits[I].LocalName;
            if AttrLocal = '' then
              AttrLocal := Inits[I].Name;
            if not AttributeAllowed(Entry, AttrLocal, Inits[I].NamespaceURI, ASafe) or
               ((ASafe or not FConfig.JavascriptURLs) and
                ShouldRemoveForJavascriptURL(Local, NS, AttrLocal, Inits[I].NamespaceURI, Inits[I].Value)) then
              E.RemoveAttributeNS(Inits[I].NamespaceURI, AttrLocal);
          end;
          if E is TGpTemplateElement then
            SanitizeChildren(TGpTemplateElement(E).Content, ASafe);
          var Shadow := ShadowRootOfNode(E);
          if Shadow <> nil then
            SanitizeChildren(Shadow, ASafe);
          SanitizeChildren(E, ASafe);
        end;
    end;
    Child := Next;
  end;
end;

procedure TGpSanitizer.Sanitize(ANode: TGpNode; ASafe: Boolean);
begin
  if ANode <> nil then
    SanitizeChildren(ANode, ASafe);
end;

{ TGpDOMParser }

function TGpDOMParser.ParseFromString(const AString, AType: string): TGpDocument;
begin
  if SameText(AType, 'text/html') then
    Result := TGpDocument.Parse(AString)
  else
    Result := nil; // text/xml, application/xml, application/xhtml+xml, image/svg+xml: no XML parser yet
end;

{ TGpXMLSerializer }

function XmlEscape(const S: string; AInAttribute: Boolean): string;
var
  C: Char;
begin
  Result := '';
  for C in S do
    case C of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': if AInAttribute then Result := Result + '&quot;' else Result := Result + C;
      #9: if AInAttribute then Result := Result + '&#x9;' else Result := Result + C;
      #10: if AInAttribute then Result := Result + '&#xA;' else Result := Result + C;
      #13: if AInAttribute then Result := Result + '&#xD;' else Result := Result + C;
    else
      Result := Result + C;
    end;
end;

function IsHtmlVoid(const ALocal: string): Boolean;
const
  Voids: array[0..13] of string = ('area', 'base', 'br', 'col', 'embed', 'hr', 'img',
    'input', 'link', 'meta', 'source', 'track', 'wbr', 'param');
begin
  for var V in Voids do
    if SameText(ALocal, V) then
      Exit(True);
  Result := False;
end;

function SerializeXml(ANode: TGpNode; const ADefaultNS: string; const ADeclared: TArray<string>): string;
var
  E: TGpElement;
  NS, Name, Attrs, Inner, NewDefault: string;
  Declared: TArray<string>;
  Inits: TArray<TGpAttrInit>;
  C: TGpNode;
  DT: TGpDocumentType;

  function PrefixDeclared(const APrefix, ANamespaceURI: string): Boolean;
  begin
    Result := IndexOfString(Declared, APrefix + '=' + ANamespaceURI) >= 0;
  end;

begin
  Result := '';
  case ANode.Kind of
    gpNodeDocument, gpNodeDocumentFragment:
      for C in ANode.ChildNodes do
        Result := Result + SerializeXml(C, ADefaultNS, ADeclared);
    gpNodeText:
      Result := XmlEscape(ANode.Data, False);
    gpNodeCData:
      Result := '<![CDATA[' + ANode.Data + ']]>';
    gpNodeComment:
      Result := '<!--' + ANode.Data + '-->';
    gpNodeProcessingInstruction:
      Result := '<?' + ANode.Name + ' ' + ANode.Data + '?>';
    gpNodeDocumentType:
      begin
        DT := TGpDocumentType(ANode);
        Result := '<!DOCTYPE ' + DT.Name;
        if DT.PublicId <> '' then
          Result := Result + ' PUBLIC "' + DT.PublicId + '"'
        else if DT.SystemId <> '' then
          Result := Result + ' SYSTEM';
        if DT.SystemId <> '' then
          Result := Result + ' "' + DT.SystemId + '"';
        Result := Result + '>';
      end;
    gpNodeElement:
      begin
        E := TGpElement(ANode);
        NS := NormNS(E.NamespaceURI);
        Declared := Copy(ADeclared);
        Inits := E.AttributeInits;
        Attrs := '';
        NewDefault := ADefaultNS;
        if E.Prefix <> '' then
        begin
          Name := E.Prefix + ':' + E.LocalName;
          if not PrefixDeclared(E.Prefix, NS) then
          begin
            Attrs := Attrs + ' xmlns:' + E.Prefix + '="' + XmlEscape(NS, True) + '"';
            Declared := Declared + [E.Prefix + '=' + NS];
          end;
        end
        else
        begin
          Name := E.LocalName;
          if NS <> ADefaultNS then
          begin
            Attrs := Attrs + ' xmlns="' + XmlEscape(NS, True) + '"';
            NewDefault := NS;
          end;
        end;
        for var A in Inits do
        begin
          var Local := A.LocalName;
          if Local = '' then
            Local := A.Name;
          // Namespace declarations present on the element are regenerated above.
          if (A.NamespaceURI = XmlnsNamespace) or ((A.NamespaceURI = '') and (A.Name = 'xmlns')) then
            Continue;
          if A.NamespaceURI = '' then
            Attrs := Attrs + ' ' + Local
          else if A.NamespaceURI = XmlNamespace then
            Attrs := Attrs + ' xml:' + Local
          else if A.NamespaceURI = GpXLinkNamespace then
          begin
            if not PrefixDeclared('xlink', GpXLinkNamespace) then
            begin
              Attrs := Attrs + ' xmlns:xlink="' + GpXLinkNamespace + '"';
              Declared := Declared + ['xlink=' + GpXLinkNamespace];
            end;
            Attrs := Attrs + ' xlink:' + Local;
          end
          else if A.Prefix <> '' then
          begin
            if not PrefixDeclared(A.Prefix, A.NamespaceURI) then
            begin
              Attrs := Attrs + ' xmlns:' + A.Prefix + '="' + XmlEscape(A.NamespaceURI, True) + '"';
              Declared := Declared + [A.Prefix + '=' + A.NamespaceURI];
            end;
            Attrs := Attrs + ' ' + A.Prefix + ':' + Local;
          end
          else
            Attrs := Attrs + ' ' + Local;
          Attrs := Attrs + '="' + XmlEscape(A.Value, True) + '"';
        end;
        Inner := '';
        if E is TGpTemplateElement then
          Inner := SerializeXml(TGpTemplateElement(E).Content, NewDefault, Declared)
        else
          for C in E.ChildNodes do
            Inner := Inner + SerializeXml(C, NewDefault, Declared);
        if (Inner = '') and (NS = GpHtmlNamespace) and IsHtmlVoid(E.LocalName) then
          Result := '<' + Name + Attrs + ' />'
        else if (Inner = '') and (NS <> GpHtmlNamespace) then
          Result := '<' + Name + Attrs + '/>'
        else
          Result := '<' + Name + Attrs + '>' + Inner + '</' + Name + '>';
      end;
  end;
end;

function TGpXMLSerializer.SerializeToString(ANode: TGpNode): string;
begin
  if ANode = nil then
    Exit('');
  Result := SerializeXml(ANode, '', nil);
end;

initialization

finalization
  FreeAndNil(GDefaultSanitizer);

end.
