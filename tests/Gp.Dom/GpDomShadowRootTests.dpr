{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomShadowRootTests;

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
  Host, Inner: TGpElement;
  SR: TGpShadowRoot;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><div id="host"><span>light</span></div></body>');
  try
    Host := Doc.GetElementById('host');

    // no shadow root initially
    Check(Host.ShadowRoot = nil, 'nil before attach');

    // attach creates TGpShadowRoot (DocumentFragment)
    SR := Host.AttachShadow;
    Check(SR <> nil, 'attachShadow returns root');
    Check(SR is TGpShadowRoot, 'TGpShadowRoot type');
    Check(SR.Kind = gpNodeDocumentFragment, 'shadow root is fragment');
    Check(Host.ShadowRoot = SR, 'shadowRoot accessible');

    // idempotent
    Check(Host.AttachShadow = SR, 'attachShadow idempotent');

    // shadow tree separate from light DOM
    Check(Host.QuerySelector('span') <> nil, 'light DOM intact');
    Check(SR.ChildCount = 0, 'shadow empty');
    Inner := Doc.CreateElement('span');
    Inner.TextContent := 'shadow';
    SR.AppendChild(Inner);
    Check(SR.ChildCount = 1, 'shadow child');
    Check(SR.TextContent = 'shadow', 'shadow text');
    // shadow content not searched by document queries (fragment not in light tree)
    Check(Length(Doc.QuerySelectorAll('span')) = 1, 'document sees only light span');
    Check(Length(Doc.QuerySelectorAll('span')) = 1, 'light count');
    // shadow root queryable directly
    Check(TGpDom.QuerySelector(SR, 'span') <> nil, 'shadow query');
  finally
    Doc.Free; // frees shadow root
  end;

  Writeln('GpDomShadowRootTests PASS');
end.
