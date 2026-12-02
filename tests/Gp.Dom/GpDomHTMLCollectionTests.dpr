{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomHTMLCollectionTests;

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
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Doc: TGpDocument;
  Coll: TGpHTMLCollection;
  Alt: TGpElementList;
  E: TGpElement;
  Seen: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><p class="k">1</p><p>2</p><span class="k">3</span></body>');
  try
    // TGpHTMLCollection usable wherever TGpElementList is
    Coll := Doc.GetElementsByTagName('p');
    Check(Length(Coll) = 2, 'length');
    Check(Coll[0].TextContent = '1', 'index');
    // for-in over TGpHTMLCollection
    Seen := 0;
    for E in Coll do Inc(Seen);
    Check(Seen = 2, 'for-in');
    // assignable to/from TGpElementList
    Alt := Coll;
    Check(Length(Alt) = 2, 'alias assign');
    // GetElementsByClassName returns compatible collection
    Coll := Doc.GetElementsByClassName('k');
    Check(Length(Coll) = 2, 'class collection');
    Check(Coll[1].Name = 'span', 'second');
  finally
    Doc.Free;
  end;

  Writeln('GpDomHTMLCollectionTests PASS');
end.
