{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTextTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Conformance in '..\WebPlatform\Gp.Conformance.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

procedure CheckNear(const Actual, Expected: Double; const Name: string);
begin
  if Abs(Actual - Expected) > 0.01 then
  begin
    Writeln('FAIL ', Name, ' expected ', Expected, ' got ', Actual);
    Halt(1);
  end;
end;

type
  TGpFakeFontSink = class(TInterfacedObject, IGpFontSink, IGpFontMetricsSink)
  public
    Faces: TArray<TGpFontFace>;
    AddedFaces: TArray<TGpFontFace>;
    LastData: TBytes;
    function EnumerateFamilies: TArray<string>;
    function EnumerateFaces(const AFamily: string): TArray<TGpFontFace>;
    function GenericFamily(const AGeneric: string): string;
    function ShapeGlyphs(const AFace: TGpFontFace; const ASizePx: Double; const AText: UnicodeString;
      out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>): Boolean;
    function FontMetrics(const AFace: TGpFontFace; const ASizePx: Double;
      out AAscent, ADescent: Double): Boolean;
    function AddMemoryFont(const AData: TBytes; const AFamilyHint: string;
      const AWeight: Integer; const AStyle: TGpFontStyleKind): Boolean;
  end;

function MakeFace(const AFamily: string; const AWeight: Integer; const AStyle: TGpFontStyleKind): TGpFontFace;
begin
  Result := Default(TGpFontFace);
  Result.Family := AFamily;
  Result.Weight := AWeight;
  Result.Style := AStyle;
  Result.StretchPct := 100;
  Result.FaceId := 0;
  Result.IsCustom := False;
  Result.SourceUrl := '';
end;

function TGpFakeFontSink.EnumerateFamilies: TArray<string>;
var
  I, J: Integer;
  Seen: Boolean;
begin
  Result := nil;
  for I := 0 to High(Faces) do
  begin
    Seen := False;
    for J := 0 to High(Result) do
      if SameText(Result[J], Faces[I].Family) then
        Seen := True;
    if not Seen then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Faces[I].Family;
    end;
  end;
  for I := 0 to High(AddedFaces) do
  begin
    Seen := False;
    for J := 0 to High(Result) do
      if SameText(Result[J], AddedFaces[I].Family) then
        Seen := True;
    if not Seen then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := AddedFaces[I].Family;
    end;
  end;
end;

function TGpFakeFontSink.EnumerateFaces(const AFamily: string): TArray<TGpFontFace>;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(Faces) do
    if SameText(Faces[I].Family, AFamily) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Faces[I];
    end;
  for I := 0 to High(AddedFaces) do
    if SameText(AddedFaces[I].Family, AFamily) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := AddedFaces[I];
    end;
end;

function TGpFakeFontSink.GenericFamily(const AGeneric: string): string;
begin
  if AGeneric = 'serif' then
    Result := 'Times New Roman'
  else if AGeneric = 'sans-serif' then
    Result := 'Arial'
  else if AGeneric = 'monospace' then
    Result := 'Courier New'
  else
    Result := '';
end;

function TGpFakeFontSink.ShapeGlyphs(const AFace: TGpFontFace; const ASizePx: Double;
  const AText: UnicodeString; out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>): Boolean;
var
  I: Integer;
begin
  SetLength(AGlyphs, Length(AText));
  SetLength(AAdvances, Length(AText));
  for I := 1 to Length(AText) do
  begin
    AGlyphs[I - 1] := Ord(AText[I]);
    AAdvances[I - 1] := 0.6 * ASizePx;
  end;
  Result := True;
end;

function TGpFakeFontSink.FontMetrics(const AFace: TGpFontFace; const ASizePx: Double;
  out AAscent, ADescent: Double): Boolean;
begin
  AAscent := 0.7 * ASizePx;
  ADescent := 0.3 * ASizePx;
  Result := True;
end;

function TGpFakeFontSink.AddMemoryFont(const AData: TBytes; const AFamilyHint: string;
  const AWeight: Integer; const AStyle: TGpFontStyleKind): Boolean;
var
  Face: TGpFontFace;
begin
  Result := Length(AData) > 0;
  if Result then
  begin
    LastData := AData;
    Face := MakeFace(AFamilyHint, AWeight, AStyle);
    Face.IsCustom := True;
    Face.FaceId := -1;
    SetLength(AddedFaces, Length(AddedFaces) + 1);
    AddedFaces[High(AddedFaces)] := Face;
  end;
end;

function CpsHex(const ACps: TArray<Cardinal>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(ACps) do
    Result := Result + IntToHex(ACps[I], 4) + ' ';
end;

function IntListStr(const AInts: TArray<Integer>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AInts) do
    Result := Result + IntToStr(AInts[I]) + ' ';
end;

procedure RunBreakConformance(const AFileName: string; const AGrapheme: Boolean;
  const AMinPassPct: Double; const AName: string);
var
  Lines: TStringList;
  LI, TI, CPIdx: Integer;
  Line, Text: string;
  Cps: TArray<Cardinal>;
  Expected: TArray<Integer>;
  Actual: TArray<Integer>;
  Hex: string;
  CP: Cardinal;
  Pass, Total: Integer;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(TPath.Combine(TPath.Combine(TGpConformance.FindRoot(''), 'data\unicode'), AFileName), TEncoding.UTF8);
    Pass := 0;
    Total := 0;
    for LI := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[LI]);
      if (Line = '') or (Line[1] = '#') then
        Continue;
      var HashPos := Pos('#', Line);
      if HashPos > 0 then
        Line := Trim(Copy(Line, 1, HashPos - 1));
      Text := '';
      SetLength(Cps, 0);
      SetLength(Expected, 0);
      var Parts := Line.Split([' '], TStringSplitOptions.ExcludeEmpty);
      var PendingBreak := False;
      var SeenBreakToken := False;
      CPIdx := 0;
      for TI := 0 to High(Parts) do
      begin
        var Tok := Parts[TI];
        if Tok = Char($00F7) then
        begin
          PendingBreak := True;
          SeenBreakToken := True;
          Continue;
        end;
        if Tok = Char($00D7) then
        begin
          PendingBreak := False;
          SeenBreakToken := True;
          Continue;
        end;
        Hex := Tok;
        CP := 0;
        var OkHex := True;
        for var HI := 1 to Length(Hex) do
        begin
          var HCh := Hex[HI];
          var HV: Integer;
          if (HCh >= '0') and (HCh <= '9') then
            HV := Ord(HCh) - Ord('0')
          else if (HCh >= 'A') and (HCh <= 'F') then
            HV := Ord(HCh) - Ord('A') + 10
          else if (HCh >= 'a') and (HCh <= 'f') then
            HV := Ord(HCh) - Ord('a') + 10
          else
          begin
            OkHex := False;
            Break;
          end;
          CP := CP * 16 + Cardinal(HV);
        end;
        if not OkHex then
        begin
          Text := '';
          Break;
        end;
        if PendingBreak and (CPIdx > 0) then
        begin
          // UTF-16 offset of this code point
          var Off := 0;
          var CI: Integer;
          for CI := 0 to CPIdx - 1 do
            if Cps[CI] > $FFFF then
              Off := Off + 2
            else
              Off := Off + 1;
          SetLength(Expected, Length(Expected) + 1);
          Expected[High(Expected)] := Off;
        end;
        PendingBreak := False;
        SetLength(Cps, Length(Cps) + 1);
        Cps[High(Cps)] := CP;
        Text := Text + TGpUnicode.CodePointToString(CP);
        Inc(CPIdx);
      end;
      if (Text = '') or (not SeenBreakToken) then
        Continue;
      if AGrapheme then
        Actual := TGpTextSegmenter.GraphemeBreaks(Text)
      else
        Actual := TGpTextSegmenter.LineBreakOpportunities(Text);
      Inc(Total);
      var Same := Length(Actual) = Length(Expected);
      if Same then
        for var EI := 0 to High(Expected) do
          if Actual[EI] <> Expected[EI] then
            Same := False;
      if Same then
        Inc(Pass)

    end;
    Writeln(AName, ': ', Pass, '/', Total);
    Check((Total > 0) and (100.0 * Pass / Total >= AMinPassPct), AName + ' pass rate');
  finally
    Lines.Free;
  end;
end;

var
  Sink: TGpFakeFontSink;
  DB: TGpFontDatabase;
  Face: TGpFontFace;
  Req: TGpFontRequest;
  Run: TGpGlyphRun;
  Sheets: TArray<TGpCssStyleSheet>;
  CssSheet: TGpCssStyleSheet;
  Lev: TArray<Integer>;
  GdiSink: TGpWinGdiFontSink;
  Fams: TArray<string>;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 38.a font matching over a fake sink ----
  Sink := TGpFakeFontSink.Create;
  Sink.Faces := [
    MakeFace('Arial', 400, gfsNormal),
    MakeFace('Arial', 700, gfsNormal),
    MakeFace('Arial', 400, gfsItalic),
    MakeFace('Times New Roman', 400, gfsNormal),
    MakeFace('Courier New', 400, gfsNormal)
  ];
  DB := TGpFontDatabase.Create(Sink);
  try
    Req := TGpTextEngine.DefaultRequest;
    Req.Families := ['Missing Family', 'Arial'];
    Req.Weight := 700;
    Check(DB.TryMatch(Req, Face) and (Face.Weight = 700), '38a bold match');
    Req.Weight := 400;
    Req.Style := gfsItalic;
    Check(DB.TryMatch(Req, Face) and (Face.Style = gfsItalic), '38a italic match');
    Req.Style := gfsNormal;
    Req.Weight := 600;
    Check(DB.TryMatch(Req, Face) and (Face.Weight = 700), '38a weight 600 ascends to 700');
    Req.Weight := 300;
    Check(DB.TryMatch(Req, Face) and (Face.Weight = 400), '38a weight 300 falls back to 400');
    Req.Families := ['monospace'];
    Req.Weight := 400;
    Check(DB.TryMatch(Req, Face) and SameText(Face.Family, 'Courier New'), '38a generic monospace mapping');
    Req.Families := ['No Such Family'];
    Check(not DB.TryMatch(Req, Face), '38a unknown family no match');

    // shaping through the engine (fake glyphs at 0.6em advance)
    TGpTextEngine.Shared.Sink := Sink;
    try
      Req := TGpTextEngine.DefaultRequest;
      Req.Families := ['Arial'];
      Req.SizePx := 20;
      Run := TGpTextEngine.Shared.ShapeText(Req, 'abcd');
      Check(Length(Run.Glyphs) = 4, '38c glyph run length');
      CheckNear(Run.Width, 48, '38c shaped width from advances');
      Check(Run.Glyphs[0] = Ord('a'), '38c first glyph');
    finally
      TGpTextEngine.Shared.Sink := nil;
    end;
    // fallback shaping without a sink
    Run := TGpTextEngine.Shared.ShapeText(Req, 'ab');
    Check((Length(Run.Glyphs) = 2) and (Abs(Run.Width - 20) < 0.01), '38c fallback 0.5em shaping');

    // family list parsing
    var Fams2 := TGpTextEngine.ParseFamilyList('"My Font", Arial, sans-serif');
    Check((Length(Fams2) = 3) and (Fams2[0] = 'My Font') and (Fams2[2] = 'sans-serif'), '38a family list parse');

    // ---- 38.d @font-face registration + loading (data URI) ----
    CssSheet := TGpCss.ParseStyleSheet(
      '@font-face { font-family: "TestFace"; font-weight: 700; font-style: normal;' +
      ' src: url(data:font/ttf;base64,AAECAw==) format("truetype"); }');
    Sheets := TArray<TGpCssStyleSheet>.Create(CssSheet);
    try
      DB.RegisterFontFaces(Sheets);
      Check(DB.RegisteredFaceCount >= 1, '38d font-face registered');
      DB.LoadRegisteredFaces(nil);
      Check(DB.IsRegisteredLoaded(0), '38d data URI face loaded into sink');
      Check((Length(Sink.LastData) = 4) and (Sink.LastData[0] = 0)
        and (Sink.LastData[1] = 1) and (Sink.LastData[2] = 2) and (Sink.LastData[3] = 3),
        '38d data URI decoded bytes exact (RTL decoder)');
      Req := TGpTextEngine.DefaultRequest;
      Req.Families := ['TestFace'];
      Req.Weight := 700;
      Check(DB.TryMatch(Req, Face) and Face.IsCustom and (Face.Weight = 700), '38d custom face matches');
    finally
      CssSheet.Free;
    end;
  finally
    DB.Free; // releases the sink interface (auto-destroys the fake sink)
  end;

  // ---- 38.b segmentation conformance (Unicode test files) ----
  RunBreakConformance('GraphemeBreakTest.txt', True, 80, '38b grapheme conformance');
  RunBreakConformance('LineBreakTest.txt', False, 85, '38b linebreak conformance');

  // grapheme spot checks
  Check(Length(TGpTextSegmenter.GraphemeClusters('a' + Char($0301) + 'b')) = 2, '38b combining mark stays');
  Check(Length(TGpTextSegmenter.GraphemeClusters(TGpUnicode.CodePointToString($1F600) + Char($200D) + TGpUnicode.CodePointToString($1F525))) = 1, '38b emoji ZWJ sequence one cluster');

  // ---- 38.e bidi (staged) ----
  Check(TGpBidi.BaseDirection('abc') = 'ltr', '38e base ltr');
  Check(TGpBidi.BaseDirection(Char($05D0) + Char($05D1)) = 'rtl', '38e base rtl from Hebrew');
  Lev := TGpBidi.Levels('abc ' + Char($05D0) + Char($05D1) + ' def');
  Check((Length(Lev) = 10) and (Lev[0] = 0) and (Lev[4] = 1) and (Lev[5] = 1) and (Lev[6] = 0), '38e mixed levels');
  Check(TGpBidi.VisualOrder(Char($05D0) + Char($05D1) + Char($05D2)) = Char($05D2) + Char($05D1) + Char($05D0), '38e RTL visual reversal');

  // ---- 38.c layout integration: installed sink drives IFC measurement ----
  var Sink2 := TGpFakeFontSink.Create;
  Sink2.Faces := [MakeFace('Arial', 400, gfsNormal)];
  TGpTextEngine.Shared.Sink := Sink2;
  try
    var Doc := TGpDocument.Parse('<div id="root">aaaa aa</div>');
    CssSheet := TGpCss.ParseStyleSheet('#root { display: block; font-size: 20px; font-family: Arial; margin: 0; padding: 0; border: 0; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(CssSheet);
    try
      var Styled := TGpStyledTree.BuildDefault(Doc.QuerySelector('#root'), Sheets);
      try
        var IBox := TGpBox.BuildFrom(Styled);
        try
          TGpLayout.LayoutBlock(IBox, 70, 0, 0);
          CheckNear(IBox.LineRect(0).Width, 48, '38c IFC measures via installed sink (0.6em)');
          Check(IBox.LineCount = 2, '37b installed font advances affect wrapping');
          CheckNear(IBox.Child(0).TextFragment(0).BaselineOffset, 16,
            '37b IFC uses matched font ascent plus half-leading');
          TGpLayout.LayoutBlock(IBox, 100, 0, 0);
          Check((IBox.LineCount = 1) and (IBox.Child(0).TextFragmentCount = 2), '37b relayout replaces the fragments');
          CheckNear(IBox.LineRect(0).Width, 84, '37b spaces use the same font measurement as glyphs');
        finally
          IBox.Free;
        end;
      finally
        Styled.Free;
      end;
    finally
      CssSheet.Free;
      Doc.Free;
    end;
  finally
    TGpTextEngine.Shared.Sink := nil; // restores 0.5em fallback, sink auto-freed
  end;

  // ---- 38.a/c live WinGDI sink smoke (skips cleanly with no fonts) ----
  GdiSink := TGpWinGdiFontSink.Create; // held by the engine interface ref below; freed by refcount
  var GdiAssigned := False;
  try
    Fams := GdiSink.EnumerateFamilies;
    if Length(Fams) > 0 then
    begin
      Writeln('GDI families: ', Length(Fams));
      TGpTextEngine.Shared.Sink := GdiSink;
      GdiAssigned := True;
      try
        Req := TGpTextEngine.DefaultRequest;
        Req.Families := ['sans-serif'];
        Req.SizePx := 20;
        Run := TGpTextEngine.Shared.ShapeText(Req, 'Hello');
        Check(Run.Width > 0, '38c GDI shaped width positive');
        Check(Length(Run.Glyphs) = 5, '38c GDI glyph count');
      finally
        TGpTextEngine.Shared.Sink := nil; // refcount to 0: sink auto-destroyed
      end;
    end
    else
      Writeln('SKIP GDI enumeration empty');
  finally
    if not GdiAssigned then
      GdiSink.Free;
  end;

  Writeln('GpTextTests PASS');
end.
