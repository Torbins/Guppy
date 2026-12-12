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
  System.SysUtils, System.Classes, System.Generics.Collections, System.JSON, Gp.Dom,
  Gp.Html.Tokenizer;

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
    // Foreign elements dump as "<svg local>"/"<math local>"; foreign attributes
    // as "<prefix> <local>"; DOCTYPE dumps public/system ids when present.
    class function DumpChildren(const ANode: TGpNode): string; static;

    // ---- tokenizer tests (data/html5lib-tokenizer/FORMAT.md) ----
    // "doubleEscaped": second round of \uHHHH unescaping (may yield lone surrogates)
    class function UnescapeDouble(const S: string): string; static;
    // canonical one-line-per-token form of an expected "output" array; adjacent
    // Character tokens coalesced, attributes sorted by name (ordinal)
    class function CanonicalExpected(const AOutput: TJSONArray; ADoubleEscaped: Boolean): string; static;
    // same canonical form for Gp.Html.Tokenizer output. Character references are
    // already decoded by the tokenizer (PLAN 21.c); output taken verbatim. DOCTYPE is
    // reported as name/null/null/no-quirks (no ids or force-quirks in the token).
    // Error tokens are ignored; EOF ends the stream.
    class function CanonicalEngine(const ATokens: TArray<TGpHtmlToken>): string; static;
  end;

implementation

uses
  System.Generics.Defaults, Gp.Conformance;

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
  for var C in ANode.ChildNodes do
    DumpNode(C, ADepth, SB);
end;

procedure DumpNode(const ANode: TGpNode; ADepth: Integer; const SB: TStringBuilder);
var
  Attrs: TArray<TGpAttr>;
begin
  case ANode.Kind of
    gpNodeElement:
      begin
        if TGpElement(ANode).NamespaceURI = 'http://www.w3.org/2000/svg' then
          DumpLine(SB, ADepth, '<svg ' + TGpElement(ANode).LocalName + '>')
        else if TGpElement(ANode).NamespaceURI = 'http://www.w3.org/1998/Math/MathML' then
          DumpLine(SB, ADepth, '<math ' + TGpElement(ANode).LocalName + '>')
        else
          DumpLine(SB, ADepth, '<' + TGpElement(ANode).TagName + '>');
        Attrs := TGpElement(ANode).Attributes;
        // html5lib dumps attributes sorted by (namespace, local name)
        TArray.Sort<TGpAttr>(Attrs, TDelegatedComparer<TGpAttr>.Construct(
          function(const A, B: TGpAttr): Integer
          begin
            Result := CompareStr(A.NamespaceURI, B.NamespaceURI);
            if Result = 0 then
              Result := CompareStr(A.LocalName, B.LocalName);
            if Result = 0 then
              Result := CompareStr(A.Name, B.Name);
          end));
        for var A in Attrs do
        begin
          var AttrName := A.Name;
          if A.NamespaceURI <> '' then
          begin
            var AttrPrefix := A.Prefix;
            if AttrPrefix = '' then
            begin
              if A.NamespaceURI = 'http://www.w3.org/1999/xlink' then
                AttrPrefix := 'xlink'
              else if A.NamespaceURI = 'http://www.w3.org/XML/1998/namespace' then
                AttrPrefix := 'xml'
              else if A.NamespaceURI = 'http://www.w3.org/2000/xmlns/' then
                AttrPrefix := 'xmlns';
            end;
            if AttrPrefix <> '' then
              AttrName := AttrPrefix + ' ' + A.LocalName
            else
              AttrName := A.LocalName;
          end;
          DumpLine(SB, ADepth + 1, AttrName + '="' + A.Value + '"');
        end;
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
      begin
        var Dt := TGpDocumentType(ANode);
        var DtLine := '<!DOCTYPE ' + Dt.Name;
        if Dt.HasPublicId or Dt.HasSystemId then
          DtLine := DtLine + ' "' + Dt.PublicId + '" "' + Dt.SystemId + '"';
        DumpLine(SB, ADepth, DtLine + '>');
      end;
    gpNodeCData:
      // HTML has no CDATA nodes outside foreign content; dumped as-is so it never
      // masquerades as the spec's bogus comment
      DumpLine(SB, ADepth, '<![CDATA[' + ANode.Data + ']]>');
    gpNodeProcessingInstruction:
      DumpLine(SB, ADepth, '<?' + ANode.Name + ' ' + ANode.Data + '?>');
    gpNodeDocument, gpNodeDocumentFragment:
      DumpList(ANode, ADepth, SB);
  end;
