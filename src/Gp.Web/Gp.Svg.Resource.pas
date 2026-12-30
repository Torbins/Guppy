{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Resource;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Dom, Gp.Loader, Gp.Url;

type
  TGpSvgImageStore = procedure(const Doc: TGpDocument; const AUrl: string; const AResult: TGpLoadResult);

  TGpSvgResourceLoader = class sealed
  private
    class function ImportSvgDocument(const Text, Url: string): TGpDocument; static;
    class function SvgUseOriginAllowed(const Owner, Resource: TGpUrl): Boolean; static;
  public
    class function ParseSvgResource(const AResource: TGpResource): TGpDocument; static;
    class procedure LoadReferences(const ADocument: TGpDocument; const ALoader: TGpLoader;
      AStoreImage: TGpSvgImageStore); static;
  end;

implementation

uses
  System.SysUtils, System.Variants, System.Win.ComObj, System.Generics.Collections, Winapi.ActiveX;

class function TGpSvgResourceLoader.ImportSvgDocument(const Text, Url: string): TGpDocument;
const
  SvgNs = 'http://www.w3.org/2000/svg';
var
  Document: TGpDocument;
  Remaining: Integer;

  procedure ImportNode(const Node: OleVariant; const Parent: TGpNode; Depth: Integer);
  begin
    if (Remaining = 0) or (Depth >= 128) then
      Abort;
    Dec(Remaining);
    case Integer(Node.nodeType) of
      1:
        begin
          var El := Document.CreateElementNS(VarToStr(Node.namespaceURI), VarToStr(Node.nodeName));
          Parent.AppendChild(El);
          var Attributes: OleVariant := Node.attributes;
          for var I := 0 to Integer(Attributes.length) - 1 do
          begin
            var Attr: OleVariant := Attributes.item[I];
            El.SetAttributeNS(VarToStr(Attr.namespaceURI), VarToStr(Attr.nodeName), VarToStr(Attr.nodeValue));
          end;
          var Children: OleVariant := Node.childNodes;
          for var I := 0 to Integer(Children.length) - 1 do
            ImportNode(Children.item[I], El, Depth + 1);
        end;
      3, 4: Parent.AppendChild(Document.CreateTextNode(VarToStr(Node.nodeValue)));
    end;
  end;

begin
  Result := nil;
  var Xml: OleVariant;
  var Root: OleVariant;
  Document := nil;
  try
    try
      Xml := CreateOleObject('Msxml2.DOMDocument.6.0');
      Xml.async := False;
      Xml.resolveExternals := False;
      Xml.validateOnParse := False;
      Xml.setProperty('ProhibitDTD', True);
      Xml.preserveWhiteSpace := True;
      if not Boolean(Xml.loadXML(Text)) then
        Exit;
      Root := Xml.documentElement;
      if (VarToStr(Root.namespaceURI) <> SvgNs) or (VarToStr(Root.baseName) <> 'svg') then
        Exit;
      Document := TGpXMLDocument.Create;
      Document.URL := Url;
      Remaining := 50000;
      ImportNode(Root, Document, 0);
      Result := Document;
      Document := nil;
    except
      // Failed XML or DOM import is an unavailable SVG resource.
    end;
  finally
    Document.Free;
  end;
end;

class function TGpSvgResourceLoader.ParseSvgResource(const AResource: TGpResource): TGpDocument;
begin
  Result := nil;
  var Text: string;
  if (AResource.Essence <> 'image/svg+xml') or (Length(AResource.Body) > 8 * 1024 * 1024) or
    not AResource.TryDecodeText(Text) then
    Exit;
  var Initialized := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  try
    Result := ImportSvgDocument(Text, AResource.FinalUrl.Serialize);
  finally
    if Initialized >= 0 then
      CoUninitialize;
  end;
end;

class function TGpSvgResourceLoader.SvgUseOriginAllowed(const Owner, Resource: TGpUrl): Boolean;
begin
  if Owner.IsFile and Resource.IsFile then
    Exit(True); // the loader applies the configured filesystem roots
  Result := (Owner.IsHttp or Owner.IsHttps) and (Resource.IsHttp or Resource.IsHttps) and
    (Owner.OriginString = Resource.OriginString);
end;

function ReferenceElements(ADocument: TGpDocument; const ATag: string): TArray<TGpElement>;
begin
  var Collection := ADocument.GetElementsByTagNameNS('http://www.w3.org/2000/svg', ATag);
  try
    SetLength(Result, Collection.Length);
    for var I := 0 to High(Result) do
      Result[I] := Collection.Item(I);
  finally
    Collection.Free;
  end;
end;

class procedure TGpSvgResourceLoader.LoadReferences(const ADocument: TGpDocument;
  const ALoader: TGpLoader; AStoreImage: TGpSvgImageStore);
var
  SvgBudget: Integer;
  Visited: TDictionary<TGpDocument, Byte>;

  procedure LoadSvgReferences(const Doc: TGpDocument; Depth: Integer);
  begin
    if (Depth >= 16) or Visited.ContainsKey(Doc) then
      Exit;
    Visited.Add(Doc, 0);
    for var Tag in ['use', 'image'] do
      for var El in ReferenceElements(Doc, Tag) do
      begin
        if SvgBudget = 0 then
          Exit;
        var Href := GpSvgHref(El);
        var Id: string;
        var Key := GpSvgResourceUrl(El, Href, Id);
        var Url, Owner: TGpUrl;
        if (Key = '') or not TGpUrl.TryParse(Key, Url) or
          (Doc.URL.Split(['#'], 2)[0] = Key) then
          Continue;
        TGpUrl.TryParse(Doc.URL, Owner);
        if (Tag = 'use') and not SvgUseOriginAllowed(Owner, Url) then
          Continue;
        var External: TGpDocument;
        var Bytes: TBytes;
        if Doc.TryGetSvgResource(Key, External) then
        begin
          if External <> nil then
          begin
            var FinalUrl: TGpUrl;
            if (Tag = 'use') and TGpUrl.TryParse(External.URL, FinalUrl) and
              SvgUseOriginAllowed(Owner, FinalUrl) then
              LoadSvgReferences(External, Depth + 1);
            Continue;
          end;
          if Tag = 'use' then
            Continue;
        end;
        if (Tag = 'image') and Doc.TryGetImageResource(Key, Bytes) then
          Continue;
        Dec(SvgBudget);
        var Response := ALoader.Load(Key);
        External := nil;
        if Response.IsOk and (Response.Value.StatusCode div 100 = 2) then
        begin
          var Resource := Response.Value;
          if (Tag = 'image') or SvgUseOriginAllowed(Owner, Resource.FinalUrl) then
            External := ParseSvgResource(Resource);
        end;
        if (Tag = 'use') or (External <> nil) then
        begin
          Doc.StoreSvgResource(Key, External);
          if (External <> nil) and (Tag = 'use') then
            LoadSvgReferences(External, Depth + 1);
        end
        else
          AStoreImage(Doc, Key, Response);
      end;
  end;

begin
  SvgBudget := 256;
  Visited := TDictionary<TGpDocument, Byte>.Create;
  try
    LoadSvgReferences(ADocument, 0);
  finally
    Visited.Free;
  end;
end;

end.
