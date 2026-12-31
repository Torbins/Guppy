{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTextHarfBuzzTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.IOUtils, Winapi.Windows, Winapi.D2D1,
  Gp.Text.Positioned.Tests in 'Gp.Text.Positioned.Tests.pas',
  Gp.HarfBuzz.Api in '..\..\src\Gp.Text\Gp.HarfBuzz.Api.pas',
  Gp.Text.HarfBuzz in '..\..\src\Gp.Text\Gp.Text.HarfBuzz.pas',
  Gp.Text.WinFontFiles in '..\..\src\Gp.Text\Gp.Text.WinFontFiles.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

procedure Check(ACondition: Boolean; const AName: string);
begin
  if not ACondition then
    raise Exception.Create(AName);
end;

procedure TestFallback;
begin
  var Id: TGUID;
  CreateGUID(Id);
  var Missing := TPath.Combine(TPath.GetTempPath, GUIDToString(Id) + '.dll');
  var Load := TGpHarfBuzz.Load(Missing);
  Check(Load.IsError and (Load.Error.Code = gpHbDllNotFound), 'missing DLL reason');
  Load := TGpHarfBuzz.Load('harfbuzz.dll');
  Check(Load.IsError and (Load.Error.Code = gpHbInvalidPath), 'relative DLL path rejected');
  var Face := TGpHarfBuzz.OpenFace(nil, nil, 0);
  Check(Face.IsError and (Face.Error.Code = gpHbNoLibrary), 'unavailable library reason');
  try
    var Engine := TGpTextEngine.Shared;
    Engine.Sink := TGpWinGdiFontSink.Create;
    var Request := TGpTextEngine.DefaultRequest;
    Request.Families := ['Segoe UI'];
    var Run := Engine.ShapeText(Request, 'ABC');
    Check(Engine.HasSink and (Length(Run.Glyphs) = 3) and (Run.Width > 0), 'GDI fallback shapes text');
  finally
    TGpTextEngine.FreeShared;
  end;
end;

function InstalledFont(const AFamily: string): TGpResult<TGpFontFileData, TGpError>;
begin
  Result := TGpWinFontFiles.ResolveInstalled(AFamily, DWRITE_FONT_WEIGHT_NORMAL,
    DWRITE_FONT_STRETCH_NORMAL, DWRITE_FONT_STYLE_NORMAL);
end;

procedure TestInstalledFont;
begin
  var Font := InstalledFont('Segoe UI');
  Check(Font.IsOk, 'installed Segoe UI: ' + Font.Error.Message);
  var Data := Font.Value;
  Check((Data.FaceIndex = 0) and (Length(Data.Bytes) > 12), 'installed standalone font data');
  Check((Data.Bytes[0] = 0) and (Data.Bytes[1] = 1) and (Data.Bytes[2] = 0) and
    (Data.Bytes[3] = 0), 'installed TrueType file header');
  Font := InstalledFont('Guppy HarfBuzz B1 nonexistent font family');
  Check(Font.IsError, 'unknown installed font family rejected');
end;

procedure ProbeCubic(Funcs: THbDrawFuncs; DrawData: Pointer; State: PHbDrawState;
  C1X, C1Y, C2X, C2Y, X, Y: Single; UserData: Pointer); cdecl;
begin
  PBoolean(DrawData)^ := (Funcs = nil) and (DrawData = UserData) and
    (State.PathOpen = 1) and (State.CurrentY = -1.25) and
    (C1X = 2.5) and (C1Y = -3.5) and (C2X = 4.5) and (C2Y = 5.5) and (X = -6.5) and (Y = 7.5);
end;

procedure TestAbi(const AProbePath: string);
type
  TCount = function: UInt32; cdecl;
  TValue = function(Index: UInt32): UInt32; cdecl;
  TCallback = procedure(Callback: THbDrawCubicFunc; Data: Pointer); cdecl;
  TFeatureAlignment = record Pad: Byte; Value: THbFeature end;
  TInfoAlignment = record Pad: Byte; Value: THbGlyphInfo end;
  TPositionAlignment = record Pad: Byte; Value: THbGlyphPosition end;
  TDrawAlignment = record Pad: Byte; Value: THbDrawState end;
  TVariationAlignment = record Pad: Byte; Value: THbVariation end;
  TExtentsAlignment = record Pad: Byte; Value: THbFontExtents end;
var
  Count: TCount;
  Value: TValue;
  Callback: TCallback;
  Feature: TFeatureAlignment;
  Info: TInfoAlignment;
  Position: TPositionAlignment;
  Draw: TDrawAlignment;
  Variation: TVariationAlignment;
  Extents: TExtentsAlignment;
begin
  var Load := TGpHarfBuzz.Load(AProbePath);
  Check(Load.IsError and (Load.Error.Code = gpHbMissingExport), 'missing export reason');
  Check(GetModuleHandleW(PChar(ExtractFileName(AProbePath))) = 0, 'rejected DLL unloaded');
  var Module := LoadLibraryExW(PChar(AProbePath), 0, $00000800);
  Check(Module <> 0, 'load Win64 C ABI probe');
  try
    @Count := GetProcAddress(Module, 'gp_hb_abi_count');
    @Value := GetProcAddress(Module, 'gp_hb_abi_value');
    @Callback := GetProcAddress(Module, 'gp_hb_abi_callback');
    Check(Assigned(Count) and Assigned(Value) and Assigned(Callback), 'C ABI probe exports');

    var Expected := TArray<UInt32>.Create(GpHarfBuzzMajor, GpHarfBuzzMinor, GpHarfBuzzMicro,
      HbMemoryModeDuplicate, SizeOf(THbBool), SizeOf(THbFace),
      SizeOf(THbFeature), NativeUInt(@Feature.Value) - NativeUInt(@Feature),
      NativeUInt(@Feature.Value.Finish) - NativeUInt(@Feature.Value),
      SizeOf(THbGlyphInfo), NativeUInt(@Info.Value) - NativeUInt(@Info),
      NativeUInt(@Info.Value.Cluster) - NativeUInt(@Info.Value),
      NativeUInt(@Info.Value.Reserved2) - NativeUInt(@Info.Value),
      SizeOf(THbGlyphPosition), NativeUInt(@Position.Value) - NativeUInt(@Position),
      NativeUInt(@Position.Value.XOffset) - NativeUInt(@Position.Value),
      NativeUInt(@Position.Value.Reserved) - NativeUInt(@Position.Value),
      SizeOf(THbDrawState), NativeUInt(@Draw.Value) - NativeUInt(@Draw),
      NativeUInt(@Draw.Value.CurrentY) - NativeUInt(@Draw.Value),
      NativeUInt(@Draw.Value.Reserved[0]) - NativeUInt(@Draw.Value),
      SizeOf(THbVariation), NativeUInt(@Variation.Value) - NativeUInt(@Variation),
      NativeUInt(@Variation.Value.Value) - NativeUInt(@Variation.Value),
      SizeOf(THbFontExtents), NativeUInt(@Extents.Value) - NativeUInt(@Extents),
      NativeUInt(@Extents.Value.LineGap) - NativeUInt(@Extents.Value),
      NativeUInt(@Extents.Value.Reserved[8]) - NativeUInt(@Extents.Value),
      HbDirectionLtr, HbDirectionRtl, HbDirectionTtb, HbDirectionBtt,
      HbGlyphFlagUnsafeToBreak, SizeOf(THbLanguage));
    Check(Count() = UInt32(Length(Expected)), 'C ABI value count');
    for var I := 0 to High(Expected) do
      Check(Value(I) = Expected[I], Format('C ABI value %d', [I]));
    var Called := False;
    Callback(ProbeCubic, @Called);
    Check(Called, 'C ABI drawing callback arguments');
    Writeln('HARFBUZZ C ABI: ', Length(Expected), ' values and cubic callback');
  finally
    FreeLibrary(Module);
  end;
end;

type
  PDrawCheck = ^TDrawCheck;
  TDrawCheck = record
    Moves, Closes, Releases: Integer;
  end;

procedure DrawMove(Funcs: THbDrawFuncs; DrawData: Pointer; State: PHbDrawState;
  X, Y: Single; UserData: Pointer); cdecl;
begin
  if (Funcs <> nil) and (State <> nil) and (DrawData = UserData) then
    Inc(PDrawCheck(DrawData).Moves);
end;

procedure DrawClose(Funcs: THbDrawFuncs; DrawData: Pointer; State: PHbDrawState;
  UserData: Pointer); cdecl;
begin
  if (Funcs <> nil) and (State <> nil) and (State.PathOpen <> 0) and (DrawData = UserData) then
    Inc(PDrawCheck(DrawData).Closes);
end;

procedure ReleaseDraw(Data: Pointer); cdecl;
begin
  Inc(PDrawCheck(Data).Releases);
end;

procedure TestDraw(const AApi: TGpHarfBuzzApi; AFont: THbFont; AGlyph: UInt32);
begin
  var Draw := Default(TDrawCheck);
  var Funcs := AApi.DrawFuncsCreate();
  try
    AApi.DrawFuncsSetMoveTo(Funcs, DrawMove, @Draw, ReleaseDraw);
    AApi.DrawFuncsSetClosePath(Funcs, DrawClose, @Draw, nil);
    AApi.FontDrawGlyph(AFont, AGlyph, Funcs, @Draw);
    Check((Draw.Moves > 0) and (Draw.Moves = Draw.Closes), 'OpenType glyph drawing callbacks');
  finally
    AApi.DrawFuncsDestroy(Funcs);
  end;
  Check(Draw.Releases = 1, 'drawing callback data released once');
end;

procedure TestFixtureShape(const AFace: IGpHarfBuzzFace);
const
  ExpectedGlyphs: array[0..2] of UInt32 = (5, 3, 4);
  ExpectedAdvances: array[0..2] of Int32 = (723, 250, 241);
begin
  var Api := AFace.Api;
  Check(Api.FaceGetUpem(AFace.Handle) = 1000, 'fixture design units');
  var Font := Api.FontCreate(AFace.Handle);
  try
    Api.OtFontSetFuncs(Font);
    Api.FontSetScale(Font, 1000, 1000);
    var Buffer := Api.BufferCreate();
    try
      var Text: UnicodeString := #$2026 + ' .';
      Api.BufferAddUtf16(Buffer, System.PWord(PChar(Text)), Length(Text), 0, Length(Text));
      Api.BufferGuessSegmentProperties(Buffer);
      Api.Shape(Font, Buffer, nil, 0);
      Check(Api.BufferAllocationSuccessful(Buffer) <> 0, 'shaping buffer allocation succeeded');
      var InfoCount, PositionCount: UInt32;
      var Info := Api.BufferGetGlyphInfos(Buffer, InfoCount);
      var Position := Api.BufferGetGlyphPositions(Buffer, PositionCount);
      Check((InfoCount = 3) and (PositionCount = 3) and (Info <> nil) and (Position <> nil),
        'three shaped glyphs and positions');
      for var I := 0 to High(ExpectedGlyphs) do
      begin
        Check((Info.Codepoint = ExpectedGlyphs[I]) and (Info.Cluster = UInt32(I)) and
          (Position.XAdvance = ExpectedAdvances[I]), Format('fixture glyph and advance %d', [I]));
        Inc(Info);
        Inc(Position);
      end;
      TestDraw(Api, Font, ExpectedGlyphs[0]);
    finally
      Api.BufferDestroy(Buffer);
    end;
  finally
    Api.FontDestroy(Font);
  end;
end;

procedure TestNativeFaces(const ADllPath, AFixture: string);
begin
  var Load := TGpHarfBuzz.Load(ADllPath);
  Check(Load.IsOk, 'load pinned HarfBuzz: ' + Load.Error.Message);
  var LibraryRef := Load.Value;
  Load := Default(TGpResult<IGpHarfBuzzLibrary, TGpHarfBuzzError>);
  var Data := TFile.ReadAllBytes(AFixture);
  var Invalid := TGpHarfBuzz.OpenFace(LibraryRef, Data, 2);
  Check(Invalid.IsError and (Invalid.Error.Code = gpHbInvalidFaceIndex), 'face index past collection');
  Invalid := TGpHarfBuzz.OpenFace(LibraryRef, Data, $10000);
  Check(Invalid.IsError and (Invalid.Error.Code = gpHbInvalidFaceIndex), 'named instance rejected as face index');
  Invalid := TGpHarfBuzz.OpenFace(LibraryRef, TBytes.Create(1, 2, 3, 4), 0);
  Check(Invalid.IsError and (Invalid.Error.Code = gpHbInvalidFont), 'malformed font rejected');

  var Installed := InstalledFont('Cambria Math');
  Check(Installed.IsOk, 'installed collection Cambria Math: ' + Installed.Error.Message);
  var InstalledData := Installed.Value;
  Check(InstalledData.FaceIndex > 0, 'DirectWrite returned a nonzero collection index');
  var InstalledFace := TGpHarfBuzz.OpenFace(LibraryRef, InstalledData.Bytes, InstalledData.FaceIndex);
  Check(InstalledFace.IsOk, 'open the resolved installed collection member');
  InstalledFace := Default(TGpResult<IGpHarfBuzzFace, TGpHarfBuzzError>);
  Writeln('HARFBUZZ installed collection Cambria Math: face ', InstalledData.FaceIndex);

  var Opened := TGpHarfBuzz.OpenFace(LibraryRef, Data, 1);
  Check(Opened.IsOk, 'open pinned memory face: ' + Opened.Error.Message);
  var Face := Opened.Value;
  Opened := Default(TGpResult<IGpHarfBuzzFace, TGpHarfBuzzError>);
  FillChar(Data[0], Length(Data), 0);
  Data := nil;
  LibraryRef := nil;
  Check(GetModuleHandleW(PChar(ExtractFileName(ADllPath))) <> 0, 'face retains DLL');
  TestFixtureShape(Face);
  Face := nil;
  Check(GetModuleHandleW(PChar(ExtractFileName(ADllPath))) = 0, 'last face releases DLL');
  Writeln('HARFBUZZ memory collection shaped and outlined after releasing the input');
end;

procedure RunTests;
begin
  TestFallback;
  TestInstalledFont;
  if GetEnvironmentVariable('GP_HB_B1_REQUIRED') <> '1' then
    Writeln('SKIP HarfBuzz native B1: run run-harfbuzz-b1.ps1 to require it')
  else
  begin
    var Probe := GetEnvironmentVariable('GP_HB_B1_PROBE');
    var Dll := GetEnvironmentVariable('GP_HB_B1_DLL');
    var Fixture := GetEnvironmentVariable('GP_HB_B1_FIXTURE');
    Check((Probe <> '') and (Dll <> '') and (Fixture <> ''), 'required HarfBuzz test inputs');
    TestAbi(Probe);
    TestNativeFaces(Dll, Fixture);
  end;
  TestPositionedRuns;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    RunTests;
    Writeln('GpTextHarfBuzzTests PASS');
  except
    on E: Exception do
    begin
      Writeln('FAIL ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