end;

// ---------- tokenizer canonical form ----------

type
  TCanonAttr = record
    Name, Value: string;
  end;

  TCanonWriter = class
  private
    FLines: TStringBuilder;
    FPendingChars: TStringBuilder;
    FHasPending: Boolean;
    procedure Line(const S: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Chars(const S: string);
    procedure FlushChars;
    procedure Token(const S: string);
    procedure StartTag(const AName: string; AAttrs: TArray<TCanonAttr>; ASelfClosing: Boolean);
    function Text: string;
  end;

function Q(const S: string): string;
begin
  Result := '"' + TGpConformance.Escape(S) + '"';
end;

constructor TCanonWriter.Create;
begin
  inherited Create;
  FLines := TStringBuilder.Create;
  FPendingChars := TStringBuilder.Create;
end;

destructor TCanonWriter.Destroy;
begin
  FPendingChars.Free;
  FLines.Free;
  inherited Destroy;
end;

procedure TCanonWriter.Line(const S: string);
begin
  if FLines.Length > 0 then
    FLines.Append(#10);
  FLines.Append(S);
end;

procedure TCanonWriter.Chars(const S: string);
begin
  FPendingChars.Append(S);
  FHasPending := True;
end;

procedure TCanonWriter.FlushChars;
begin
  if FHasPending and (FPendingChars.Length > 0) then
    Line('Character ' + Q(FPendingChars.ToString));
  FPendingChars.Clear;
  FHasPending := False;
end;

procedure TCanonWriter.Token(const S: string);
begin
  FlushChars;
  Line(S);
end;

procedure TCanonWriter.StartTag(const AName: string; AAttrs: TArray<TCanonAttr>; ASelfClosing: Boolean);
var
  SB: TStringBuilder;
begin
  TArray.Sort<TCanonAttr>(AAttrs, TDelegatedComparer<TCanonAttr>.Construct(
    function(const A, B: TCanonAttr): Integer
    begin
      Result := CompareStr(A.Name, B.Name);
    end));
  SB := TStringBuilder.Create;
  try
    SB.Append('StartTag ').Append(Q(AName)).Append(' {');
    for var I := 0 to High(AAttrs) do
    begin
      if I > 0 then
        SB.Append(', ');
      SB.Append(Q(AAttrs[I].Name)).Append('=').Append(Q(AAttrs[I].Value));
    end;
    SB.Append('}');
    if ASelfClosing then
      SB.Append(' /');
    Token(SB.ToString);
  finally
    SB.Free;
  end;
end;

function TCanonWriter.Text: string;
begin
  FlushChars;
  Result := FLines.ToString;
end;

function IsHex4(const S: string; out AValue: Integer): Boolean;
begin
  AValue := 0;
  if Length(S) <> 4 then
    Exit(False);
  for var C in S do
  begin
    AValue := AValue shl 4;
    case C of
      '0'..'9': Inc(AValue, Ord(C) - Ord('0'));
      'a'..'f': Inc(AValue, Ord(C) - Ord('a') + 10);
      'A'..'F': Inc(AValue, Ord(C) - Ord('A') + 10);
    else
      Exit(False);
    end;
  end;
  Result := True;
end;

class function TGpHtml5lib.UnescapeDouble(const S: string): string;
var
  SB: TStringBuilder;
  I, V: Integer;
begin
  SB := TStringBuilder.Create;
  try
    I := 1;
    while I <= Length(S) do
    begin
      if (S[I] = '\') and (I + 5 <= Length(S)) and (S[I + 1] = 'u') and IsHex4(Copy(S, I + 2, 4), V) then
      begin
        SB.Append(Char(V));
        Inc(I, 6);
      end
      else
      begin
        SB.Append(S[I]);
        Inc(I);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TGpHtml5lib.CanonicalExpected(const AOutput: TJSONArray; ADoubleEscaped: Boolean): string;
var
  W: TCanonWriter;

  function Str(const V: TJSONValue): string;
  begin
    if (V = nil) or (V is TJSONNull) then
      Exit('null');
    if V is TJSONString then
    begin
      Result := TJSONString(V).Value;
      if ADoubleEscaped then
        Result := UnescapeDouble(Result);
      Exit(Q(Result));
    end;
    Result := V.ToJSON;
  end;

  function Raw(const V: TJSONValue): string;
  begin
    Result := '';
    if V is TJSONString then
    begin
      Result := TJSONString(V).Value;
      if ADoubleEscaped then
        Result := UnescapeDouble(Result);
    end;
  end;

var
  Tok: TJSONArray;
  Kind: string;
  Attrs: TArray<TCanonAttr>;
begin
  W := TCanonWriter.Create;
  try
    for var V in AOutput do
    begin
      if not (V is TJSONArray) or (TJSONArray(V).Count = 0) then
      begin
        W.Token('Invalid ' + V.ToJSON);
        Continue;
      end;
      Tok := TJSONArray(V);
      Kind := Raw(Tok.Items[0]);
      if Kind = 'Character' then
        W.Chars(Raw(Tok.Items[1]))
      else if Kind = 'StartTag' then
      begin
        Attrs := nil;
        if (Tok.Count > 2) and (Tok.Items[2] is TJSONObject) then
          for var P in TJSONObject(Tok.Items[2]) do
          begin
            SetLength(Attrs, Length(Attrs) + 1);
            Attrs[High(Attrs)].Name := Raw(P.JsonString);
            Attrs[High(Attrs)].Value := Raw(P.JsonValue);
          end;
        W.StartTag(Raw(Tok.Items[1]), Attrs, (Tok.Count > 3) and (Tok.Items[3] is TJSONTrue));
      end
      else if Kind = 'EndTag' then
        W.Token('EndTag ' + Str(Tok.Items[1]))
      else if (Kind = 'Comment') or (Kind = 'ProcessingInstruction') then
        W.Token(Kind + ' ' + Str(Tok.Items[1]))
      else if Kind = 'DOCTYPE' then
      begin
        var Quirks := 'quirks';
        if (Tok.Count > 4) and (Tok.Items[4] is TJSONTrue) then
          Quirks := 'no-quirks';
        W.Token('DOCTYPE ' + Str(Tok.Items[1]) + ' ' + Str(Tok.Items[2]) + ' ' + Str(Tok.Items[3]) + ' ' + Quirks);
      end
      else
        W.Token('Unknown ' + V.ToJSON);
    end;
    Result := W.Text;
  finally
    W.Free;
  end;
end;

class function TGpHtml5lib.CanonicalEngine(const ATokens: TArray<TGpHtmlToken>): string;
var
  W: TCanonWriter;
  Attrs: TArray<TCanonAttr>;
begin
  W := TCanonWriter.Create;
  try
    for var T in ATokens do
    begin
      case T.Kind of
        gpHtmlText:
          W.Chars(T.Data);
        gpHtmlStartTag:
          begin
            SetLength(Attrs, Length(T.Attributes));
            for var I := 0 to High(T.Attributes) do
            begin
              Attrs[I].Name := T.Attributes[I].Name;
              Attrs[I].Value := T.Attributes[I].Value;
            end;
            W.StartTag(T.Name, Attrs, T.SelfClosing);
          end;
        gpHtmlEndTag:
          W.Token('EndTag ' + Q(T.Name));
        gpHtmlComment:
          W.Token('Comment ' + Q(T.Data));
        gpHtmlDoctype:
          begin
            var Line := 'DOCTYPE ';
            if T.Name = '' then
              Line := Line + 'null'
            else
              Line := Line + Q(T.Name);
            if T.HasPublicId then
              Line := Line + ' ' + Q(T.PublicId)
            else
              Line := Line + ' null';
            if T.HasSystemId then
              Line := Line + ' ' + Q(T.SystemId)
            else
              Line := Line + ' null';
            if T.ForceQuirks then
              Line := Line + ' quirks'
            else
              Line := Line + ' no-quirks';
            W.Token(Line);
          end;
        gpHtmlCData:
          W.Token('CDATA ' + Q(T.Data)); // never equal to html5lib output in HTML content
        gpHtmlProcessingInstruction:
          W.Token('ProcessingInstruction ' + Q(T.Name));
        gpHtmlError:
          ;
        gpHtmlEOF:
          Break;
      end;
    end;
    Result := W.Text;
  finally
    W.Free;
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
