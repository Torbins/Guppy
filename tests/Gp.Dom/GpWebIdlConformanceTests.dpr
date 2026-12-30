{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpWebIdlConformanceTests;

// PLAN 26.e/f + W0: manifest-driven WebIDL presence conformance.
// webidl/COVERAGE.md is the manifest (format and rules documented there):
// it must classify every upstream firefox/dom/webidl file exactly once
// (checked when the ignored firefox/ checkout exists) and its Imported list
// must equal the .webidl files in webidl/. Every imported file is parsed
// with Gp.Conformance.WebIdl; for every interface defined there the Delphi
// type (TGp + name, or the manifest Type map) must exist and expose, via
// System.RTTI, every web-exposed attribute and named operation declared on
// the interface, its partials and its imported includes-mixins. HTML
// element interfaces additionally check the tag factory class and that no
// unexpected reflected property exists (reverse check against the
// unfiltered attribute list of the interface and its ancestors).
// Test-side exceptions only: tag derivation (TagForInterface), member name
// mapping (PascalPropName/ExpectedMethodName), the inherited-property
// allowlist, and the TGpDocument special case (its members are not
// declared in HTMLDocument.webidl).

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  System.RTTI,
  System.Generics.Collections,
  Gp.Conformance.WebIdl in '..\WebPlatform\Gp.Conformance.WebIdl.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Window in '..\..\src\Gp.Web\Gp.Window.pas';

var
  SoftFailures: Integer = 0;

procedure SoftCheck(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Inc(SoftFailures);
  end;
end;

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

procedure AddNameUnique(var AList: TArray<string>; const AName: string);
begin
  if ContainsName(AList, AName) then
    Exit;
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AName;
end;

function TagForInterface(const AIface: string): string;
var
  S: string;
begin
  // Representative factory tag per HTML element interface; default
  // derivation strips the HTML/Element wrappers and lowercases.
  // '' = no direct tag (not an element interface, or abstract).
  if not (AIface.StartsWith('HTML') and AIface.EndsWith('Element')) then
    Exit('');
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
  else if SameText(AIface, 'HTMLElement') or SameText(AIface, 'HTMLMediaElement') then
    Exit('');
  S := Copy(AIface, 5, Length(AIface) - 4 - 7);
  Result := LowerCase(S);
end;

function PascalPropName(const AWebIdlName, AIface: string): string;
begin
  // WebIDL attribute name -> expected Delphi property name (lowercase).
  if SameText(AWebIdlName, 'for') then
    Result := 'htmlfor'
  else if SameText(AWebIdlName, 'http-equiv') then
    Result := 'httpequiv'
  else if SameText(AWebIdlName, 'accept-charset') then
    Result := 'acceptcharset'
  else if SameText(AIface, 'HTMLSlotElement') and SameText(AWebIdlName, 'name') then
    Result := 'slotname'
  // Element.className: `ClassName` would hide TObject.ClassName (25.h).
  else if SameText(AIface, 'Element') and SameText(AWebIdlName, 'className') then
    Result := 'classnameattr'
  else if SameText(AIface, 'HTMLBRElement') and SameText(AWebIdlName, 'clear') then
    Result := 'clear_'
  // `type` is a reserved word; the mutation record field is MutationType.
  else if SameText(AIface, 'MutationRecord') and SameText(AWebIdlName, 'type') then
    Result := 'mutationtype'
  // W4: CSSOM `type` attributes are reserved-word properties too.
  else if SameText(AIface, 'CSSRule') and SameText(AWebIdlName, 'type') then
    Result := 'ruletype'
  else if SameText(AIface, 'StyleSheet') and SameText(AWebIdlName, 'type') then
    Result := 'sheettype'
  else if SameText(AIface, 'CSSPseudoElement') and SameText(AWebIdlName, 'type') then
    Result := 'pseudotype'
  // W5: `unit` is a Delphi reserved word.
  else if SameText(AIface, 'CSSUnitValue') and SameText(AWebIdlName, 'unit') then
    Result := 'unit_'
  // ScreenOrientation.type: `type` is a Delphi reserved word.
  else if SameText(AIface, 'ScreenOrientation') and SameText(AWebIdlName, 'type') then
    Result := 'type_'
  // W7: MimeType.type and NavigationTransition.to are reserved words too.
  else if SameText(AIface, 'MimeType') and SameText(AWebIdlName, 'type') then
    Result := 'type_'
  else if SameText(AIface, 'NavigationTransition') and SameText(AWebIdlName, 'to') then
    Result := 'to_'
  else
    Result := LowerCase(AWebIdlName);
end;

function ExpectedMethodName(const AWebIdlName, AIface: string): string;
begin
  // WebIDL slot.assign() is AssignSlotNodes in Delphi; input getStep() is
  // GetStepAsDouble (GetStep is the Step property accessor). Location's
  // assign() keeps its own Delphi name.
  // Delphi reserved words: div→idiv, set→setvalue, to→tounit, type→type_.
  if SameText(AIface, 'Location') and SameText(AWebIdlName, 'assign') then
    Result := 'assign'
  else if SameText(AWebIdlName, 'assign') then
    Result := 'assignslotnodes'
  else if SameText(AWebIdlName, 'getstep') then
    Result := 'getstepasdouble'
  else if SameText(AWebIdlName, 'div') then
    Result := 'idiv'
  else if SameText(AWebIdlName, 'set') then
    Result := 'setvalue'
  else if SameText(AWebIdlName, 'to') then
    Result := 'tounit'
  else if SameText(AWebIdlName, 'type') then
    Result := 'type_'
  else
    Result := LowerCase(AWebIdlName);
end;

function RttiPropNames(AType: TRttiType): TArray<string>;
var
  P: TRttiProperty;
begin
  Result := nil;
  for P in AType.GetProperties do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := LowerCase(P.Name);
  end;
  // Record types (e.g. TGpMutationRecord) expose WebIDL attributes as fields.
  if AType is TRttiRecordType then
    for var Fld in AType.GetFields do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := LowerCase(Fld.Name);
    end;
end;

function RttiMethodNames(AType: TRttiType): TArray<string>;
var
  M: TRttiMethod;
begin
  Result := nil;
  for M in AType.GetMethods do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := LowerCase(M.Name);
  end;
end;

const
  // Properties inherited from TGpNode/TGpElement/TObject that RTTI reports
  // on every element class (allowed extras in the reverse check).
  InheritedPropAllowlist: array[0..74] of string = (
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
    'classlist', 'dataset',
    // element-state model (31.a): UA/input state, not WebIDL members
    'hovered', 'active', 'focused', 'focusvisible', 'visited',
    // W5: computedStyleMap/attributeStyleMap on TGpElement, inherited by
    // all HTML elements but not in per-interface WebIDL.
    'computedstylemap', 'attributestylemap');

procedure CheckDocumentRtti(ACtx: TRttiContext);
var
  DocProps, Needed: TArray<string>;
  I: Integer;
begin
  // TGpDocument reflected members come from the HTML/DOM specs, not from
  // Firefox HTMLDocument.webidl (which declares only a named getter).
  DocProps := RttiPropNames(ACtx.GetType(TGpDocument));
  Needed := ['title', 'head', 'body', 'documentelement', 'readystate', 'url', 'baseuri'];
  for I := 0 to High(Needed) do
    Check(ContainsName(DocProps, Needed[I]), 'TGpDocument RTTI property ' + Needed[I]);
end;

function LocateDir(const ARel, AProbe: string): string;
var
  C: string;
begin
  for C in ['..\..\' + ARel, ARel, '..\' + ARel,
    ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + '\..\..\' + ARel] do
    if FileExists(C + '\' + AProbe) then
      Exit(C);
  Result := '';
end;

function ListWebIdlNames(const ADir: string): TArray<string>;
var
  SR: TSearchRec;
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    if FindFirst(ADir + '\*.webidl', faAnyFile, SR) = 0 then
      try
        repeat
          SL.Add(ChangeFileExt(SR.Name, ''));
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    SL.Sort;
    Result := SL.ToStringArray;
  finally
    SL.Free;
  end;
end;

var
  Manifest: TGpIdlManifest;
  Defs: TArray<TGpIdlDefinition>;

procedure CheckManifest(const AWebDir: string);
var
  Present, Imported, Upstream: TArray<string>;
  N, UpDir: string;
begin
  Manifest := GpLoadWebIdlManifest(AWebDir + '\COVERAGE.md');
  for N in Manifest.Errors do
    Writeln('  manifest: ', N);
  Check(Length(Manifest.Errors) = 0, 'manifest COVERAGE.md well-formed');
  Present := ListWebIdlNames(AWebDir);
  Imported := Manifest.NamesInGroup('imported');
  for N in Present do
    Check(ContainsName(Imported, N), 'manifest lists imported file ' + N);
  for N in Imported do
    Check(ContainsName(Present, N), 'imported manifest name has a file in webidl/: ' + N);
  UpDir := LocateDir('firefox\dom\webidl', 'Node.webidl');
  if UpDir = '' then
  begin
    Writeln('SKIP upstream manifest completeness (firefox/dom/webidl not present)');
    Exit;
  end;
  Upstream := ListWebIdlNames(UpDir);
  for N in Upstream do
    Check(Manifest.GroupOf(N) <> '', 'upstream file classified in manifest: ' + N);
  for var E in Manifest.Entries do
    Check(ContainsName(Upstream, E.Name), 'manifest name has an upstream file: ' + E.Name);
  Writeln(Format('manifest: %d upstream files, %d classified, %d imported',
    [Length(Upstream), Length(Manifest.Entries), Length(Imported)]));
end;

procedure ParseImported(const AWebDir: string);
var
  N, E: string;
  R: TGpIdlParseResult;
  D: TGpIdlDefinition;
begin
  Defs := nil;
  for N in Manifest.NamesInGroup('imported') do
  begin
    R := GpParseWebIdlFile(AWebDir + '\' + N + '.webidl');
    for E in R.Errors do
      Writeln('  ', E);
    Check(Length(R.Errors) = 0, 'imported file parses: ' + N);
    for D in R.Definitions do
    begin
      SetLength(Defs, Length(Defs) + 1);
      Defs[High(Defs)] := D;
    end;
  end;
end;

function IsMixinDefined(const AName: string): Boolean;
var
  D: TGpIdlDefinition;
begin
  for D in Defs do
    if (D.Kind = gpIdlMixin) and (D.Name = AName) then
      Exit(True);
  Result := False;
end;

function ParentOf(const AIface: string): string;
var
  D: TGpIdlDefinition;
begin
  for D in Defs do
    if (D.Kind = gpIdlInterface) and (D.Name = AIface) and not D.IsPartial then
      Exit(D.Inherits);
  Result := '';
end;

// Attributes/named operations of AIface: own + partial + imported mixins.
// AFiltered skips Gecko-specific members. Unresolved includes go to AStaged.
procedure CollectMembers(const AIface: string; AFiltered: Boolean;
  var AAttrs, AOps, AStaged: TArray<string>);
var
  D: TGpIdlDefinition;
  Sources: TArray<string>;
  M: TGpIdlMember;
  S: string;
begin
  Sources := [AIface];
  for D in Defs do
    if (D.Kind = gpIdlIncludes) and (D.Name = AIface) then
    begin
      if IsMixinDefined(D.Inherits) then
        AddNameUnique(Sources, D.Inherits)
      else
        AddNameUnique(AStaged, AIface + ' includes ' + D.Inherits);
    end;
  for S in Sources do
    for D in Defs do
      if (D.Name = S) and (D.Kind in [gpIdlInterface, gpIdlMixin]) then
      begin
        if AFiltered and GpIdlIsGeckoSpecific(D.ExtAttrs) then
          Continue;
        for M in D.Members do
        begin
          if AFiltered and GpIdlIsGeckoSpecificMember(M) then
            Continue;
          if M.Kind = gpIdlAttribute then
            AddNameUnique(AAttrs, M.Name)
          else if (M.Kind = gpIdlOperation) and (M.Name <> '') then
            AddNameUnique(AOps, M.Name);
        end;
      end;
end;

const
  LinkedForRtti: array[0..129] of TClass = (TGpDOMException, TGpQuotaExceededError, TGpStaticRange,
    TGpCaretPosition, TGpCustomElementRegistry, TGpElementInternals, TGpCustomStateSet,
    TGpFragmentDirective, TGpDOMParser, TGpXMLSerializer,
    TGpAbortController, TGpInputEvent, TGpPageTransitionEvent, TGpPointerEvent, TGpProgressEvent,
    TGpWheelEvent, TGpAnimationEvent, TGpBeforeUnloadEvent, TGpCloseEvent, TGpCommandEvent,
    TGpCompositionEvent, TGpContentVisibilityAutoStateChangeEvent, TGpDragEvent, TGpErrorEvent,
    TGpFormDataEvent, TGpHashChangeEvent, TGpKeyEvent, TGpMessageEvent, TGpPageRevealEvent,
    TGpPageSwapEvent, TGpPopStateEvent, TGpPromiseRejectionEvent, TGpStorageEvent, TGpTextEvent,
    TGpToggleEvent, TGpTouch, TGpTouchEvent, TGpTouchList, TGpTrackEvent, TGpTransitionEvent,
    TGpCssomRuleList, TGpCSSPseudoElement, TGpCssMediaQueryList, TGpMediaQueryListEvent,
    TGpCssFontFace, TGpCssFontFaceSet, TGpCssFontFaceSetIterator,
    TGpCssFontFaceSetLoadEvent, TGpMediaList, TGpCssGlobal,
    TGpCSSStyleValue, TGpCSSNumericValue, TGpCSSUnitValue, TGpCSSMathValue,
    TGpCSSMathSum, TGpCSSMathProduct, TGpCSSMathNegate, TGpCSSMathInvert,
    TGpCSSMathMin, TGpCSSMathMax, TGpCSSMathClamp,
    TGpCSSColorValue, TGpCSSColor, TGpCSSRGB, TGpCSSHSL, TGpCSSHWB,
    TGpCSSLab, TGpCSSLCH, TGpCSSOKLab, TGpCSSOKLCH,
    TGpCSSKeywordValue, TGpCSSImageValue, TGpCSSUnparsedValue, TGpCSSVariableReferenceValue,
    TGpCSSTransformComponent, TGpCSSTransformValue, TGpCSSMatrixComponent,
    TGpCSSTranslate, TGpCSSRotate, TGpCSSScale, TGpCSSSkew, TGpCSSSkewX,
    TGpCSSSkewY, TGpCSSPerspective,
    TGpCSSNumericArray,
    TGpStylePropertyMapReadOnly, TGpStylePropertyMap,
    TGpDOMRectReadOnly, TGpDOMRect, TGpDOMRectList,
    TGpDOMPointReadOnly, TGpDOMPoint,
    TGpDOMMatrixReadOnly, TGpDOMMatrix,
    TGpDOMQuad,
    TGpScreen, TGpScreenOrientation, TGpVisualViewport,
    TGpResizeObserver, TGpIntersectionObserver, TGpBarProp,
    TGpResizeObserverEntry, TGpResizeObserverSize,
    TGpWindow, TGpWindowProxy, TGpLocation, TGpHistory, TGpNavigator,
    TGpStorage, TGpExternal, TGpUserActivation, TGpIdleDeadline, TGpCloseWatcher,
    TGpMimeType, TGpMimeTypeArray, TGpPlugin, TGpPluginArray,
    TGpNavigation, TGpNavigationHistoryEntry, TGpNavigationActivation,
    TGpNavigationTransition, TGpNavigationDestination,
    TGpNavigationCurrentEntryChangeEvent, TGpNavigationPrecommitController,
    TGpNavigateEvent, TGpScheduler, TGpTaskController, TGpTaskSignal,
    TGpTaskPriorityChangeEvent, TGpPromiseNativeHandler);

var
  TypeIndex: TDictionary<string, TRttiType>;
  NChecked, NMembers, NNotRtti: Integer;
  NUnmapped: Integer;
  AllStaged: TArray<string>;

procedure BuildTypeIndex(ACtx: TRttiContext);
var
  T: TRttiType;
begin
  // Value classes that no other code of this program references would be
  // dropped by the linker and so be invisible to RTTI; reference them.
  for var C in LinkedForRtti do
    if C = nil then
      Exit;
  for T in ACtx.GetTypes do
    if ((T is TRttiInstanceType) or (T is TRttiRecordType)) and T.Name.StartsWith('TGp') and
      not TypeIndex.ContainsKey(LowerCase(T.Name)) then
      TypeIndex.Add(LowerCase(T.Name), T);
end;

procedure CheckInterface(const AIface: string; ADoc: TGpDocument);
var
  Attrs, Ops, AllAttrs, AllOps, Dummy: TArray<string>;
  TypeName, Tag, Anc, A, PN: string;
  RT: TRttiType;
  PropNames, MethNames: TArray<string>;
  El: TGpElement;
begin
  Attrs := nil;
  Ops := nil;
  CollectMembers(AIface, True, Attrs, Ops, AllStaged);
  TypeName := Manifest.DelphiTypeFor(AIface);
  if TypeName = '-' then
  begin
    // Manifest says: intentionally no Delphi type (reason in COVERAGE.md).
    Inc(NUnmapped);
    Exit;
  end;
  if not TypeIndex.TryGetValue(LowerCase(TypeName), RT) then
  begin
    SoftCheck(False, 'Delphi type ' + TypeName + ' exists for interface ' + AIface +
      ' (' + IntToStr(Length(Attrs) + Length(Ops)) + ' members)');
    Exit;
  end;
  PropNames := RttiPropNames(RT);
  MethNames := RttiMethodNames(RT);
  for A in Attrs do
  begin
    // select/datalist `options` is the Options() function in Delphi.
    if SameText(A, 'options') and
      (SameText(AIface, 'HTMLSelectElement') or SameText(AIface, 'HTMLDataListElement')) then
      SoftCheck(ContainsName(MethNames, 'options'), 'rtti method ' + AIface + '.options')
    else
      SoftCheck(ContainsName(PropNames, PascalPropName(A, AIface)), 'rtti property ' + AIface + '.' + A);
  end;
  for A in Ops do
    SoftCheck(ContainsName(MethNames, ExpectedMethodName(A, AIface)), 'rtti method ' + AIface + '.' + A);
  Inc(NChecked);
  Inc(NMembers, Length(Attrs) + Length(Ops));

  Tag := TagForInterface(AIface);
  if Tag = '' then
    Exit;
  El := ADoc.CreateElement(Tag);
  try
    Check(SameText(El.ClassName, RT.Name),
      'factory ' + Tag + ' -> ' + RT.Name + ' (got ' + El.ClassName + ')');
  finally
    El.Free;
  end;
  // Reverse check: every RTTI property is declared (unfiltered) on the
  // interface or an ancestor interface, or is an allowlisted inherited one.
  AllAttrs := nil;
  AllOps := nil;
  Dummy := nil;
  Anc := AIface;
  while Anc <> '' do
  begin
    CollectMembers(Anc, False, AllAttrs, AllOps, Dummy);
    Anc := ParentOf(Anc);
  end;
  for PN in PropNames do
  begin
    var IsMapped := ContainsName(InheritedPropAllowlist, PN);
    for A in AllAttrs do
      if SameText(PascalPropName(A, AIface), PN) then
        IsMapped := True;
    SoftCheck(IsMapped, 'rtti unexpected property ' + AIface + '.' + PN);
  end;
end;

procedure CheckAllInterfaces(ADoc: TGpDocument);
var
  D: TGpIdlDefinition;
  Done: TArray<string>;
  M: TGpIdlMember;
  NOther: Integer;
  S: string;
begin
  Done := nil;
  NOther := 0;
  NNotRtti := 0;
  for D in Defs do
  begin
    case D.Kind of
      gpIdlInterface:
        begin
          for M in D.Members do
            if M.Kind in [gpIdlConst, gpIdlConstructor, gpIdlIterable,
              gpIdlAsyncIterable, gpIdlMaplike, gpIdlSetlike, gpIdlStringifier] then
              Inc(NNotRtti);
          if ContainsName(Done, D.Name) then
            Continue;
          AddNameUnique(Done, D.Name);
          if GpIdlIsGeckoSpecific(D.ExtAttrs) then
            Continue;
          CheckInterface(D.Name, ADoc);
        end;
      gpIdlMixin, gpIdlIncludes:
        ;
    else
      // dictionaries/enums/callbacks/typedefs/namespaces: checked once mapped
      if Manifest.DelphiTypeFor(D.Name) <> 'TGp' + D.Name then
        Check(TypeIndex.ContainsKey(LowerCase(Manifest.DelphiTypeFor(D.Name))),
          'mapped Delphi type for ' + D.Name)
      else
        Inc(NOther);
    end;
  end;
  Writeln(Format('interfaces checked: %d, required members: %d, ' +
    'not RTTI-checkable declarations: %d, unmapped dictionaries/enums/callbacks/typedefs: %d',
    [NChecked, NMembers, NNotRtti, NOther]));
  Writeln(Format('interfaces intentionally without a Delphi type (Type map "-"): %d', [NUnmapped]));
  Writeln(Format('staged includes (mixin file not imported): %d', [Length(AllStaged)]));
  for S in AllStaged do
    Writeln('  staged: ', S);
end;

var
  WebDir: string;
  Doc: TGpDocument;
  Ctx: TRttiContext;
  El: TGpElement;

begin
  ReportMemoryLeaksOnShutdown := True;
  WebDir := LocateDir('webidl', 'COVERAGE.md');
  Check(WebDir <> '', 'locate webidl dir');
  CheckManifest(WebDir);
  ParseImported(WebDir);
  Ctx := TRttiContext.Create;
  TypeIndex := TDictionary<string, TRttiType>.Create;
  try
    BuildTypeIndex(Ctx);
    CheckDocumentRtti(Ctx);
    Doc := TGpDocument.Create;
    try
      CheckAllInterfaces(Doc);
      Check(NChecked > 60, 'imported interfaces enumerated');
      Check(SoftFailures = 0, IntToStr(SoftFailures) + ' WebIDL member presence failures');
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
      Doc.Free;
    end;
  finally
    TypeIndex.Free;
    Ctx.Free;
  end;
  Writeln('GpWebIdlConformanceTests PASS');
end.
