{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomGetElementByIdCaseTests;

// PLAN 25.g: GetElementById / id matching is case-sensitive in no-quirks documents.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Doc: TGpDocument;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><div id="Foo"></div><p id="foo"></p><span id="FOO"></span></body>');
  try
    Check(Doc.GetElementById('Foo') <> nil, 'exact case match');
    Check((Doc.GetElementById('Foo') as TGpElement).TagName = 'div', 'exact case returns right element');
    Check(Doc.GetElementById('foo') <> nil, 'distinct lowercase id');
    Check((Doc.GetElementById('foo') as TGpElement).TagName = 'p', 'lowercase returns p');
    Check(Doc.GetElementById('FOO') <> nil, 'distinct uppercase id');
    Check((Doc.GetElementById('FOO') as TGpElement).TagName = 'span', 'uppercase returns span');
    Check(Doc.GetElementById('fOO') = nil, 'mixed case no match');
    Check(Doc.GetElementById('fOO') = nil, 'mixed case no match');
    Check(Doc.GetElementById('FOo') = nil, 'partial case no match');
    Check(Doc.GetElementById('bar') = nil, 'absent id nil');
  finally
    Doc.Free;
  end;

  Writeln('GpDomGetElementByIdCaseTests PASS');
end.
