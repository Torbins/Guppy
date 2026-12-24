{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml5libTreeTests;

// html5lib tree-construction baseline (PLAN 23.a / R8): data/html5lib-tree/*.dat
// against Gp.Html.TreeBuilder via Gp.Dom. Fails only on regressions vs
// expectations/html5lib-tree.txt. Key = <file>#<case index>.
//   document cases : TGpDocument.Parse(data), dump document children
//   fragment cases : InnerHTML on a context element from CreateElement (stand-in
//                    for the spec fragment algorithm, PLAN 24.a), dump its children
//   skipped        : #script-on (the engine parses with scripting disabled)
// Parse errors are not compared (engine reports none).

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  System.IOUtils,
  System.Types,
  System.Generics.Collections,
  Gp.Conformance in 'Gp.Conformance.pas',
  Gp.Conformance.Html5lib in 'Gp.Conformance.Html5lib.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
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
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

function FirstDifference(const AGot, AWant: string): string;
var
  G, W: TArray<string>;
  I: Integer;
  GL, WL: string;
begin
  G := AGot.Split([#10]);
  W := AWant.Split([#10]);
  I := 0;
  while True do
  begin
    if I < Length(G) then GL := G[I] else GL := '<end>';
    if I < Length(W) then WL := W[I] else WL := '<end>';
    if GL <> WL then
      Exit(Format('line %d: got %s want %s', [I + 1, GL, WL]));
    if (I >= Length(G)) and (I >= Length(W)) then
      Exit('identical');
    Inc(I);
  end;
end;

function Shorten(const S: string): string;
begin
  Result := S;
  if Length(Result) > 80 then
    Result := Copy(Result, 1, 77) + '...';
end;

function RunEngine(const C: TGpHtml5libTreeCase): string;
var
  Doc: TGpDocument;
  Ctx: TGpElement;
begin
  if not C.HasFragment then
  begin
    if C.Script = gpScriptOn then
      Doc := TGpDocument.Parse(C.Data, True)
    else
      Doc := TGpDocument.Parse(C.Data);
    try
      Result := TGpHtml5lib.DumpChildren(Doc);
    finally
      Doc.Free;
    end;
    Exit;
  end;
  Doc := TGpDocument.Parse('');
  try
    if C.FragmentContext.StartsWith('svg ') then
      Ctx := Doc.CreateElementNS('http://www.w3.org/2000/svg', Copy(C.FragmentContext, 5, MaxInt))
    else if C.FragmentContext.StartsWith('math ') then
      Ctx := Doc.CreateElementNS('http://www.w3.org/1998/Math/MathML', Copy(C.FragmentContext, 6, MaxInt))
    else
      Ctx := Doc.CreateElement(C.FragmentContext); // detached: caller-owned
    try
      Ctx.InnerHTML := C.Data;
      if Ctx is TGpTemplateElement then
        Result := TGpHtml5lib.DumpChildren(TGpTemplateElement(Ctx).Content)
      else
        Result := TGpHtml5lib.DumpChildren(Ctx);
    finally
      Ctx.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure RunFile(Conf: TGpConformance; const AFile: string);
var
  Name, Key, Desc, Got: string;
begin
  Name := TPath.GetFileNameWithoutExtension(AFile);
  for var C in TGpHtml5lib.ParseTreeTests(TGpConformance.ReadUtf8File(AFile)) do
  begin
    Key := Name + '#' + IntToStr(C.Index);
    Desc := Shorten(C.Data);
    if (C.Script = gpScriptOn) and Name.StartsWith('scripted_') then
    begin
      // These cases expect inline script execution to mutate the DOM
      // during parsing, which the engine does not do.
      Conf.AddResult(Key, Desc, gpConfSkip, 'script execution not supported');
      Continue;
    end;
    // Foreign (SVG/MathML) fragment contexts run through namespaces (PLAN 23.f).
    try
      Got := RunEngine(C);
    except
      on E: Exception do
      begin
        Conf.AddResult(Key, Desc, gpConfFail, 'exception ' + E.ClassName + ': ' + E.Message);
        Continue;
      end;
    end;
    if Got = C.Document then
      Conf.AddResult(Key, Desc, gpConfPass)
    else
      Conf.AddResult(Key, Desc, gpConfFail, FirstDifference(Got, C.Document));
  end;
end;

var
  Opts: TGpConfOptions;
  Conf: TGpConformance;
  Dir: string;
  Files: TStringDynArray;

begin
  ReportMemoryLeaksOnShutdown := True;
  Opts := TGpConfOptions.FromCommandLine;
  Dir := TPath.Combine(TGpConformance.FindRoot(Opts.Root), 'data\html5lib-tree');
  if not TDirectory.Exists(Dir) then
  begin
    Writeln('data directory not found: ', Dir);
    ExitCode := 2;
    Exit;
  end;
  Files := TDirectory.GetFiles(Dir, '*.dat');
  TArray.Sort<string>(Files);
  Conf := TGpConformance.Create('GpHtml5libTreeTests', 'html5lib-tree.txt', Opts);
  try
    for var F in Files do
      RunFile(Conf, F);
    ExitCode := Conf.Finish;
  finally
    Conf.Free;
  end;
end.
