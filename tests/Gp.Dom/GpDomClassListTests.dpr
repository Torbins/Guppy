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
    Check(E.ClassList.Length = 0, 'no classes');
    E.SetAttribute('class', 'm   n'); // multiple spaces
    Check(E.ClassList.Length = 2, 'split whitespace');
    E.AddClass('o');
    Check(E.HasClass('n'), 'n preserved');
    Check(E.HasClass('o'), 'o added');
  finally
    Doc.Free;
  end;

  // ---- 29.b: TGpDOMTokenList object ----
  Doc := TGpDocument.Parse('<body><p id="t" class="a b">hi</p></body>');
  try
    E := Doc.GetElementById('t');
    Check(E.ClassList = E.ClassList, 'classList identity stable');
    Check(E.ClassList.Length = 2, 'tokenlist length');
    Check(E.ClassList[0] = 'a', 'tokenlist indexed 0');
    Check(E.ClassList[1] = 'b', 'tokenlist indexed 1');
    Check(E.ClassList.Item(2) = '', 'tokenlist item out of range');
    Check(E.ClassList.Contains('a'), 'tokenlist contains');
    Check(not E.ClassList.Contains('z'), 'tokenlist not contains');
    Check(E.ClassList.Value = 'a b', 'tokenlist value');
    Check(E.ClassList.ToString = 'a b', 'tokenlist tostring');

    E.ClassList.Add(['c', 'd']);
    Check(E.ClassNameAttr = 'a b c d', 'tokenlist add multi');
    E.ClassList.Add(['c']);
    Check(E.ClassNameAttr = 'a b c d', 'tokenlist add present no-op');
    E.ClassList.Add(['a b', '']);
    Check(E.ClassNameAttr = 'a b c d', 'tokenlist invalid tokens skipped (staged)');
    E.ClassList.Remove(['b', 'nope']);
    Check(E.ClassNameAttr = 'a c d', 'tokenlist remove multi');

    Check(E.ClassList.Toggle('c') = False, 'tokenlist toggle off');
    Check(E.ClassList.Toggle('c', True) = True, 'tokenlist toggle force on');
    Check(E.ClassList.Toggle('c', True) = True, 'tokenlist toggle force on again');
    Check(E.ClassList.Toggle('c', False) = False, 'tokenlist toggle force off');
    Check(not E.ClassList.Contains('c'), 'tokenlist force off removed');

    Check(E.ClassList.Replace('d', 'a') = True, 'tokenlist replace');
    Check(E.ClassList.Value = 'a', 'tokenlist replace dedupes');
    Check(E.ClassList.Replace('zz', 'q') = False, 'tokenlist replace absent');

    // live both ways
    E.SetAttribute('class', 'x  y');
    Check(E.ClassList.Length = 2, 'tokenlist live after external set');
    var Seen: string := '';
    for var Tok in E.ClassList do
      Seen := Seen + Tok + ',';
    Check(Seen = 'x,y,', 'tokenlist for-in snapshot');
    E.ClassList.Value := 'solo';
    Check(E.ClassNameAttr = 'solo', 'tokenlist value setter');
    E.ClassList.Value := '';
    Check(not E.HasAttribute('class'), 'tokenlist value empty removes attr');
  finally
    Doc.Free;
  end;

  // ---- 29.a: dataset ----
  Doc := TGpDocument.Parse('<body><div id="d" data-foo-bar="1" data-user-id="u7" data-x="2"></div></body>');
  try
    E := Doc.GetElementById('d');
    Check(E.Dataset = E.Dataset, 'dataset identity stable');
    Check(E.Dataset.GetValue('fooBar') = '1', 'dataset camelCase read');
    Check(E.Dataset.GetValue('userId') = 'u7', 'dataset userId read');
    Check(E.Dataset.GetValue('x') = '2', 'dataset x read');
    Check(E.Dataset.GetValue('missing') = '', 'dataset absent empty');
    Check(E.Dataset.Contains('fooBar'), 'dataset contains');
    E.Dataset.SetValue('newThing', 'v');
    Check(E.GetAttributeOrDefault('data-new-thing', '') = 'v', 'dataset set writes data-new-thing');
    E.Dataset.SetValue('fooBar', '9');
    Check(E.GetAttributeOrDefault('data-foo-bar', '') = '9', 'dataset set updates camelCase');
    E.Dataset.Remove('x');
    Check(not E.HasAttribute('data-x'), 'dataset remove');
    var NamesJoined: string := '';
    for var N in E.Dataset do
      NamesJoined := NamesJoined + N + ',';
    Check(Pos('fooBar,', NamesJoined) > 0, 'dataset enumerates fooBar');
    Check(Pos('userId,', NamesJoined) > 0, 'dataset enumerates userId');
    Check(Pos('newThing,', NamesJoined) > 0, 'dataset enumerates newThing');
    Check(E.Dataset.Names[0] = 'fooBar', 'dataset names order');
  finally
    Doc.Free;
  end;

  Writeln('GpDomClassListTests PASS');
end.
