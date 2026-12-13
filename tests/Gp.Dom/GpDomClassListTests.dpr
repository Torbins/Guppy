{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomClassListTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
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

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><p id="x" class="a b">hi</p></body>');
  try
    E := Doc.GetElementById('x');

    // initial
    Check(E.ClassNameAttr = 'a b', 'initial class');
    Check(E.ClassName = 'TGpHTMLParagraphElement', 'TObject.ClassName not hidden (25.h)');
    Check(E.TagName = 'p', 'TagName via getter');
    Check(E.HasClass('a'), 'has a');
    Check(E.HasClass('b'), 'has b');
    Check(not E.HasClass('c'), 'no c');

    // AddClass
    E.AddClass('c');
    Check(E.ClassNameAttr = 'a b c', 'add c');
    E.AddClass('c'); // duplicate ignored
    Check(E.ClassNameAttr = 'a b c', 'add duplicate no-op');
    E.AddClass(''); // empty ignored
    Check(E.ClassNameAttr = 'a b c', 'add empty no-op');

    // RemoveClass
    E.RemoveClass('b');
    Check(E.ClassNameAttr = 'a c', 'remove b');
    E.RemoveClass('nope'); // absent no-op
    Check(E.ClassNameAttr = 'a c', 'remove absent no-op');

    // ToggleClass
    Check(E.ToggleClass('c') = False, 'toggle off returns false');
    Check(E.ClassNameAttr = 'a', 'toggle removes');
    Check(E.ToggleClass('d') = True, 'toggle on returns true');
    Check(E.ClassNameAttr = 'a d', 'toggle adds');

    // RemoveClass removing last -> attribute removed
    E.RemoveClass('a');
    E.RemoveClass('d');
    Check(E.ClassNameAttr = '', 'all removed');
    Check(not E.HasAttribute('class'), 'class attribute removed when empty');

    // ReplaceClass
    E.SetAttribute('class', 'a b c');
    Check(E.ReplaceClass('b', 'B') = True, 'replace present');
    Check(E.ClassNameAttr = 'a B c', 'replaced');
    Check(E.ReplaceClass('zz', 'q') = False, 'replace absent returns false');
    Check(E.ClassNameAttr = 'a B c', 'replace absent no-op');
    // replace causing duplicate collapses
    E.SetAttribute('class', 'a b a');
    E.ReplaceClass('b', 'a');
    Check(E.ClassNameAttr = 'a', 'duplicate collapse');
  finally
    Doc.Free;
  end;

  // classList reflects current attr after external SetAttribute
  Doc := TGpDocument.Parse('<body><i id="y"></i></body>');
  try
    E := Doc.GetElementById('y');
    Check(Length(E.ClassList) = 0, 'no classes');
    E.SetAttribute('class', 'm   n'); // multiple spaces
    Check(Length(E.ClassList) = 2, 'split whitespace');
    E.AddClass('o');
    Check(E.HasClass('n'), 'n preserved');
    Check(E.HasClass('o'), 'o added');
  finally
    Doc.Free;
  end;

  Writeln('GpDomClassListTests PASS');
end.
