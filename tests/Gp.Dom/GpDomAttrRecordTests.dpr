{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomAttrRecordTests;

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

function FindAttr(const Items: TArray<TGpAttr>; const AName: string): TGpAttr;
var
  I: Integer;
begin
  Result := Default(TGpAttr);
  for I := 0 to High(Items) do
    if SameText(Items[I].Name, AName) then
      Exit(Items[I]);
end;

function HasAttr(const Items: TArray<TGpAttr>; const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Items) do
    if SameText(Items[I].Name, AName) then
      Exit(True);
  Result := False;
end;

var
  Doc: TGpDocument;
  E: TGpElement;
  A: TGpAttr;
  Attrs: TArray<TGpAttr>;
  M: TGpNamedNodeMap;
  S: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  // record shape + local records are values
  A.Name := 'local';
  A.Value := 'x';
  A.HasValue := True;
  A.Value := 'y'; // mutates only this local record
  Check(A.Name = 'local', 'record name');
  Check(A.Value = 'y', 'record local value field');
  Check(A.HasValue, 'record HasValue');

  Doc := TGpDocument.Create;
  try
    E := Doc.CreateElement('div');
    Doc.AppendChild(E);

    E.SetAttribute('data-x', '1');
    Check(E.HasAttribute('data-x'), 'HasAttribute');
    Check(E.GetAttribute('data-x', S) and (S = '1'), 'GetAttribute');
    Check(E.GetAttributeOrDefault('data-x', 'd') = '1', 'GetAttributeOrDefault present');
    Check(E.GetAttributeOrDefault('missing', 'd') = 'd', 'GetAttributeOrDefault absent');

    Attrs := E.Attributes;
    Check(Length(Attrs) = 1, 'Attributes length');
    Check(Attrs[0].Name = 'data-x', 'Attributes name');
    Check(Attrs[0].Value = '1', 'Attributes value');
    Check(Attrs[0].HasValue, 'Attributes HasValue');

    // returned array + records are copies; no back-door mutation
    Attrs[0].Name := 'renamed';
    Attrs[0].Value := 'changed-array';
    Attrs[0].HasValue := False;
    Check(E.GetAttributeOrDefault('data-x', '') = '1', 'returned array copy isolated');
    Check(not E.HasAttribute('renamed'), 'returned array rename isolated');
    Check(FindAttr(E.Attributes, 'data-x').Value = '1', 'element attr unchanged after returned array mutation');

    A := E.Attributes[0];
    A.Value := 'changed-record';
    Check(E.GetAttributeOrDefault('data-x', '') = '1', 'returned record copy isolated');

    M := E.AttributesNamedMap;
    try
      A := M.Item(0);
      A.Value := 'changed-map-record';
      Check(E.GetAttributeOrDefault('data-x', '') = '1', 'named-map returned record isolated');
      Check(M.GetNamedItem('data-x', A), 'named-map get');
      Check(A.Value = '1', 'named-map snapshot value');
      A.Value := 'changed-output';
      Check(M.GetNamedItem('data-x', A), 'named-map get after output mutation');
      Check(A.Value = '1', 'named-map output mutation does not rewrite snapshot');
      Check(E.GetAttributeOrDefault('data-x', '') = '1', 'named-map output mutation no element write');
    finally
      M.Free;
    end;

    // only element APIs mutate
    E.SetAttribute('data-x', '2');
    Check(E.GetAttributeOrDefault('data-x', '') = '2', 'SetAttribute existing');
    Check(FindAttr(E.Attributes, 'data-x').Value = '2', 'SetAttribute attributes readback');
    E.SetAttribute('empty', '');
    Check(E.HasAttribute('empty'), 'empty attr present');
    Check(E.GetAttributeOrDefault('empty', 'fallback') = '', 'empty attr value not default');
    Check(FindAttr(E.Attributes, 'empty').HasValue, 'SetAttribute empty HasValue=true');
    Check(FindAttr(E.Attributes, 'empty').Value = '', 'SetAttribute empty value');
    E.RemoveAttribute('empty');
    Check(not E.HasAttribute('empty'), 'RemoveAttribute');
  finally
    Doc.Free;
  end;

  // source valueless attr vs explicitly empty attr
  Doc := TGpDocument.Parse('<body><p disabled data-empty="" data-full="x"></p></body>');
  try
    E := Doc.QuerySelector('p');
    Check(E <> nil, 'parsed element');
    Check(E.HasAttribute('disabled'), 'valueless attr present');
    Check(E.GetAttributeOrDefault('disabled', 'fallback') = '', 'valueless attr value empty');
    Attrs := E.Attributes;
    Check(HasAttr(Attrs, 'disabled'), 'valueless attr listed');
    Check(not FindAttr(Attrs, 'disabled').HasValue, 'valueless attr HasValue=false');
    Check(FindAttr(Attrs, 'disabled').Value = '', 'valueless attr Value empty');
    Check(FindAttr(Attrs, 'data-empty').HasValue, 'explicit empty attr HasValue=true');
    Check(FindAttr(Attrs, 'data-empty').Value = '', 'explicit empty attr value');
    Check(FindAttr(Attrs, 'data-full').Value = 'x', 'valued attr value');
  finally
    Doc.Free;
  end;

  Writeln('GpDomAttrRecordTests PASS');
end.
