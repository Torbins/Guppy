{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomNamedNodeMapTests;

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

var
  Doc: TGpDocument;
  E: TGpElement;
  M: TGpNamedNodeMap;
  A: TGpAttr;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><p id="x" class="c" data-k="v" disabled>hi</p></body>');
  try
    E := Doc.GetElementById('x');
    M := E.AttributesNamedMap;
    try
      Check(M.Length = 4, 'length');
      Check(M.Item(0).Name = 'id', 'item 0'); // preserves source order
      // GetNamedItem case-insensitive
      Check(M.GetNamedItem('ID', A), 'getNamedItem id');
      Check(A.Value = 'x', 'id value');
      Check(M.GetNamedItem('class', A), 'getNamedItem class');
      Check(A.Value = 'c', 'class value');
      Check(M.GetNamedItem('DATA-K', A), 'getNamedItem case-insens');
      Check(A.Value = 'v', 'data value');
      // boolean attr
      Check(M.Contains('disabled'), 'contains disabled');
      Check(M.GetNamedItem('disabled', A), 'disabled present');
      // absent
      Check(not M.GetNamedItem('nope', A), 'absent false');
      Check(A = nil, 'out nil on absent');
      Check(M.GetNamedItem('nope') = nil, 'getNamedItem function absent nil');
      Check(not M.Contains('nope'), 'not contains');
      Check(M.Item(4) = nil, 'item out of range nil');
      // live (W1/ADR-0007): the map and its Attr objects track the element
      M.GetNamedItem('id', A);
      E.SetAttribute('id', 'changed');
      Check(A.Value = 'changed', 'Attr object live');
      Check(M.GetNamedItem('id').Value = 'changed', 'map live');
      E.SetAttribute('title', 't');
      Check(M.Length = 5, 'map length live');
      // setNamedItem / removeNamedItem
      var NewAttr := Doc.CreateAttribute('LANG');
      NewAttr.Value := 'en';
      Check(M.SetNamedItem(NewAttr) = nil, 'setNamedItem new returns nil');
      Check(E.GetAttributeOrDefault('lang', '') = 'en', 'setNamedItem attaches');
      Check(NewAttr.OwnerElement = E, 'setNamedItem owner');
      var Removed := M.RemoveNamedItem('title');
      Check((Removed <> nil) and (Removed.Value = 't') and (Removed.OwnerElement = nil),
        'removeNamedItem returns detached Attr');
      Check(not E.HasAttribute('title'), 'removeNamedItem removes');
      Check(M.RemoveNamedItem('title') = nil, 'removeNamedItem absent nil');
      Check(M.GetNamedItemNS('', 'class').Value = 'c', 'getNamedItemNS');
    finally
      M.Free;
    end;
    // original `attributes` still works
    Check(Length(E.Attributes) = 5, 'Attributes array reflects map changes');
  finally
    Doc.Free;
  end;

  Writeln('GpDomNamedNodeMapTests PASS');
end.
