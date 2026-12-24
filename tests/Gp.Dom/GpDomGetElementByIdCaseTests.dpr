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
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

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

  // ---- 25.g audit: document mode + quirks CSS matching ----
  // No DOCTYPE = quirks mode: CSS #id/.class are ASCII case-insensitive,
  // getElementById stays exact.
  Doc := TGpDocument.Parse('<body><div id="foo" class="Bar"></div></body>');
  try
    Check(Doc.Mode = gpDocQuirks, 'no doctype is quirks');
    Check(Doc.GetElementById('FOO') = nil, 'quirks getElementById exact');
    Check(Doc.QuerySelector('div').Matches('#FOO'), 'quirks #id selector insensitive');
    Check(Doc.QuerySelector('div').Matches('.bar'), 'quirks .class selector insensitive');
    Check(Doc.QuerySelector('div').Matches('.Bar'), 'quirks .class exact still matches');
    Check(Doc.GetElementById('') = nil, 'getElementById empty is nil');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!DOCTYPE html><body><div id="foo" class="Bar"></div></body>');
  try
    Check(Doc.Mode = gpDocNoQuirks, 'doctype html is no-quirks');
    Check(not Doc.QuerySelector('div').Matches('#FOO'), 'no-quirks #id sensitive');
    Check(not Doc.QuerySelector('div').Matches('.bar'), 'no-quirks .class sensitive');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" ' +
    '"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd"><body><div id="foo"></div></body>');
  try
    Check(Doc.Mode = gpDocLimitedQuirks, 'xhtml transitional is limited-quirks');
    Check(not Doc.QuerySelector('div').Matches('#FOO'), 'limited-quirks #id sensitive');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN"><body><div id="foo"></div></body>');
  try
    Check(Doc.Mode = gpDocQuirks, 'html 4.01 transitional without system is quirks');
    Check(Doc.QuerySelector('div').Matches('#FOO'), 'quirks doctype #id insensitive');
  finally
    Doc.Free;
  end;

  Writeln('GpDomGetElementByIdCaseTests PASS');
end.
