{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomAttrTests;

// ADR-0007 (supersedes ADR-0005): TGpAttr is a DOM Attr node class.
// Shape, valueless vs empty, live objects, value setter write-through with
// mutation records, Attr node API (get/set/removeAttributeNode, NS forms,
// createAttribute), ownership (element-owned, retained when exposed,
// caller-owned when new), clone, getAttributeNames/hasAttributes/
// toggleAttribute, Attr never a child. Leak check via FastMM report.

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
  for var A in Items do
    if SameText(A.Name, AName) then
      Exit(A);
  Result := nil;
end;

procedure TestShapeAndLiveness;
var
  Doc: TGpDocument;
  E: TGpElement;
  A: TGpAttr;
  S: string;
begin
  Doc := TGpDocument.Create;
  try
    E := Doc.CreateElement('div');
    Doc.AppendChild(E);
    E.SetAttribute('data-x', '1');
    Check(E.HasAttribute('data-x') and E.GetAttribute('data-x', S) and (S = '1'), 'GetAttribute');
    Check(E.GetAttributeOrDefault('missing', 'd') = 'd', 'GetAttributeOrDefault absent');

    A := FindAttr(E.Attributes, 'data-x');
    Check(A <> nil, 'Attributes returns Attr');
    Check(A.Kind = gpNodeAttribute, 'node kind attribute');
    Check((A.Name = 'data-x') and (A.LocalName = 'data-x') and (A.NamespaceURI = '') and
      (A.Prefix = ''), 'Attr names');
    Check((A.Value = '1') and A.HasValue and A.Specified, 'Attr value/specified');
    Check(A.OwnerElement = E, 'ownerElement');
    Check(A.OwnerDocument = Doc, 'ownerDocument follows element');
    Check(A.TextContent = '1', 'Attr textContent');
    Check(A.Parent = nil, 'Attr has no parent');

    // live: element change visible through the Attr, and the reverse
    E.SetAttribute('data-x', '2');
    Check(A.Value = '2', 'Attr object live');
    A.Value := '3';
    Check(E.GetAttributeOrDefault('data-x', '') = '3', 'Attr.Value writes element');
    A.TextContent := '4';
    Check(E.GetAttributeOrDefault('data-x', '') = '4', 'Attr.TextContent writes element');

    // Attr never becomes a child, and has no children
    Check(E.AppendChild(A) = nil, 'append Attr as child refused');
    var T := Doc.CreateTextNode('t');
    Check(A.AppendChild(T) = nil, 'append into Attr refused');
    T.Free; // refused node stays caller-owned
    Check(E.ChildCount = 0, 'no child added');
  finally
    Doc.Free;
  end;
end;

procedure TestValueless;
var
  Doc: TGpDocument;
  E: TGpElement;
  Attrs: TArray<TGpAttr>;
begin
  Doc := TGpDocument.Parse('<body><p disabled data-empty="" data-full="x"></p></body>');
  try
    E := Doc.QuerySelector('p');
    Attrs := E.Attributes;
    Check(FindAttr(Attrs, 'disabled') <> nil, 'valueless attr listed');
    Check(not FindAttr(Attrs, 'disabled').HasValue, 'valueless attr HasValue=false');
    Check(FindAttr(Attrs, 'disabled').Value = '', 'valueless attr Value empty');
    Check(FindAttr(Attrs, 'data-empty').HasValue, 'explicit empty attr HasValue=true');
    Check(FindAttr(Attrs, 'data-full').Value = 'x', 'valued attr value');
    Check(Pos('disabled=""', E.OuterHTML) > 0, 'valueless serializes as empty value');
  finally
    Doc.Free;
  end;
end;

procedure NoopCb(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);
begin
end;

procedure TestNodeApi;
var
  Doc: TGpDocument;
  E, F: TGpElement;
  A, Old, Got: TGpAttr;
  Obs: TGpMutationObserver;
  Init: TGpMutationObserverInit;
  Recs: TGpMutationRecords;
begin
  Doc := TGpDocument.Create;
  try
    E := Doc.CreateElement('div');
    F := Doc.CreateElement('span');
    Doc.AppendChild(E);
    E.AppendChild(F);

    // createAttribute: lowercased, caller-owned until attached
    A := Doc.CreateAttribute('Title');
    Check((A.Name = 'title') and (A.OwnerElement = nil) and (A.OwnerDocument = Doc), 'createAttribute');
    A.Value := 'hello'; // detached: no element effect
    Check(E.SetAttributeNode(A) = nil, 'setAttributeNode new returns nil');
    Check((A.OwnerElement = E) and (E.Title = 'hello'), 'setAttributeNode attaches');
    Check(E.SetAttributeNode(A) = A, 'setAttributeNode same Attr returns it');
    Check(F.SetAttributeNode(A) = nil, 'InUseAttributeError staged as nil');
    Check(not F.HasAttribute('title'), 'in-use Attr not moved');

    // replace: old Attr returned detached, still valid (retained by E)
    Got := Doc.CreateAttribute('title');
    Got.Value := 'world';
    Old := E.SetAttributeNode(Got);
    Check(Old = A, 'setAttributeNode returns replaced Attr');
    Check((Old.OwnerElement = nil) and (Old.Value = 'hello'), 'replaced Attr detached, value kept');
    Check(E.Title = 'world', 'replacement value visible');
    // a retained detached Attr can move to another element
    Check(F.SetAttributeNode(Old) = nil, 'retained Attr attaches elsewhere');
    Check((Old.OwnerElement = F) and (F.Title = 'hello'), 'moved Attr owned by new element');

    // removeAttributeNode
    Check(E.RemoveAttributeNode(Old) = nil, 'removeAttributeNode foreign Attr nil');
    Check(F.RemoveAttributeNode(Old) = Old, 'removeAttributeNode returns Attr');
    Check((Old.OwnerElement = nil) and not F.HasAttribute('title'), 'removed Attr detached');

    // NS forms
    A := Doc.CreateAttributeNS('http://www.w3.org/1999/xlink', 'xlink:href');
    A.Value := '#x';
    E.SetAttributeNodeNS(A);
    Check(E.GetAttributeNS('http://www.w3.org/1999/xlink', 'href') = '#x', 'setAttributeNodeNS');
    Check(E.GetAttributeNodeNS('http://www.w3.org/1999/xlink', 'href') = A, 'getAttributeNodeNS');
    Check((A.Prefix = 'xlink') and (A.LocalName = 'href'), 'createAttributeNS split');
    Check(E.GetAttributeNode('TITLE') <> nil, 'getAttributeNode HTML case-insensitive');
    Check(E.GetAttributeNode('nope') = nil, 'getAttributeNode absent');

    // mutation record from Attr.Value
    Obs := TGpMutationObserver.Create(NoopCb);
    try
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Init.AttributeOldValue := True;
      Obs.Observe(E, Init);
      E.GetAttributeNode('title').Value := 'again';
      Recs := Obs.TakeRecords;
      Check((Length(Recs) = 1) and (Recs[0].AttributeName = 'title') and
        (Recs[0].OldValue = 'world'), 'Attr.Value emits attribute record');
      Obs.Disconnect;
    finally
      Obs.Free;
    end;

    // a never-attached Attr stays caller-owned
    A := Doc.CreateAttribute('orphan');
    A.Free;
  finally
    Doc.Free;
  end;
end;

procedure TestHelpersAndClone;
var
  Doc: TGpDocument;
  E, C: TGpElement;
  Names: TArray<string>;
  A, AC: TGpAttr;
begin
  Doc := TGpDocument.Create;
  try
    E := Doc.CreateElement('div');
    Doc.AppendChild(E);
    Check(not E.HasAttributes, 'hasAttributes empty');
    E.SetAttribute('id', 'a');
    E.SetAttribute('class', 'b');
    Check(E.HasAttributes, 'hasAttributes');
    Names := E.GetAttributeNames;
    Check((Length(Names) = 2) and (Names[0] = 'id') and (Names[1] = 'class'), 'getAttributeNames order');
    Check(E.ToggleAttribute('hidden') and E.HasAttribute('hidden'), 'toggleAttribute adds');
    Check(not E.ToggleAttribute('hidden') and not E.HasAttribute('hidden'), 'toggleAttribute removes');
    Check(E.ToggleAttribute('hidden', True) and E.ToggleAttribute('hidden', True), 'toggle force true keeps');
    Check(not E.ToggleAttribute('hidden', False) and not E.HasAttribute('hidden'), 'toggle force false');
    Check(not E.ToggleAttribute('hidden', False), 'toggle force false absent');

    // clone: independent Attr objects
    C := TGpElement(E.Clone(False));
    try
      A := E.GetAttributeNode('id');
      AC := C.GetAttributeNode('id');
      Check((AC <> nil) and (AC <> A) and (AC.OwnerElement = C), 'clone copies Attrs');
      AC.Value := 'changed';
      Check(E.Id = 'a', 'clone Attr independent');
      Check(E.IsEqualNode(E) and not E.IsEqualNode(C), 'isEqualNode compares attr values');
    finally
      C.Free;
    end;
    // cloneNode on an Attr
    AC := TGpAttr(E.GetAttributeNode('class').Clone(False));
    try
      Check((AC.Value = 'b') and (AC.OwnerElement = nil), 'Attr clone detached');
      Check(AC.IsEqualNode(E.GetAttributeNode('class')), 'Attr isEqualNode');
    finally
      AC.Free;
    end;

    // exposed-then-removed Attr stays valid until its element dies
    A := E.GetAttributeNode('class');
    E.RemoveAttribute('class');
    Check((A.OwnerElement = nil) and (A.Value = 'b'), 'exposed removed Attr retained');
    // unexposed removed Attr is freed (no leak reported at shutdown)
    E.SetAttribute('data-tmp', '1');
    E.RemoveAttribute('data-tmp');
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestShapeAndLiveness;
  TestValueless;
  TestNodeApi;
  TestHelpersAndClone;
  Writeln('GpDomAttrTests PASS');
end.
