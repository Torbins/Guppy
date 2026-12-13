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
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas';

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
      Check(A.Name = '', 'out cleared on absent');
      Check(not M.Contains('nope'), 'not contains');
      // snapshot: mutating element doesn't change map; not live
      E.SetAttribute('id', 'changed');
      Check(M.GetNamedItem('id', A) and (A.Value = 'x'), 'snapshot not live');
    finally
      M.Free;
    end;
    // original `attributes` still works
    Check(Length(E.Attributes) = 4, 'Attributes array intact');
  finally
    Doc.Free;
  end;

  Writeln('GpDomNamedNodeMapTests PASS');
end.
