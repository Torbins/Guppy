{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpWebIdlConformanceTests;

// PLAN 26.e/f: parse the imported WebIDL files in webidl/ (the file list
// drives the element list) and check, per element interface, that
// (a) the factory creates the correct Delphi class, and (b) EVERY
// attribute/method declared in the WebIDL is present on that class
// (verified via System.RTTI enumeration — public properties are visible
// to TRttiType.GetProperties/GetMethods in dcc64 37.0; no published
// sections needed). Absence of a declared member is a failure; there is
// no implemented/staged classification table. The only test-side data
// is exception mapping for names that do not follow the general rules:
// tag/class derivation (TagForInterface/ExpectedClassName), a few member
// name mappings (PascalPropName: for -> HtmlFor, http-equiv -> HttpEquiv,
// accept-charset -> AcceptCharset, slot name -> SlotName, slot assign ->
// AssignSlotNodes, select/datalist options -> Options() function), the
// inherited-property allowlist, and the TGpDocument special case
// (its members are not declared in HTMLDocument.webidl). See
// webidl/MAPPING.md for intended semantics of each member.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  System.RTTI,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function ContainsName(const AList: array of string; const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(AList) do
    if SameText(AList[I], AName) then
      Exit(True);
  Result := False;
end;

function StripComments(const S: string): string;
var
  I, N: Integer;
  State: Integer; // 0 code, 1 block comment, 2 line comment, 3 string
begin
  Result := '';
  State := 0;
  N := Length(S);
  I := 1;
  while I <= N do
  begin
    if State = 1 then
    begin
      if (S[I] = '*') and (I < N) and (S[I + 1] = '/') then
      begin
        State := 0;
        Inc(I, 2);
      end
      else
      begin
        if S[I] = #10 then
          Result := Result + #10
        else
          Result := Result + ' ';
        Inc(I);
      end;
    end
    else if State = 2 then
    begin
      if S[I] = #10 then
      begin
        State := 0;
        Result := Result + #10;
      end;
      Inc(I);
    end
    else if State = 3 then
    begin
      Result := Result + S[I];
      if S[I] = '\' then
      begin
        if I < N then
          Result := Result + S[I + 1];
        Inc(I, 2);
      end
      else
      begin
        if S[I] = '"' then
          State := 0;
        Inc(I);
      end;
    end
    else if (S[I] = '/') and (I < N) and (S[I + 1] = '*') then
    begin
      State := 1;
      Result := Result + ' ';
      Inc(I, 2);
    end
    else if (S[I] = '/') and (I < N) and (S[I + 1] = '/') then
    begin
      State := 2;
      Inc(I, 2);
    end
    else
    begin
      if S[I] = '"' then
        State := 3;
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

procedure AddNameUnique(var AList: TArray<string>; const AName: string);
var
  I: Integer;
begin
  for I := 0 to High(AList) do
    if SameText(AList[I], AName) then
      Exit;
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AName;
end;

// Extract attribute and method names of interface AInterfaceName from one
// WebIDL file (statement-based, mirrors the generator).
procedure ParseWebIdlFile(const APath, AInterfaceName: string;
  var AAttrs, AMethods: TArray<string>);
var
  SL: TStringList;
  Text, Body, Stmt: string;
  I, J, Pos1, BracePos, Depth: Integer;
  Toks: TArray<string>;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(APath);
    Text := StripComments(SL.Text);
  finally
    SL.Free;
  end;
  I := 1;
  while I <= Length(Text) do
  begin
    Pos1 := Pos('interface', Copy(Text, I));
    if Pos1 = 0 then
      Exit;
    J := I + Pos1 - 1 + Length('interface');
    // skip optional 'mixin'
    while (J <= Length(Text)) and (Text[J] in [' ', #9, #10, #13]) do Inc(J);
    if Copy(Text, J, 5) = 'mixin' then
    begin
      Inc(J, 5);
      while (J <= Length(Text)) and (Text[J] in [' ', #9, #10, #13]) do Inc(J);
    end;
    // read candidate name
    var StartName := J;
    while (J <= Length(Text)) and (Text[J] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(J);
    if Copy(Text, StartName, J - StartName) = AInterfaceName then
    begin
      BracePos := Pos('{', Copy(Text, J));
      if BracePos = 0 then
        Exit;
      BracePos := J + BracePos - 1;
      Depth := 0;
      var K := BracePos;
      while K <= Length(Text) do
      begin
        if Text[K] = '{' then Inc(Depth)
        else if Text[K] = '}' then
        begin
          Dec(Depth);
          if Depth = 0 then
            Break;
        end;
        Inc(K);
      end;
      Body := Copy(Text, BracePos + 1, K - BracePos - 1);
      // split statements on ';'
      var Rest := Body;
      while Rest <> '' do
      begin
        var Semi := Pos(';', Rest);
        if Semi = 0 then
          Break;
        Stmt := Trim(Copy(Rest, 1, Semi - 1));
        Rest := Copy(Rest, Semi + 1);
        // strip bracket groups
        var Clean := '';
        var InBracket := False;
        for var C in Stmt do
        begin
          if C = '[' then InBracket := True
          else if C = ']' then InBracket := False
          else if not InBracket then Clean := Clean + C;
        end;
        Stmt := Trim(Clean);
        if Stmt = '' then
          Continue;
        Toks := Stmt.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
        if Length(Toks) = 0 then
          Continue;
        var IsAttr := False;
        for var T in Toks do
          if T = 'attribute' then
            IsAttr := True;
        if IsAttr then
        begin
          var Nm := Toks[High(Toks)];
          // strip trailing punctuation the split may have kept
          while (Length(Nm) > 0) and (Nm[Length(Nm)] in [';', ')']) do
            SetLength(Nm, Length(Nm) - 1);
          AddNameUnique(AAttrs, Nm);
        end
        else if Pos('(', Stmt) > 0 then
        begin
          // Parameter list opens at the first '(' outside <> groups
          // (generic return types like Promise<sequence<...>> contain
          // their own parentheses).
          var ParenPos := 0;
          var AngleDepth := 0;
          for var CI2 := 1 to Length(Stmt) do
          begin
            if Stmt[CI2] = '<' then
              Inc(AngleDepth)
            else if Stmt[CI2] = '>' then
              Dec(AngleDepth)
            else if (Stmt[CI2] = '(') and (AngleDepth = 0) then
            begin
              ParenPos := CI2;
              Break;
            end;
          end;
          if ParenPos = 0 then
            Continue;
          var Head := Trim(Copy(Stmt, 1, ParenPos - 1));
          var HToks := Head.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
          if Length(HToks) > 0 then
          begin
            var MName := HToks[High(HToks)];
            if SameText(MName, 'constructor') or SameText(MName, 'getter') or
               SameText(MName, 'setter') or SameText(MName, 'legacycaller') or
               SameText(MName, 'stringifier') or SameText(HToks[0], 'stringifier') or
               SameText(HToks[0], 'getter') or SameText(HToks[0], 'setter') or
               SameText(HToks[0], 'legacycaller') or SameText(HToks[0], 'constructor') then
              Continue;
            AddNameUnique(AMethods, MName);
          end;
        end;
      end;
    end;
    I := J;
  end;
end;

function TagForInterface(const AIface: string): string;
var
  S: string;
begin
  // Representative factory tag per interface; default derivation strips
  // the HTML/Element wrappers and lowercases. '' = no direct tag.
  if SameText(AIface, 'HTMLAnchorElement') then Exit('a')
  else if SameText(AIface, 'HTMLImageElement') then Exit('img')
  else if SameText(AIface, 'HTMLBRElement') then Exit('br')
  else if SameText(AIface, 'HTMLHRElement') then Exit('hr')
  else if SameText(AIface, 'HTMLOListElement') then Exit('ol')
  else if SameText(AIface, 'HTMLUListElement') then Exit('ul')
  else if SameText(AIface, 'HTMLDListElement') then Exit('dl')
  else if SameText(AIface, 'HTMLTableCaptionElement') then Exit('caption')
  else if SameText(AIface, 'HTMLTableCellElement') then Exit('td')
  else if SameText(AIface, 'HTMLTableColElement') then Exit('col')
  else if SameText(AIface, 'HTMLTableRowElement') then Exit('tr')
  else if SameText(AIface, 'HTMLTableSectionElement') then Exit('tbody')
  else if SameText(AIface, 'HTMLHeadingElement') then Exit('h1')
  else if SameText(AIface, 'HTMLModElement') then Exit('del')
  else if SameText(AIface, 'HTMLQuoteElement') then Exit('blockquote')
  else if SameText(AIface, 'HTMLDirectoryElement') then Exit('dir')
  else if SameText(AIface, 'HTMLParagraphElement') then Exit('p')
  else if SameText(AIface, 'HTMLUnknownElement') then Exit('foobar')
  else if SameText(AIface, 'HTMLElement') or SameText(AIface, 'HTMLDocument') or
          SameText(AIface, 'HTMLMediaElement') then Exit('');
  S := AIface;
  if Copy(S, 1, 4) = 'HTML' then
    S := Copy(S, 5);
  if Copy(S, Length(S) - 6, 7) = 'Element' then
    S := Copy(S, 1, Length(S) - 7);
  Result := LowerCase(S);
end;

function ExpectedClassName(const AIface: string): string;
begin
  if SameText(AIface, 'HTMLTemplateElement') then
    Result := 'TGpTemplateElement'
  else if SameText(AIface, 'HTMLDocument') then
    Result := 'TGpDocument'
  else if SameText(AIface, 'HTMLElement') then
    Result := 'TGpElement'
  else
    Result := 'TGp' + AIface;
end;

function PascalPropName(const AWebIdlName, AIface: string): string;
begin
  // WebIDL name -> expected Delphi property name (lowercase compare basis)
  if SameText(AWebIdlName, 'for') then
    Result := 'htmlfor'
  else if SameText(AWebIdlName, 'http-equiv') then
    Result := 'httpequiv'
  else if SameText(AWebIdlName, 'accept-charset') then
    Result := 'acceptcharset'
  else if SameText(AIface, 'HTMLSlotElement') and SameText(AWebIdlName, 'name') then
    Result := 'slotname'
  else
    Result := LowerCase(AWebIdlName);
end;

function RttiPropNames(AType: TRttiType): TArray<string>;
var
  Props: TArray<TRttiProperty>;
  P: TRttiProperty;
begin
  Result := nil;
  Props := AType.GetProperties;
  for P in Props do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := LowerCase(P.Name);
  end;
end;

function RttiMethodNames(AType: TRttiType): TArray<string>;
var
  Methods: TArray<TRttiMethod>;
  M: TRttiMethod;
begin
  Result := nil;
  Methods := AType.GetMethods;
  for M in Methods do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := LowerCase(M.Name);
  end;
end;

const
  // Properties inherited from TGpNode/TGpElement/TObject that RTTI reports
  // on every element class (allowed extras in the per-interface check).
  InheritedPropAllowlist: array[0..67] of string = (
    'classname', 'tagname', 'id', 'classnameattr', 'hidden', 'title', 'lang',
    'dir', 'attributes', 'style', 'shadowroot', 'kind', 'name', 'namespaceuri',
    'prefix', 'localname', 'data', 'parent', 'childnodes', 'children',
    'childcount', 'firstchild', 'lastchild', 'previoussibling', 'nextsibling',
    'parentelement', 'textcontent', 'innerhtml', 'outerhtml', 'ownerdocument',
    'assignedslot', 'parenttarget', 'translate', 'inert', 'accesskey',
    'accesskeylabel', 'contenteditable', 'iscontenteditable', 'draggable',
    'spellcheck', 'inputmode', 'enterkeyhint', 'autocapitalize', 'nonce',
    'popover', 'editcontext', 'headingoffset', 'headingreset', 'containertiming',
    'containertimingignore', 'innertext', 'outertext', 'offsetparent', 'offsettop',
    'offsetleft', 'offsetwidth', 'offsetheight', 'internals',
    'isformassociatedcustomelement', 'ontouchstart', 'ontouchend', 'ontouchmove',
    'ontouchcancel', 'autocorrect', 'styledirty', 'layoutdirty',
    'classlist', 'dataset');

procedure CheckDocumentRtti;
var
  Ctx: TRttiContext;
  DocProps, Needed: TArray<string>;
  I: Integer;
begin
  // TGpDocument reflected members come from the HTML/DOM specs, not from
  // Firefox HTMLDocument.webidl (which declares only a named getter).
  Ctx := TRttiContext.Create;
  try
    DocProps := RttiPropNames(Ctx.GetType(TGpDocument));
    Needed := ['title', 'head', 'body', 'documentelement', 'readystate', 'url', 'baseuri'];
    for I := 0 to High(Needed) do
      Check(ContainsName(DocProps, Needed[I]), 'TGpDocument RTTI property ' + Needed[I]);
  finally
    Ctx.Free;
  end;
end;

function LocateWebIdlDir: string;
var
  Candidates: TArray<string>;
  I: Integer;
begin
  Candidates := [
    '..\..\webidl',
    'webidl',
    '..\webidl',
    ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + '..\..\webidl'
  ];
  for I := 0 to High(Candidates) do
    if DirectoryExists(Candidates[I]) and FileExists(Candidates[I] + '\HTMLElement.webidl') then
      Exit(Candidates[I]);
  Result := '';
end;

var
  WebDir: string;
  Doc: TGpDocument;
  Iface, CTag, CCls: string;
  ParsedAttrs, ParsedMethods: TArray<string>;
  El: TGpElement;
  Ctx: TRttiContext;
  RT: TRttiType;
  PropNames, MethNames: TArray<string>;
  IsMapped: Boolean;
  Files: TStringList;
  SR: TSearchRec;
  FI: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  WebDir := LocateWebIdlDir;
  Check(WebDir <> '', 'locate webidl dir');
  CheckDocumentRtti;
  Ctx := TRttiContext.Create;
  try
  Doc := TGpDocument.Create;
  try
    // The file list drives the case list: every HTML*Element.webidl file
    // is one interface case (HTMLMediaElement is merged into audio/video
    // below; HTMLDocument is checked separately in CheckDocumentRtti).
    Files := TStringList.Create;
    try
      if FindFirst(WebDir + '\HTML*Element.webidl', faAnyFile, SR) = 0 then
      begin
        try
          repeat
            Files.Add(SR.Name);
          until FindNext(SR) <> 0;
        finally
          FindClose(SR);
        end;
      end;
      Files.Sort;
      Check(Files.Count > 50, 'webidl element files enumerated');
      for FI := 0 to Files.Count - 1 do
      begin
        Iface := ChangeFileExt(Files[FI], '');
        if SameText(Iface, 'HTMLMediaElement') then
          Continue; // merged into audio/video below
        ParsedAttrs := nil;
        ParsedMethods := nil;
        ParseWebIdlFile(WebDir + '\' + Files[FI], Iface, ParsedAttrs, ParsedMethods);
        if SameText(Iface, 'HTMLAnchorElement') or SameText(Iface, 'HTMLAreaElement') then
        begin
          Check(FileExists(WebDir + '\HTMLHyperlinkElementUtils.webidl'),
            'webidl hyperlink mixin exists');
          ParseWebIdlFile(WebDir + '\HTMLHyperlinkElementUtils.webidl',
            'HTMLHyperlinkElementUtils', ParsedAttrs, ParsedMethods);
        end;
        if SameText(Iface, 'HTMLAudioElement') or SameText(Iface, 'HTMLVideoElement') then
        begin
          Check(FileExists(WebDir + '\HTMLMediaElement.webidl'),
            'webidl media interface exists');
          ParseWebIdlFile(WebDir + '\HTMLMediaElement.webidl',
            'HTMLMediaElement', ParsedAttrs, ParsedMethods);
        end;
        CTag := TagForInterface(Iface);
        CCls := ExpectedClassName(Iface);
        El := nil;
        if CTag <> '' then
          El := Doc.CreateElement(CTag)
        else if SameText(Iface, 'HTMLElement') then
          El := Doc.CreateElement('div');
        Check(El <> nil, 'factory element for ' + Iface);
        try
          if CTag <> '' then
            Check(SameText(El.ClassName, CCls),
              'factory ' + CTag + ' -> ' + CCls + ' (got ' + El.ClassName + ')');
          RT := Ctx.GetType(El.ClassType);
          PropNames := RttiPropNames(RT);
          MethNames := RttiMethodNames(RT);
          // Every WebIDL-declared attribute must be present (absence is
          // an error — there is no staged classification).
          for var A in ParsedAttrs do
          begin
            if SameText(A, 'options') and
               (SameText(Iface, 'HTMLSelectElement') or SameText(Iface, 'HTMLDataListElement')) then
              Check(ContainsName(MethNames, 'options'),
                'rtti method ' + Iface + '.options');
            if not SameText(A, 'options') then
              Check(ContainsName(PropNames, PascalPropName(A, Iface)),
                'rtti property ' + Iface + '.' + A);
          end;
          for var Mth in ParsedMethods do
          begin
            // WebIDL slot.assign() is AssignSlotNodes in Delphi;
            // input getStep() is GetStepAsDouble (GetStep is the Step
            // property accessor).
            var ExpectedMethod := LowerCase(Mth);
            if SameText(Mth, 'assign') then
              ExpectedMethod := 'assignslotnodes'
            else if SameText(Mth, 'getstep') then
              ExpectedMethod := 'getstepasdouble';
            Check(ContainsName(MethNames, ExpectedMethod),
              'rtti method ' + Iface + '.' + Mth);
          end;
          if (CTag <> '') and not SameText(Iface, 'HTMLElement') then
            for var PN in PropNames do
            begin
              IsMapped := False;
              for var A in ParsedAttrs do
                if SameText(PascalPropName(A, Iface), PN) then
                  IsMapped := True;
              Check(IsMapped or ContainsName(InheritedPropAllowlist, PN),
                'rtti unexpected property ' + Iface + '.' + PN);
            end;
        finally
          El.Free;
        end;
      end;
      // Elements without their own WebIDL file / alias tags.
      El := Doc.CreateElement('foobar');
      Check(El.ClassName = 'TGpHTMLUnknownElement', 'factory unknown element');
      El.Free;
      El := Doc.CreateElement('my-el');
      Check(El.ClassName = 'TGpElement', 'factory hyphenated plain');
      El.Free;
      El := Doc.CreateElement('audio');
      Check(El is TGpHTMLMediaElement, 'audio is media element');
      El.Free;
    finally
      Files.Free;
    end;
  finally
    Doc.Free;
  end;
  finally
    Ctx.Free;
  end;
  Writeln('GpWebIdlConformanceTests PASS');
end.
