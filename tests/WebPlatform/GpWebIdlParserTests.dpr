{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpWebIdlParserTests;

// PLAN W0: self-tests of the test-support WebIDL reader
// (Gp.Conformance.WebIdl): one snippet per definition/member form, then a
// zero-error parse of every upstream firefox/dom/webidl file when the
// (ignored) firefox/ checkout is present; prints a SKIP line otherwise.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  System.Classes,
  Gp.Conformance.WebIdl in 'Gp.Conformance.WebIdl.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function Parse(const S: string): TGpIdlParseResult;
begin
  Result := GpParseWebIdl(S, 'snippet');
  if Length(Result.Errors) > 0 then
    Writeln('  parse error: ', Result.Errors[0]);
end;

function FindMember(const D: TGpIdlDefinition; const AName: string; out M: TGpIdlMember): Boolean;
var
  X: TGpIdlMember;
begin
  for X in D.Members do
    if X.Name = AName then
    begin
      M := X;
      Exit(True);
    end;
  Result := False;
end;

procedure TestInterfaceForms;
var
  R: TGpIdlParseResult;
  D: TGpIdlDefinition;
  M: TGpIdlMember;
  NUnnamedSpecial, I: Integer;
begin
  R := Parse(
    '/* block */ // line'#10 +
    '[Exposed=Window, Func="Foo::Bar"]'#10 +
    'interface Thing : Base {'#10 +
    '  constructor(optional DOMString s = "");'#10 +
    '  const unsigned short ONE = 1;'#10 +
    '  const double NEG = -Infinity;'#10 +
    '  [ChromeOnly] readonly attribute unsigned long long big;'#10 +
    '  attribute (DOMString or sequence<long>)? either;'#10 +
    '  static readonly attribute boolean flag;'#10 +
    '  inherit attribute DOMString inherited;'#10 +
    '  stringifier attribute DOMString href;'#10 +
    '  [Throws] Promise<sequence<(Node or DOMString)>> fetchAll([AllowShared] ArrayBufferView v, long... rest);'#10 +
    '  (Node or DOMString) pick(optional (long or DOMString) x = 0);'#10 +
    '  static Thing create();'#10 +
    '  getter Element? item(unsigned long index);'#10 +
    '  getter any (DOMString name);'#10 +
    '  setter undefined (unsigned long i, Element? e);'#10 +
    '  deleter undefined (DOMString name);'#10 +
    '  legacycaller any (any... args);'#10 +
    '  stringifier;'#10 +
    '  iterable<DOMString, long>;'#10 +
    '#ifdef MOZ_SOMETHING'#10 +
    '  undefined ifdefOnly();'#10 +
    '#endif'#10 +
    '  unrestricted double ratio(unsigned long long a);'#10 +
    '  undefined includes(DOMString s);'#10 +
    '  static AbortSignal _any(sequence<AbortSignal> signals);'#10 +
    '};');
  Check(Length(R.Errors) = 0, 'interface forms parse without errors');
  Check(Length(R.Definitions) = 1, 'one interface definition');
  D := R.Definitions[0];
  Check((D.Kind = gpIdlInterface) and (D.Name = 'Thing') and (D.Inherits = 'Base'), 'interface name/inherits');
  Check(GpIdlHasExtAttr(D.ExtAttrs, 'Exposed') and GpIdlHasExtAttr(D.ExtAttrs, 'Func'), 'interface ext attrs');
  Check(not GpIdlHasExtAttr(D.ExtAttrs, 'Fun'), 'ext attr exact name');
  Check(FindMember(D, 'ONE', M) and (M.Kind = gpIdlConst), 'const');
  Check(FindMember(D, 'NEG', M) and (M.Kind = gpIdlConst), 'const -Infinity');
  Check(FindMember(D, 'big', M) and (M.Kind = gpIdlAttribute) and M.IsReadonly and
    GpIdlIsGeckoSpecific(M.ExtAttrs), 'chrome-only readonly attribute');
  Check(FindMember(D, 'either', M) and (M.Kind = gpIdlAttribute), 'union attribute');
  Check(FindMember(D, 'flag', M) and M.IsStatic and M.IsReadonly, 'static readonly attribute');
  Check(FindMember(D, 'inherited', M) and (M.Kind = gpIdlAttribute), 'inherit attribute');
  Check(FindMember(D, 'href', M) and (M.Kind = gpIdlAttribute), 'stringifier attribute');
  Check(FindMember(D, 'fetchAll', M) and (M.Kind = gpIdlOperation), 'generic-return operation');
  Check(FindMember(D, 'pick', M) and (M.Kind = gpIdlOperation), 'union-return operation');
  Check(FindMember(D, 'create', M) and M.IsStatic, 'static operation');
  Check(FindMember(D, 'item', M) and M.IsSpecial and (M.Kind = gpIdlOperation), 'named getter');
  Check(FindMember(D, 'ifdefOnly', M), '#ifdef branch member kept');
  Check(FindMember(D, 'ratio', M), 'unrestricted double return');
  Check(FindMember(D, 'includes', M) and (M.Kind = gpIdlOperation), 'keyword-named operation');
  Check(FindMember(D, 'any', M) and M.IsStatic, 'escaped identifier _any -> any');
  NUnnamedSpecial := 0;
  for I := 0 to High(D.Members) do
    if (D.Members[I].Kind = gpIdlOperation) and (D.Members[I].Name = '') then
    begin
      Check(D.Members[I].IsSpecial, 'unnamed operation is special');
      Inc(NUnnamedSpecial);
    end;
  Check(NUnnamedSpecial = 4, 'four unnamed special operations');
  Check(D.Members[0].Kind = gpIdlConstructor, 'constructor');
  Check(Length(D.Members) = 22, 'member count ' + IntToStr(Length(D.Members)));
end;

procedure TestOtherDefinitions;
var
  R: TGpIdlParseResult;
  M: TGpIdlMember;
  K: TGpIdlDefKind;
  Seen: set of TGpIdlDefKind;
  D: TGpIdlDefinition;
begin
  R := Parse(
    'interface mixin Mix { readonly attribute long m; undefined op(); };'#10 +
    'Thing includes Mix;'#10 +
    'partial interface Thing { attribute long extra; };'#10 +
    'callback interface Listener { undefined handleEvent(Event e); };'#10 +
    'callback Cb = undefined (long a, optional any b);'#10 +
    '[Exposed=Window] namespace NS { long f(); readonly attribute long g; };'#10 +
    'dictionary Opts : BaseOpts { required long a; DOMString b = "x"; sequence<long> c = []; record<DOMString, long> d = {}; };'#10 +
    'partial dictionary Opts { boolean e = false; };'#10 +
    'enum Mode { "a", "b-c", "" };'#10 +
    'typedef (long or DOMString) Either;'#10 +
    'typedef unsigned long long Big;'#10 +
    'interface Coll { maplike<DOMString, long>; };'#10 +
    'interface Coll2 { readonly setlike<long>; };'#10 +
    'interface Coll3 { async iterable<long>; };');
  Check(Length(R.Errors) = 0, 'other definitions parse without errors');
  Seen := [];
  for D in R.Definitions do
    Include(Seen, D.Kind);
  for K := Low(TGpIdlDefKind) to High(TGpIdlDefKind) do
    Check(K in Seen, 'definition kind ' + IntToStr(Ord(K)) + ' seen');
  Check((R.Definitions[0].Kind = gpIdlMixin) and (Length(R.Definitions[0].Members) = 2), 'mixin');
  Check((R.Definitions[1].Kind = gpIdlIncludes) and (R.Definitions[1].Name = 'Thing') and
    (R.Definitions[1].Inherits = 'Mix'), 'includes');
  Check(R.Definitions[2].IsPartial and (R.Definitions[2].Name = 'Thing'), 'partial interface');
  Check(R.Definitions[3].Kind = gpIdlCallbackInterface, 'callback interface');
  Check((R.Definitions[4].Kind = gpIdlCallback) and (R.Definitions[4].Name = 'Cb'), 'callback');
  Check((R.Definitions[5].Kind = gpIdlNamespace) and (Length(R.Definitions[5].Members) = 2), 'namespace');
  D := R.Definitions[6];
  Check((D.Kind = gpIdlDictionary) and (D.Inherits = 'BaseOpts') and (Length(D.Members) = 4), 'dictionary');
  Check(FindMember(D, 'a', M) and M.IsRequired and (M.Kind = gpIdlField), 'required field');
  Check(FindMember(D, 'd', M), 'record-typed field');
  Check(R.Definitions[7].IsPartial and (R.Definitions[7].Kind = gpIdlDictionary), 'partial dictionary');
  D := R.Definitions[8];
  Check((D.Kind = gpIdlEnum) and (Length(D.Members) = 3) and (D.Members[1].Name = 'b-c') and
    (D.Members[2].Name = ''), 'enum values');
  Check((R.Definitions[9].Kind = gpIdlTypedef) and (R.Definitions[9].Name = 'Either'), 'union typedef');
  Check(R.Definitions[10].Name = 'Big', 'typedef unsigned long long');
  Check(R.Definitions[11].Members[0].Kind = gpIdlMaplike, 'maplike');
  Check(R.Definitions[12].Members[0].Kind = gpIdlSetlike, 'readonly setlike');
  Check(R.Definitions[13].Members[0].Kind = gpIdlAsyncIterable, 'async iterable');
end;

procedure TestErrorsAndGeckoRules;
var
  R: TGpIdlParseResult;
begin
  R := GpParseWebIdl('interface Broken { attribute ; };', 'bad');
  Check(Length(R.Errors) > 0, 'missing attribute name is an error');
  R := GpParseWebIdl('interface X { undefined f( ; };', 'bad');
  Check(Length(R.Errors) > 0, 'unbalanced operation is an error');
  R := GpParseWebIdl('frobnicate Y;', 'bad');
  Check(Length(R.Errors) > 0, 'unknown top-level form is an error');
  Check(GpIdlIsGeckoSpecific(['ChromeOnly']), 'ChromeOnly gecko-specific');
  Check(GpIdlIsGeckoSpecific(['Func="IsChromeOrUAWidget"']), 'chrome Func gecko-specific');
  Check(GpIdlIsGeckoSpecific(['Pref="media.useAudioChannelService.testing"']), 'test Pref gecko-specific');
  Check(not GpIdlIsGeckoSpecific(['Pref="dom.editcontext.enabled"']), 'feature Pref is web-exposed');
  Check(not GpIdlIsGeckoSpecific(['Func="IsNotUAWidget"']), 'IsNotUAWidget is web-exposed');
  Check(not GpIdlIsGeckoSpecific(['Throws', 'CEReactions']), 'plain ext attrs web-exposed');
  var M := Default(TGpIdlMember);
  M.Name := 'mozMatchesSelector';
  Check(GpIdlIsGeckoSpecificMember(M), 'moz-prefixed member gecko-specific');
  M.Name := 'MozFoo';
  Check(GpIdlIsGeckoSpecificMember(M), 'Moz-prefixed member gecko-specific');
  M.Name := 'onmozfullscreenchange';
  Check(GpIdlIsGeckoSpecificMember(M), 'onmoz-prefixed handler gecko-specific');
  M.Name := 'onwebkitanimationend';
  Check(not GpIdlIsGeckoSpecificMember(M), 'onwebkit legacy alias stays required');
  M.Name := 'webkitMatchesSelector';
  Check(not GpIdlIsGeckoSpecificMember(M), 'webkit alias stays required');
  M.Name := 'modulo';
  M.ExtAttrs := ['ChromeOnly'];
  Check(GpIdlIsGeckoSpecificMember(M), 'member rule includes ext attr rule');
end;

function LocateUpstream: string;
var
  C: string;
begin
  for C in ['..\..\firefox\dom\webidl', 'firefox\dom\webidl', '..\firefox\dom\webidl'] do
    if FileExists(C + '\Node.webidl') then
      Exit(C);
  Result := '';
end;

procedure CheckUpstreamMember(const ADir, AFile, ADef, AMember: string; AKind: TGpIdlMemberKind);
var
  R: TGpIdlParseResult;
  D: TGpIdlDefinition;
  M: TGpIdlMember;
begin
  R := GpParseWebIdlFile(ADir + '\' + AFile + '.webidl');
  for D in R.Definitions do
    if D.Name = ADef then
      for M in D.Members do
        if (M.Kind = AKind) and ((AMember = '') or (M.Name = AMember)) then
          Exit;
  Check(False, 'upstream ' + ADef + '.' + AMember + ' found');
end;

procedure TestUpstreamCorpus;
var
  Dir: string;
  SR: TSearchRec;
  R: TGpIdlParseResult;
  NFiles, NDefs, NMembers, NErr: Integer;
  D: TGpIdlDefinition;
begin
  Dir := LocateUpstream;
  if Dir = '' then
  begin
    Writeln('SKIP upstream corpus parse (firefox/dom/webidl not present)');
    Exit;
  end;
  NFiles := 0;
  NDefs := 0;
  NMembers := 0;
  NErr := 0;
  if FindFirst(Dir + '\*.webidl', faAnyFile, SR) = 0 then
    try
      repeat
        R := GpParseWebIdlFile(Dir + '\' + SR.Name);
        Inc(NFiles);
        Inc(NDefs, Length(R.Definitions));
        for D in R.Definitions do
          Inc(NMembers, Length(D.Members));
        if Length(R.Errors) > 0 then
        begin
          if NErr < 20 then
            Writeln('  ', R.Errors[0]);
          Inc(NErr);
        end;
        if Length(R.Definitions) = 0 then
        begin
          Writeln('  no definitions in ', SR.Name);
          Inc(NErr);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  Writeln(Format('upstream corpus: %d files, %d definitions, %d members, %d files with errors',
    [NFiles, NDefs, NMembers, NErr]));
  Check(NFiles > 800, 'upstream corpus enumerated');
  Check(NErr = 0, 'every upstream file parses without errors');
  // Spot checks against known spec members (guards against silent misparse).
  CheckUpstreamMember(Dir, 'Node', 'Node', 'appendChild', gpIdlOperation);
  CheckUpstreamMember(Dir, 'Node', 'Node', 'ELEMENT_NODE', gpIdlConst);
  CheckUpstreamMember(Dir, 'Node', 'Node', 'textContent', gpIdlAttribute);
  CheckUpstreamMember(Dir, 'Element', 'Element', 'getAttribute', gpIdlOperation);
  CheckUpstreamMember(Dir, 'Element', 'Element', 'classList', gpIdlAttribute);
  CheckUpstreamMember(Dir, 'AnimationFrameProvider', 'AnimationFrameProvider',
    'requestAnimationFrame', gpIdlOperation);
  CheckUpstreamMember(Dir, 'Window', 'Window', 'getComputedStyle', gpIdlOperation);
  CheckUpstreamMember(Dir, 'Document', 'Document', 'createElement', gpIdlOperation);
  CheckUpstreamMember(Dir, 'EventTarget', 'EventTarget', 'addEventListener', gpIdlOperation);
  CheckUpstreamMember(Dir, 'URL', 'URL', 'canParse', gpIdlOperation);
  CheckUpstreamMember(Dir, 'ParentNode', 'ParentNode', 'querySelector', gpIdlOperation);
  CheckUpstreamMember(Dir, 'Headers', 'Headers', '', gpIdlIterable);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestInterfaceForms;
  TestOtherDefinitions;
  TestErrorsAndGeckoRules;
  TestUpstreamCorpus;
  Writeln('GpWebIdlParserTests PASS');
end.
