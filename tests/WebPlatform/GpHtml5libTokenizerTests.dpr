{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml5libTokenizerTests;

// html5lib tokenizer baseline (PLAN 21.a / R8): data/html5lib-tokenizer/*.test
// against Gp.Html.Tokenizer. Fails only on regressions vs
// expectations/html5lib-tokenizer.txt. One result per (test, initial state):
// key = <file>#<n>@<State>, e.g. test1#5@Data.
//   run     : all advertised initial states; appropriate end tag = lastStartTag
//   supported initial states: Data / RCDATA / RAWTEXT / Script data / PLAINTEXT / CDATA section (PLAN 21.b)
// Input is fed as-is (no adapter-side newline normalization). Canonical token
// comparison and the engine adapter are in Gp.Conformance.Html5lib
// (TGpHtml5lib.CanonicalExpected / CanonicalEngine); parse errors not compared.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  System.IOUtils,
  System.Types,
  System.JSON,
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
      Exit(Format('token %d: got %s want %s', [I + 1, GL, WL]));
    if (I >= Length(G)) and (I >= Length(W)) then
      Exit('identical');
    Inc(I);
  end;
end;

function StateKey(const AState: string): string;
begin
  Result := AState;
  if Result.EndsWith(' state') then
    Result := Result.Substring(0, Length(Result) - Length(' state'));
  Result := Result.Replace(' ', '-');
end;

function MapState(const AState: string): TGpHtmlTokenizerState;
begin
  if AState = 'RCDATA state' then Exit(gpHtmlStateRcdata);
  if AState = 'RAWTEXT state' then Exit(gpHtmlStateRawText);
  if AState = 'Script data state' then Exit(gpHtmlStateScriptData);
  if AState = 'PLAINTEXT state' then Exit(gpHtmlStatePlaintext);
  if AState = 'CDATA section state' then Exit(gpHtmlStateCDataSection);
  Result := gpHtmlStateData;
end;

procedure RunTest(Conf: TGpConformance; const AFileKey: string; AIndex: Integer; const T: TJSONObject);
var
  Input, Desc, Key, Want, Got, LastStartTag: string;
  DoubleEscaped: Boolean;
  States: TArray<string>;
  V: TJSONValue;
  Output: TJSONArray;
  Tokenizer: TGpHtmlTokenizer;
begin
  Input := '';
  V := T.GetValue('input');
  if V is TJSONString then
    Input := TJSONString(V).Value;
  V := T.GetValue('doubleEscaped');
  DoubleEscaped := (V is TJSONBool) and TJSONBool(V).AsBoolean;
  if DoubleEscaped then
    Input := TGpHtml5lib.UnescapeDouble(Input);
  LastStartTag := '';
  V := T.GetValue('lastStartTag');
  if V is TJSONString then
    LastStartTag := TJSONString(V).Value;
  Desc := '';
  V := T.GetValue('description');
  if V is TJSONString then
    Desc := TJSONString(V).Value;

  States := TArray<string>.Create('Data state');
  V := T.GetValue('initialStates');
  if V is TJSONArray then
  begin
    States := nil;
    for var S in TJSONArray(V) do
      if S is TJSONString then
        States := States + [TJSONString(S).Value];
  end;

  V := T.GetValue('output');
  Output := nil;
  if V is TJSONArray then
    Output := TJSONArray(V);

  for var State in States do
  begin
    Key := AFileKey + '#' + IntToStr(AIndex) + '@' + StateKey(State);
    if Output = nil then
    begin
      Conf.AddResult(Key, Desc, gpConfFail, 'harness: test has no output array');
      Continue;
    end;
    try
      Want := TGpHtml5lib.CanonicalExpected(Output, DoubleEscaped);
      Tokenizer.Reset;
      Tokenizer.SetState(MapState(State));
      Tokenizer.SetAppropriateEndTag(LastStartTag);
      var AllTokens := Tokenizer.Feed(Input);
      for var Tok in Tokenizer.EOF do
      begin
        SetLength(AllTokens, Length(AllTokens) + 1);
        AllTokens[High(AllTokens)] := Tok;
      end;
      Got := TGpHtml5lib.CanonicalEngine(AllTokens);
    except
      on E: Exception do
      begin
        Conf.AddResult(Key, Desc, gpConfFail, 'exception ' + E.ClassName + ': ' + E.Message);
        Continue;
      end;
    end;
    if Got = Want then
      Conf.AddResult(Key, Desc, gpConfPass)
    else
      Conf.AddResult(Key, Desc, gpConfFail, FirstDifference(Got, Want));
  end;
end;

procedure RunFile(Conf: TGpConformance; const AFile: string);
var
  Root, Tests: TJSONValue;
  N: Integer;
  FileKey: string;
begin
  FileKey := TPath.GetFileNameWithoutExtension(AFile);
  Root := TJSONObject.ParseJSONValue(TGpConformance.ReadUtf8File(AFile));
  try
    Tests := nil;
    if Root is TJSONObject then
      Tests := TJSONObject(Root).GetValue('tests');
    if not (Tests is TJSONArray) then
    begin
      Conf.AddResult(FileKey + '#file', AFile, gpConfFail, 'harness: no "tests" array (unparseable JSON?)');
      Exit;
    end;
    N := 0;
    for var T in TJSONArray(Tests) do
    begin
      Inc(N);
      if T is TJSONObject then
        RunTest(Conf, FileKey, N, TJSONObject(T));
    end;
  finally
    Root.Free;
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
  Dir := TPath.Combine(TGpConformance.FindRoot(Opts.Root), 'data\html5lib-tokenizer');
  if not TDirectory.Exists(Dir) then
  begin
    Writeln('data directory not found: ', Dir);
    ExitCode := 2;
    Exit;
  end;
  Files := TDirectory.GetFiles(Dir, '*.test');
  TArray.Sort<string>(Files);
  Conf := TGpConformance.Create('GpHtml5libTokenizerTests', 'html5lib-tokenizer.txt', Opts);
  try
    for var F in Files do
      RunFile(Conf, F);
    ExitCode := Conf.Finish;
  finally
    Conf.Free;
  end;
end.
