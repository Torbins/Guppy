{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomCDataTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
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
  CD: TGpCData;
  N: TGpNode;
  Clone: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Create;
  try
    // ---- CreateCDATASection ----
    CD := Doc.CreateCDATASection('raw <b> & text');
    Check(CD <> nil, 'CreateCDATASection');
    Check(CD is TGpCData, 'TGpCData type');
    Check(CD.Kind = gpNodeCData, 'kind gpNodeCData');
    Check(CD.Data = 'raw <b> & text', 'data preserved');
    Check(CD.Name = '', 'empty name');

    // ---- attach + textContent ----
    Doc.AppendChild(CD);
    Check(Doc.TextContent = 'raw <b> & text', 'textContent includes CDATA');
    Check(CD.Parent = Doc, 'parent');

    // ---- serialization ----
    Check(CD.OuterHTML = '<![CDATA[raw <b> & text]]>', 'CDATA serialization');

    // ---- characterData-style mutation via Data setter ----
    CD.Data := 'changed';
    Check(CD.TextContent = 'changed', 'data setter');

    // ---- clone produces TGpCData ----
    Clone := CD.Clone(True);
    try
      Check(Clone is TGpCData, 'clone TGpCData');
      Check(Clone.Kind = gpNodeCData, 'clone kind');
      Check(Clone.Data = 'changed', 'clone data');
    finally
      Clone.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- CDATA parsed from HTML ----
  Doc := TGpDocument.Parse('<body><![CDATA[some <raw> & data]]></body>');
  try
    N := Doc.QuerySelector('body');
    Check(N.ChildCount = 1, 'cdata child');
    Check(N.FirstChild is TGpCData, 'parsed CDATA is TGpCData');
    Check(N.FirstChild.Kind = gpNodeCData, 'parsed kind');
    Check(N.FirstChild.Data = 'some <raw> & data', 'parsed CDATA data');
    Check(N.TextContent = 'some <raw> & data', 'parsed textContent');
  finally
    Doc.Free;
  end;

  Writeln('GpDomCDataTests PASS');
end.
