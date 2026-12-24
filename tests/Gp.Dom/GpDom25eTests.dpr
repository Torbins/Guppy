{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDom25eTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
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
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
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
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function FindAttr(const Items: TArray<TGpAttr>; const AName: string): TGpAttr;
begin
  Result := Default(TGpAttr);
  for var A in Items do
    if A.Name = AName then
      Exit(A);
end;

procedure ClearAttributes(E: TGpElement);
begin
  while Length(E.Attributes) > 0 do
    E.RemoveAttribute(E.Attributes[0].Name);
end;

const
  SvgNS = 'http://www.w3.org/2000/svg';
  XlinkNS = 'http://www.w3.org/1999/xlink';
  OtherNS = 'urn:other';
  XmlNS = 'urn:example';

var
  Doc: TGpDocument;
  E, E2, Cloned, Plain, Mixed: TGpElement;
  S: string;
  SourceAttr, ClonedAttr: TGpAttr;

begin
  ReportMemoryLeaksOnShutdown := True;

  Doc := TGpDocument.Create;
  try
    Check(Doc.NamespaceURI = '', 'document namespaceURI empty');

    Plain := Doc.CreateElement('div');
    try
      Check(Plain.NamespaceURI = '', 'ordinary element no namespace');
      Check(Plain.Prefix = '', 'ordinary element no prefix');
      Check(Plain.LocalName = 'div', 'ordinary element localName');
      Plain.SetAttribute('href', 'plain');
      Check(Plain.Attributes[0].NamespaceURI = '', 'ordinary attr no namespace');
      Check(Plain.Attributes[0].Prefix = '', 'ordinary attr no prefix');
      Check(Plain.Attributes[0].LocalName = 'href', 'ordinary attr localName');
      Check(Plain.Attributes[0].Name = 'href', 'ordinary attr name');
    finally
      Plain.Free;
    end;

    // No-namespace attr localName retains a literal colon; NS names split a prefix.
    Plain := Doc.CreateElement('div');
    try
      Plain.SetAttribute('a:b', 'literal');
      Check(Plain.HasAttributeNS('', 'a:b'), 'no-namespace attr localName keeps colon');
      Check(not Plain.HasAttributeNS('', 'b'), 'no-namespace attr no prefix split');
      Check(Plain.GetAttributeNS('', 'a:b', S) and (S = 'literal'), 'no-namespace attr NS read');
    finally
      Plain.Free;
    end;

    Mixed := Doc.CreateElementNS(SvgNS, 'svg:CamelCase');
    try
      Check(Mixed.NamespaceURI = SvgNS, 'CreateElementNS namespaceURI');
      Check(Mixed.Name = 'svg:CamelCase', 'CreateElementNS qualified name case');
      Check(Mixed.Prefix = 'svg', 'CreateElementNS prefix');
      Check(Mixed.LocalName = 'CamelCase', 'CreateElementNS localName');
    finally
      Mixed.Free;
    end;

    E := Doc.CreateElementNS(SvgNS, 'svg');
    Doc.AppendChild(E);
    Check(E.NamespaceURI = SvgNS, 'CreateElementNS svg namespace');
    Check(E.TagName = 'svg', 'CreateElementNS svg tag');
    Check(E.LocalName = 'svg', 'CreateElementNS svg localName');
    Check(E.Prefix = '', 'CreateElementNS svg prefix');

    Check(not E.HasAttributeNS(XlinkNS, 'href'), 'attribute NS absent');
    Check(not E.GetAttributeNS(XlinkNS, 'href', S), 'GetAttributeNS absent output');
    Check(S = '', 'GetAttributeNS absent clears output');
    Check(E.GetAttributeNS(XlinkNS, 'href') = '', 'GetAttributeNS absent string overload');

    E.SetAttributeNS(XlinkNS, 'xlink:href', '#one');
    Check(E.HasAttributeNS(XlinkNS, 'href'), 'HasAttributeNS localName');
    Check(E.GetAttributeNS(XlinkNS, 'href', S), 'GetAttributeNS out');
    Check(S = '#one', 'GetAttributeNS value');
    Check(E.GetAttributeNS(XlinkNS, 'href') = '#one', 'GetAttributeNS string overload');
    Check(E.GetAttribute('xlink:href', S) and (S = '#one'), 'GetAttribute sees qualified name');
    Check(not E.GetAttributeNS(XlinkNS, 'xlink:href', S), 'GetAttributeNS uses localName');
    Check(not E.GetAttributeNS('', 'href', S), 'GetAttributeNS namespace matching');
    Check(not E.GetAttributeNS(OtherNS, 'href', S), 'GetAttributeNS other namespace');

    SourceAttr := FindAttr(E.Attributes, 'xlink:href');
    Check(SourceAttr.NamespaceURI = XlinkNS, 'attr namespaceURI');
    Check(SourceAttr.Prefix = 'xlink', 'attr prefix');
    Check(SourceAttr.LocalName = 'href', 'attr localName');
    Check(SourceAttr.Value = '#one', 'attr value');
    Check(SourceAttr.HasValue, 'attr HasValue');

    E.SetAttributeNS(XlinkNS, 'xlink:href', '#two');
    Check(E.GetAttributeNS(XlinkNS, 'href') = '#two', 'SetAttributeNS update value');
    Check(Length(E.Attributes) = 1, 'SetAttributeNS update no duplicate');
    E.SetAttributeNS(XlinkNS, 'xlink2:href', '#three');
    SourceAttr := FindAttr(E.Attributes, 'xlink2:href');
    Check(SourceAttr.NamespaceURI = XlinkNS, 'SetAttributeNS rename prefix namespace');
    Check(SourceAttr.Prefix = 'xlink2', 'SetAttributeNS rename prefix');
    Check(SourceAttr.LocalName = 'href', 'SetAttributeNS rename local stable');
    Check(E.GetAttributeNS(XlinkNS, 'href') = '#three', 'SetAttributeNS rename value read');
    Check(Length(E.Attributes) = 1, 'SetAttributeNS rename no duplicate');

    E.SetAttributeNS(XlinkNS, 'xlink2:href', 'xlink-value');
    E.SetAttribute('xlink2:href', 'set-attribute-value');
    Check(E.GetAttributeNS(XlinkNS, 'href') = 'set-attribute-value', 'SetAttribute preserves matching attr namespace');
    Check(Length(E.Attributes) = 1, 'SetAttribute matching qualified name no duplicate');

    E.RemoveAttributeNS(XlinkNS, 'href');
    Check(not E.HasAttributeNS(XlinkNS, 'href'), 'RemoveAttributeNS');
    Check(Length(E.Attributes) = 0, 'RemoveAttributeNS length');

    E.SetAttributeNS(XlinkNS, 'a:value', 'one');
    E.SetAttributeNS(OtherNS, 'b:value', 'two');
    E.SetAttribute('value', 'plain');
    Check(E.GetAttributeNS(XlinkNS, 'value') = 'one', 'same localName XlinkNS');
    Check(E.GetAttributeNS(OtherNS, 'value') = 'two', 'same localName OtherNS');
    Check(E.GetAttributeNS('', 'value') = 'plain', 'same localName no namespace');
    Check(Length(E.Attributes) = 3, 'namespaces coexist');
    Check(E.GetAttributeNS(XlinkNS, 'VALUE') = '', 'NS localName case sensitive');
    ClearAttributes(E);

    E.SetAttributeNS(XmlNS, 'x:Name', 'upper');
    Check(E.HasAttributeNS(XmlNS, 'Name'), 'namespaced attr local case match');
    Check(not E.HasAttributeNS(XmlNS, 'name'), 'namespaced attr local case no fold');
    E.RemoveAttributeNS(XmlNS, 'Name');
    Check(Length(E.Attributes) = 0, 'RemoveAttributeNS case');

    E.SetAttributeNS(XlinkNS, 'xlink:href', '#clone');
    E.SetAttribute('class', 'icon');
    Cloned := TGpElement(E.Clone(True));
    try
      Check(Cloned.NamespaceURI = SvgNS, 'clone element namespaceURI');
      Check(Cloned.Prefix = E.Prefix, 'clone element prefix');
      Check(Cloned.LocalName = E.LocalName, 'clone element localName');
      Check(Cloned.Name = E.Name, 'clone element name');
      Check(Cloned.GetAttributeNS(XlinkNS, 'href') = '#clone', 'clone namespaced attr value');
      Check(Cloned.HasAttributeNS(XlinkNS, 'href'), 'clone namespaced attr NS');
      Check(Cloned.IsEqualNode(E), 'clone namespaced equal');
      ClonedAttr := FindAttr(Cloned.Attributes, 'xlink:href');
      Check(ClonedAttr.NamespaceURI = XlinkNS, 'clone attr namespaceURI');
      Check(ClonedAttr.Prefix = 'xlink', 'clone attr prefix');
      Check(ClonedAttr.LocalName = 'href', 'clone attr localName');
    finally
      Cloned.Free;
    end;

    // DOM equality compares namespace + localName + value, order-insensitively;
    // an attribute prefix difference does not by itself make attrs unequal.
    ClearAttributes(E);
    E.SetAttributeNS(XlinkNS, 'a:href', 'x');
    E2 := Doc.CreateElementNS(SvgNS, 'svg');
    try
      E2.SetAttributeNS(XlinkNS, 'b:href', 'x');
      Check(E.IsEqualNode(E2), 'equal attr prefix independence');
      E2.RemoveAttributeNS(XlinkNS, 'href');
      E2.SetAttributeNS(OtherNS, 'b:href', 'x');
      Check(not E.IsEqualNode(E2), 'attr namespace inequality');
      E2.RemoveAttributeNS(OtherNS, 'href');
      E2.SetAttributeNS(XlinkNS, 'b:href', 'x');
      Check(E.IsEqualNode(E2), 'equal attr namespace restored');
      E2.SetAttributeNS(XlinkNS, 'b:href', 'y');
      Check(not E.IsEqualNode(E2), 'attr value inequality');
      E2.SetAttributeNS(XlinkNS, 'b:href', 'x');
      Check(E.IsEqualNode(E2), 'attr value restored');
    finally
      E2.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpDom25eTests PASS');
end.
