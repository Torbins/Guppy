{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Conformance.Html5lib;

// html5lib tree-construction .dat reader (format: data/html5lib-tree/FORMAT.md)
// and a Gp.Dom -> html5lib tree dump. Test-support code, not engine code.
//
// Parsing is a line state machine on known "#section" headings, not a split on
// blank lines: #data may itself contain blank lines and literal CR characters.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, Gp.Dom;

type
  TGpHtml5libScript = (gpScriptBoth, gpScriptOff, gpScriptOn); // Both = no flag given

  TGpHtml5libTreeCase = record
    Index: Integer;            // 1-based position in its file
    Description: string;
    Data: string;              // input, final newline removed
    ErrorCount: Integer;       // #errors + #new-errors lines
    HasFragment: Boolean;
    FragmentContext: string;   // e.g. 'td', 'svg path', 'math mi'
    Script: TGpHtml5libScript;
    Document: string;          // expected dump, lines joined with #10, no trailing blank lines
  end;

  TGpHtml5lib = record
    class function ParseTreeTests(const AText: string): TArray<TGpHtml5libTreeCase>; static;
    // html5lib dump of ANode's children ("| " + 2 spaces per depth); lines joined with #10.
    // Gp.Dom has no namespaces: every element/attribute is dumped without a namespace prefix.
    class function DumpChildren(const ANode: TGpNode): string; static;
  end;

implementation

uses
  System.Generics.Defaults;

const
  Headings: array[0..7] of string = ('data', 'errors', 'new-errors', 'document-fragment',
    'script-off', 'script-on', 'document', 'description');

function HeadingOf(const ALine: string): string;
begin
  Result := '';
  if (ALine = '') or (ALine[1] <> '#') then
    Exit;
  for var H in Headings do
    if ALine = '#' + H then
      Exit(H);
end;

class function TGpHtml5lib.ParseTreeTests(const AText: string): TArray<TGpHtml5libTreeCase>;
var
  Cases: TList<TGpHtml5libTreeCase>;
  Sections: TObjectDictionary<string, TStringList>;
  Current: string;

  function SectionLines(const AName: string): TStringList;
  begin
    if not Sections.TryGetValue(AName, Result) then
      Result := nil;
  end;

  function JoinLines(const L: TStringList; ATrimTrailingBlank: Boolean): string;
  var
    N: Integer;
    SB: TStringBuilder;
  begin
    if L = nil then
      Exit('');
    N := L.Count;
    if ATrimTrailingBlank then
      while (N > 0) and (L[N - 1] = '') do
        Dec(N);
    SB := TStringBuilder.Create;
    try
      for var I := 0 to N - 1 do
      begin
        if I > 0 then
          SB.Append(#10);
        SB.Append(L[I]);
      end;
      Result := SB.ToString;
    finally
      SB.Free;
    end;
  end;

  function CountNonBlank(const L: TStringList): Integer;
  begin
    Result := 0;
    if L <> nil then
      for var S in L do
        if S <> '' then
          Inc(Result);
  end;

  procedure Flush;
  var
    C: TGpHtml5libTreeCase;
    L: TStringList;
  begin
    if SectionLines('data') = nil then
    begin
      Sections.Clear;
      Exit;
    end;
    C := Default(TGpHtml5libTreeCase);
    C.Index := Cases.Count + 1;
    C.Description := JoinLines(SectionLines('description'), True);
    C.Data := JoinLines(SectionLines('data'), False);
    C.ErrorCount := CountNonBlank(SectionLines('errors')) + CountNonBlank(SectionLines('new-errors'));
    L := SectionLines('document-fragment');
    C.HasFragment := L <> nil;
    if C.HasFragment and (L.Count > 0) then
      C.FragmentContext := L[0];
    if SectionLines('script-on') <> nil then
      C.Script := gpScriptOn
    else if SectionLines('script-off') <> nil then
      C.Script := gpScriptOff
    else
      C.Script := gpScriptBoth;
    C.Document := JoinLines(SectionLines('document'), True);
    Cases.Add(C);
    Sections.Clear;
  end;

var
  Lines: TArray<string>;
  H: string;
  L: TStringList;
begin
  Cases := TList<TGpHtml5libTreeCase>.Create;
  Sections := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  try
    Current := '';
    Lines := AText.Split([#10]); // LF only: CR inside data is content
    for var Line in Lines do
    begin
      H := HeadingOf(Line);
      if H <> '' then
      begin
        if ((H = 'data') and (SectionLines('data') <> nil)) or
           ((H = 'description') and (Sections.Count > 0)) then
          Flush;
        Current := H;
        if SectionLines(H) = nil then
          Sections.Add(H, TStringList.Create);
        Continue;
      end;
      if Current = '' then
        Continue;
      L := SectionLines(Current);
      if L <> nil then
        L.Add(Line);
    end;
    Flush;
    Result := Cases.ToArray;
  finally
    Sections.Free;
    Cases.Free;
  end;
end;

procedure DumpNode(const ANode: TGpNode; ADepth: Integer; const SB: TStringBuilder); forward;

procedure DumpLine(const SB: TStringBuilder; ADepth: Integer; const S: string);
begin
  if SB.Length > 0 then
    SB.Append(#10);
  SB.Append('| ').Append(StringOfChar(' ', 2 * ADepth)).Append(S);
end;

procedure DumpList(const ANode: TGpNode; ADepth: Integer; const SB: TStringBuilder);
begin
  for var C in ANode.Children do
    DumpNode(C, ADepth, SB);
end;

procedure DumpNode(const ANode: TGpNode; ADepth: Integer; const SB: TStringBuilder);
var
  Attrs: TArray<TGpAttr>;
begin
  case ANode.Kind of
    gpNodeElement:
      begin
        DumpLine(SB, ADepth, '<' + TGpElement(ANode).TagName + '>');
        Attrs := TGpElement(ANode).Attributes;
        // sorted by UTF-16 code unit (ordinal)
        TArray.Sort<TGpAttr>(Attrs, TDelegatedComparer<TGpAttr>.Construct(
          function(const A, B: TGpAttr): Integer
          begin
            Result := CompareStr(A.Name, B.Name);
          end));
        for var A in Attrs do
          DumpLine(SB, ADepth + 1, A.Name + '="' + A.Value + '"');
        if ANode is TGpTemplateElement then
        begin
          DumpLine(SB, ADepth + 1, 'content');
          if TGpTemplateElement(ANode).Content <> nil then
            DumpList(TGpTemplateElement(ANode).Content, ADepth + 2, SB);
        end
        else
          DumpList(ANode, ADepth + 1, SB);
      end;
    gpNodeText:
      DumpLine(SB, ADepth, '"' + ANode.Data + '"');
    gpNodeComment:
      DumpLine(SB, ADepth, '<!-- ' + ANode.Data + ' -->');
    gpNodeDocumentType:
      // Gp.Dom keeps no public/system id: name only (cases with ids will not match)
      DumpLine(SB, ADepth, '<!DOCTYPE ' + ANode.Name + '>');
    gpNodeCData:
      // HTML has no CDATA nodes outside foreign content; dumped as-is so it never
      // masquerades as the spec's bogus comment
      DumpLine(SB, ADepth, '<![CDATA[' + ANode.Data + ']]>');
    gpNodeDocument, gpNodeDocumentFragment:
      DumpList(ANode, ADepth, SB);
  end;
end;

class function TGpHtml5lib.DumpChildren(const ANode: TGpNode): string;
var
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    if ANode <> nil then
      DumpList(ANode, 0, SB);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.
