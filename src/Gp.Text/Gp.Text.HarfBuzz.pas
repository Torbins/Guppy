{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Text.HarfBuzz;

interface

uses
  System.SysUtils, Gp.Base, Gp.Text, Gp.HarfBuzz.Api;

type
  TGpHarfBuzzIssue = (gpHbInvalidPath, gpHbDllNotFound, gpHbLoadFailed,
    gpHbMissingExport, gpHbWrongVersion, gpHbInvalidFont, gpHbInvalidFaceIndex,
    gpHbBlobFailed, gpHbNoLibrary);

  TGpHarfBuzzError = record
    Code: TGpHarfBuzzIssue;
    Message: string;
    NativeCode: UInt32;
    class function Create(ACode: TGpHarfBuzzIssue; const AMessage: string;
      ANativeCode: UInt32 = 0): TGpHarfBuzzError; static;
  end;

  IGpHarfBuzzLibrary = interface
    function Api: TGpHarfBuzzApi;
  end;

  IGpHarfBuzzFace = interface
    ['{F69DD551-A980-410B-A081-B4912371D203}']
    // Borrowed immutable face and API, valid while this interface is retained.
    function Handle: THbFace;
    function Api: TGpHarfBuzzApi;
  end;

  TGpHarfBuzz = record
    // Takes a trusted, absolute local DLL path; never searches PATH.
    class function Load(const ADllPath: string):
      TGpResult<IGpHarfBuzzLibrary, TGpHarfBuzzError>; static;
    class function OpenFace(const ALibrary: IGpHarfBuzzLibrary; const ABytes: TBytes;
      AFaceIndex: UInt32): TGpResult<IGpHarfBuzzFace, TGpHarfBuzzError>; static;
    class function InstalledFontLookup(const ALibrary: IGpHarfBuzzLibrary): TGpPositionedFontLookup; static;
    class function MemoryFontOpener(const ALibrary: IGpHarfBuzzLibrary): TGpMemoryFontOpener; static;
  end;

implementation

uses
  System.Character, System.Math, System.Generics.Collections, Winapi.Windows, Winapi.D2D1,
  Gp.Types, Gp.Unicode, Gp.Text.WinFontFiles;

type
  TGpHarfBuzzLibrary = class(TInterfacedObject, IGpHarfBuzzLibrary)
  private
    FModule: HMODULE;
    FApi: TGpHarfBuzzApi;
  public
    destructor Destroy; override;
    function Api: TGpHarfBuzzApi;
  end;

  IGpInstalledFontLookup = interface
    function Find(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper;
  end;

  TGpInstalledFontLookup = class(TInterfacedObject, IGpInstalledFontLookup)
  private
    FLibrary: IGpHarfBuzzLibrary;
    FFaces: TDictionary<string, IGpPositionedTextShaper>;
  public
    constructor Create(const ALibrary: IGpHarfBuzzLibrary);
    destructor Destroy; override;
    function Find(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper;
  end;

  TGpHarfBuzzFace = class(TInterfacedObject, IGpPositionedFontFace, IGpPositionedTextShaper,
    IGpHarfBuzzFace, IGpPositionedOutlineSink, IGpGlyphMaskFace)
  private
    FLibrary: IGpHarfBuzzLibrary;
    FFace: THbFace;
    FCollectionIndex: UInt32;
    FGrayscaleMasks: Boolean;
    function CreateFont(AScale: Int32; const AVariations: TArray<TGpFontVariation>): THbFont;
  public
    destructor Destroy; override;
    function Handle: THbFace;
    function Api: TGpHarfBuzzApi;
    function CollectionIndex: UInt32;
    function CanUseGrayscaleMasks: Boolean;
    function Shape(const ARequest: TGpPositionedTextRequest): TGpResult<TGpPositionedGlyphRun, TGpError>;
    function TryOutlines(const ARun: TGpPositionedGlyphRun; out AOutlines: TArray<TGpGlyphOutline>): Boolean;
  end;

class function TGpHarfBuzzError.Create(ACode: TGpHarfBuzzIssue;
  const AMessage: string; ANativeCode: UInt32): TGpHarfBuzzError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
  Result.NativeCode := ANativeCode;
end;

destructor TGpHarfBuzzLibrary.Destroy;
begin
  FreeLibrary(FModule);
  inherited;
end;

function TGpHarfBuzzLibrary.Api: TGpHarfBuzzApi;
begin
  Result := FApi;
end;

destructor TGpHarfBuzzFace.Destroy;
begin
  var Functions := Api;
  Functions.FaceDestroy(FFace);
  inherited;
end;

function TGpHarfBuzzFace.Handle: THbFace;
begin
  Result := FFace;
end;

function TGpHarfBuzzFace.Api: TGpHarfBuzzApi;
begin
  Result := FLibrary.Api;
end;

function TGpHarfBuzzFace.CollectionIndex: UInt32;
begin
  Result := FCollectionIndex;
end;

function TGpHarfBuzzFace.CanUseGrayscaleMasks: Boolean;
begin
  Result := FGrayscaleMasks;
end;

function HasOnlyMonochromeTables(const AApi: TGpHarfBuzzApi; AFace: THbFace): Boolean;
const
  ColorTags: array[0..4] of UInt32 = ($434F4C52, $53564720, $43424454, $73626978, $45424454);
begin
  if not Assigned(AApi.FaceReferenceTable) or not Assigned(AApi.BlobGetLength) then Exit(False);
  for var Tag in ColorTags do
  begin
    var Blob := AApi.FaceReferenceTable(AFace, Tag);
    try
      if AApi.BlobGetLength(Blob) > 0 then Exit(False);
    finally
      AApi.BlobDestroy(Blob);
    end;
  end;
  Result := True;
end;

const
  HbDirections: array[TGpTextDirection] of Int32 =
    (0, HbDirectionLtr, HbDirectionRtl, HbDirectionTtb, HbDirectionBtt);
  CssSubpixels = 64;

function SplitsSurrogate(const AText: UnicodeString; AOffset: Integer): Boolean;
begin
  Result := (AOffset > 0) and (AOffset < Length(AText)) and
    TGpUnicode.IsHighSurrogate(AText[AOffset]) and TGpUnicode.IsLowSurrogate(AText[AOffset + 1]);
end;

function ValidateShapeRequest(const ARequest: TGpPositionedTextRequest): string;
begin
  var TextLength := Length(ARequest.Text);
  if (ARequest.TextStart < 0) or (ARequest.TextStart > TextLength) or
     (ARequest.TextLength < 0) or (ARequest.TextLength > TextLength - ARequest.TextStart) then
    Exit('Invalid UTF-16 shaping range');
  if SplitsSurrogate(ARequest.Text, ARequest.TextStart) or
     SplitsSurrogate(ARequest.Text, ARequest.TextStart + ARequest.TextLength) then
    Exit('Shaping range splits a surrogate pair');
  if IsNan(ARequest.SizePx) or IsInfinite(ARequest.SizePx) or
     (ARequest.SizePx < 0) or (ARequest.SizePx > High(Int32) / CssSubpixels) then
    Exit('Font size is outside the supported range');
  for var C in ARequest.Language do
    if not CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '-']) then
      Exit('Language must be a BCP 47 tag');
  for var Feature in ARequest.Features do
    if (Feature.Start > Feature.Finish) or (Feature.Start > UInt32(TextLength)) or
       ((Feature.Finish <> High(UInt32)) and (Feature.Finish > UInt32(TextLength))) then
      Exit('Invalid OpenType feature range');
  for var Variation in ARequest.Variations do
    if IsNan(Variation.Value) or IsInfinite(Variation.Value) then
      Exit('OpenType variation must be finite');
  Result := '';
end;

function TGpHarfBuzzFace.CreateFont(AScale: Int32; const AVariations: TArray<TGpFontVariation>): THbFont;
begin
  var Variations: TArray<THbVariation>;
  SetLength(Variations, Length(AVariations));
  for var I := 0 to High(Variations) do
  begin
    Variations[I].Tag := AVariations[I].Tag;
    Variations[I].Value := AVariations[I].Value;
  end;
  var Functions := Api;
  Result := Functions.FontCreate(FFace);
  if Functions.FontGetFace(Result) <> FFace then
  begin
    Functions.FontDestroy(Result);
    Exit(nil);
  end;
  Functions.OtFontSetFuncs(Result);
  Functions.FontSetScale(Result, AScale, AScale);
  Functions.FontSetVariations(Result, PHbVariation(Pointer(Variations)), Length(Variations));
end;

type
  PGpOutlineBuilder = ^TGpOutlineBuilder;
  TGpOutlineBuilder = record
    Start: TGpPointF;
    Contours: TList<TGpGlyphContour>;
    Segments: TList<TGpGlyphSegment>;
    Failed: Boolean;
  end;

function DrawPoint(X, Y: Single): TGpPointF; inline;
begin
  Result := TGpPointF.Create(X / CssSubpixels, -(Y / CssSubpixels));
end;

procedure OutlineMove(Funcs: THbDrawFuncs; Data: Pointer; State: PHbDrawState;
  X, Y: Single; UserData: Pointer); cdecl;
begin
  PGpOutlineBuilder(Data).Start := DrawPoint(X, Y);
end;

procedure OutlineLine(Funcs: THbDrawFuncs; Data: Pointer; State: PHbDrawState;
  X, Y: Single; UserData: Pointer); cdecl;
begin
  var Builder := PGpOutlineBuilder(Data);
  if Builder.Failed then Exit;
  try
    var Segment := Default(TGpGlyphSegment);
    Segment.Finish := DrawPoint(X, Y);
    Builder.Segments.Add(Segment);
  except
    Builder.Failed := True;
  end;
end;

procedure OutlineCubic(Funcs: THbDrawFuncs; Data: Pointer; State: PHbDrawState;
  C1X, C1Y, C2X, C2Y, X, Y: Single; UserData: Pointer); cdecl;
begin
  var Builder := PGpOutlineBuilder(Data);
  if Builder.Failed then Exit;
  try
    var Segment: TGpGlyphSegment;
    Segment.Finish := DrawPoint(X, Y);
    Segment.Control1 := DrawPoint(C1X, C1Y);
    Segment.Control2 := DrawPoint(C2X, C2Y);
    Segment.Cubic := True;
    Builder.Segments.Add(Segment);
  except
    Builder.Failed := True;
  end;
end;

procedure OutlineClose(Funcs: THbDrawFuncs; Data: Pointer; State: PHbDrawState;
  UserData: Pointer); cdecl;
begin
  var Builder := PGpOutlineBuilder(Data);
  if Builder.Failed then Exit;
  try
    var Contour: TGpGlyphContour;
    Contour.Start := Builder.Start;
    Contour.Segments := Builder.Segments.ToArray;
    Builder.Contours.Add(Contour);
    Builder.Segments.Clear;
  except
    Builder.Failed := True;
  end;
end;

function TGpHarfBuzzFace.TryOutlines(const ARun: TGpPositionedGlyphRun;
  out AOutlines: TArray<TGpGlyphOutline>): Boolean;
begin
  AOutlines := nil;
  var Face: IGpPositionedFontFace := Self;
  if (ARun.Face <> Face) or IsNan(ARun.SizePx) or IsInfinite(ARun.SizePx) or
     (ARun.SizePx < 0) or (ARun.SizePx > High(Int32) / CssSubpixels) then
    Exit(False);
  var Functions := Api;
  var Font := CreateFont(Int32(Round(ARun.SizePx * CssSubpixels)), ARun.Variations);
  if Font = nil then
    Exit(False);
  var Draw := Functions.DrawFuncsCreate();
  var Builder := Default(TGpOutlineBuilder);
  try
    Builder.Contours := TList<TGpGlyphContour>.Create;
    Builder.Segments := TList<TGpGlyphSegment>.Create;
    Functions.DrawFuncsSetMoveTo(Draw, OutlineMove, nil, nil);
    Functions.DrawFuncsSetLineTo(Draw, OutlineLine, nil, nil);
    Functions.DrawFuncsSetCubicTo(Draw, OutlineCubic, nil, nil);
    Functions.DrawFuncsSetClosePath(Draw, OutlineClose, nil, nil);
    var Outlines: TArray<TGpGlyphOutline>;
    SetLength(Outlines, Length(ARun.Glyphs));
    for var I := 0 to High(ARun.Glyphs) do
    begin
      if (Functions.FontDrawGlyphOrFail(Font, ARun.Glyphs[I].Id, Draw, @Builder) = 0) or Builder.Failed then
        Exit(False);
      Outlines[I] := Builder.Contours.ToArray;
      Builder.Contours.Clear;
    end;
    AOutlines := Outlines;
    Result := True;
  finally
    Builder.Segments.Free;
    Builder.Contours.Free;
    Functions.DrawFuncsDestroy(Draw);
    Functions.FontDestroy(Font);
  end;
end;

function TGpHarfBuzzFace.Shape(const ARequest: TGpPositionedTextRequest):
  TGpResult<TGpPositionedGlyphRun, TGpError>;
type
  TShapeResult = TGpResult<TGpPositionedGlyphRun, TGpError>;
begin
  var Problem := ValidateShapeRequest(ARequest);
  if Problem <> '' then
    Exit(TShapeResult.Err(TGpError.Create(GpStatusInvalidArgument, Problem)));
  var Functions := Api;
  var Scale := Int32(Round(ARequest.SizePx * CssSubpixels));
  var Variations := Copy(ARequest.Variations);
  var Font := CreateFont(Scale, Variations);
  if Font = nil then
    Exit(TShapeResult.Err(TGpError.Create(GpStatusError, 'Unable to create HarfBuzz font')));
  try
    var Buffer := Functions.BufferCreate();
    try
      if ARequest.Text <> '' then
        Functions.BufferAddUtf16(Buffer, System.PWord(PChar(ARequest.Text)), Length(ARequest.Text),
          ARequest.TextStart, ARequest.TextLength);
      if ARequest.Direction <> gtdAuto then
        Functions.BufferSetDirection(Buffer, HbDirections[ARequest.Direction]);
      if ARequest.Script <> 0 then
        Functions.BufferSetScript(Buffer, Functions.ScriptFromIso15924Tag(ARequest.Script));
      var Language := UTF8String(ARequest.Language);
      if Language = '' then
        Language := 'und';
      Functions.BufferSetLanguage(Buffer, Functions.LanguageFromString(PAnsiChar(Language), Length(Language)));
      Functions.BufferGuessSegmentProperties(Buffer);
      if Functions.BufferAllocationSuccessful(Buffer) = 0 then
        Exit(TShapeResult.Err(TGpError.Create(GpStatusError, 'Unable to allocate HarfBuzz buffer')));

      var Features: TArray<THbFeature>;
      SetLength(Features, Length(ARequest.Features));
      for var I := 0 to High(Features) do
      begin
        Features[I].Tag := ARequest.Features[I].Tag;
        Features[I].Value := ARequest.Features[I].Value;
        Features[I].Start := ARequest.Features[I].Start;
        Features[I].Finish := ARequest.Features[I].Finish;
      end;
      var Shapers: array[0..1] of PAnsiChar;
      Shapers[0] := 'ot';
      Shapers[1] := nil;
      if (Functions.ShapeFull(Font, Buffer, PHbFeature(Pointer(Features)), Length(Features),
        @Shapers[0]) = 0) or (Functions.BufferAllocationSuccessful(Buffer) = 0) then
        Exit(TShapeResult.Err(TGpError.Create(GpStatusError, 'OpenType shaping failed')));

      var Run: TGpPositionedGlyphRun;
      Run.Face := Self;
      Run.Text := ARequest.Text;
      Run.TextStart := ARequest.TextStart;
      Run.TextLength := ARequest.TextLength;
      Run.SizePx := Scale / CssSubpixels;
      Run.Variations := Variations;
      var Direction := Functions.BufferGetDirection(Buffer);
      case Direction of
        HbDirectionLtr: Run.Direction := gtdLeftToRight;
        HbDirectionRtl: Run.Direction := gtdRightToLeft;
        HbDirectionTtb: Run.Direction := gtdTopToBottom;
        HbDirectionBtt: Run.Direction := gtdBottomToTop;
      else
        Exit(TShapeResult.Err(TGpError.Create(GpStatusError, 'Invalid shaped text direction')));
      end;
      var Extents: THbFontExtents;
      Functions.FontGetExtentsForDirection(Font, Direction, Extents);
      Run.Metrics.Ascent := Extents.Ascender / CssSubpixels;
      Run.Metrics.Descent := -(Extents.Descender / CssSubpixels);
      Run.Metrics.LineGap := Extents.LineGap / CssSubpixels;

      var InfoCount, PositionCount: UInt32;
      var Info := Functions.BufferGetGlyphInfos(Buffer, InfoCount);
      var Position := Functions.BufferGetGlyphPositions(Buffer, PositionCount);
      if (InfoCount <> PositionCount) or (InfoCount > UInt32(High(Integer))) or
         ((InfoCount <> 0) and ((Info = nil) or (Position = nil))) then
        Exit(TShapeResult.Err(TGpError.Create(GpStatusError, 'Invalid HarfBuzz glyph array')));
      SetLength(Run.Glyphs, Integer(InfoCount));
      for var I := 0 to High(Run.Glyphs) do
      begin
        Run.Glyphs[I].Id := Info.Codepoint;
        Run.Glyphs[I].Cluster := Info.Cluster;
        Run.Glyphs[I].Advance := TGpPointF.Create(Position.XAdvance / CssSubpixels,
          -(Position.YAdvance / CssSubpixels));
        Run.Glyphs[I].Offset := TGpPointF.Create(Position.XOffset / CssSubpixels,
          -(Position.YOffset / CssSubpixels));
        Run.Glyphs[I].UnsafeToBreak := (Functions.GlyphInfoGetGlyphFlags(Info) and HbGlyphFlagUnsafeToBreak) <> 0;
        Inc(Info);
        Inc(Position);
      end;
      Result := TShapeResult.Ok(Run);
    finally
      Functions.BufferDestroy(Buffer);
    end;
  finally
    Functions.FontDestroy(Font);
  end;
end;

constructor TGpInstalledFontLookup.Create(const ALibrary: IGpHarfBuzzLibrary);
begin
  inherited Create;
  FLibrary := ALibrary;
  FFaces := TDictionary<string, IGpPositionedTextShaper>.Create;
end;

destructor TGpInstalledFontLookup.Destroy;
begin
  FFaces.Free;
  inherited Destroy;
end;

function TGpInstalledFontLookup.Find(const AFamily: string;
  const ARequest: TGpFontRequest): IGpPositionedTextShaper;
const
  Styles: array[TGpFontStyleKind] of DWRITE_FONT_STYLE =
    (DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STYLE_ITALIC, DWRITE_FONT_STYLE_OBLIQUE);
  StretchPct: array[1..9] of Double = (50, 62.5, 75, 87.5, 100, 112.5, 125, 150, 200);
  CacheLimit = 32;
begin
  var Stretch := Ord(DWRITE_FONT_STRETCH_NORMAL);
  for var I := Low(StretchPct) to High(StretchPct) do
    if Abs(StretchPct[I] - ARequest.StretchPct) < Abs(StretchPct[Stretch] - ARequest.StretchPct) then
      Stretch := I;
  var Weight := EnsureRange(ARequest.Weight, 1, 999);
  var Style := Styles[ARequest.Style];
  var Key := UpperCase(AFamily) + #0 + IntToStr(Weight) + ':' + IntToStr(Stretch) + ':' + IntToStr(Ord(Style));
  if FFaces.TryGetValue(Key, Result) then
    Exit;
  Result := nil;
  var FileResult := TGpWinFontFiles.ResolveInstalled(AFamily, DWRITE_FONT_WEIGHT(Weight),
    DWRITE_FONT_STRETCH(Stretch), Style);
  if not FileResult.IsError then
  begin
    var Data := FileResult.Value;
    var Face := TGpHarfBuzz.OpenFace(FLibrary, Data.Bytes, Data.FaceIndex);
    if not Face.IsError then
      Supports(Face.Value, IGpPositionedTextShaper, Result);
  end;
  if FFaces.Count = CacheLimit then
    FFaces.Clear;
  FFaces.Add(Key, Result);
end;

class function TGpHarfBuzz.InstalledFontLookup(const ALibrary: IGpHarfBuzzLibrary): TGpPositionedFontLookup;
begin
  if ALibrary = nil then
    Exit(nil);
  var Lookup: IGpInstalledFontLookup := TGpInstalledFontLookup.Create(ALibrary);
  Result :=
    function(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper
    begin
      Result := Lookup.Find(AFamily, ARequest);
    end;
end;

class function TGpHarfBuzz.MemoryFontOpener(const ALibrary: IGpHarfBuzzLibrary): TGpMemoryFontOpener;
begin
  var LibraryRef := ALibrary;
  Result :=
    function(const ABytes: TBytes): IGpPositionedTextShaper
    begin
      Result := nil;
      var Face := OpenFace(LibraryRef, TGpWinFontFiles.DecodeWebFont(ABytes), 0);
      if Face.IsOk then
        Supports(Face.Value, IGpPositionedTextShaper, Result);
    end;
end;

class function TGpHarfBuzz.Load(const ADllPath: string):
  TGpResult<IGpHarfBuzzLibrary, TGpHarfBuzzError>;
type
  TLoadResult = TGpResult<IGpHarfBuzzLibrary, TGpHarfBuzzError>;
const
  SearchDllLoadDir = $00000100;
  SearchSystem32 = $00000800;
var
  Module: HMODULE;
  Missing: string;

  function Resolve(const AName: UTF8String): Pointer;
  begin
    Result := GetProcAddress(Module, PAnsiChar(AName));
    if (Result = nil) and (Missing = '') then
      Missing := string(AName);
  end;

begin
  if (Length(ADllPath) < 4) or not CharInSet(ADllPath[1], ['A'..'Z', 'a'..'z']) or
     (ADllPath[2] <> ':') or not CharInSet(ADllPath[3], ['\', '/']) or
     (Pos(#0, ADllPath) <> 0) then
    Exit(TLoadResult.Err(TGpHarfBuzzError.Create(gpHbInvalidPath, 'Expected an absolute local DLL path')));
  Module := LoadLibraryExW(PChar(ADllPath), 0, SearchDllLoadDir or SearchSystem32);
  if Module = 0 then
  begin
    var Code := GetLastError;
    if ((Code = ERROR_FILE_NOT_FOUND) or (Code = ERROR_PATH_NOT_FOUND) or
        (Code = ERROR_MOD_NOT_FOUND)) and not FileExists(ADllPath) then
      Exit(TLoadResult.Err(TGpHarfBuzzError.Create(gpHbDllNotFound, ADllPath, Code)));
    Exit(TLoadResult.Err(TGpHarfBuzzError.Create(gpHbLoadFailed, ADllPath, Code)));
  end;
  try
    var Functions: TGpHarfBuzzApi;
    @Functions.Version := Resolve('hb_version');
    @Functions.BlobCreateOrFail := Resolve('hb_blob_create_or_fail');
    @Functions.BlobDestroy := Resolve('hb_blob_destroy');
    @Functions.BlobGetLength := GetProcAddress(Module, 'hb_blob_get_length');
    @Functions.FaceCount := Resolve('hb_face_count');
    @Functions.FaceCreate := Resolve('hb_face_create');
    @Functions.FaceDestroy := Resolve('hb_face_destroy');
    @Functions.FaceMakeImmutable := Resolve('hb_face_make_immutable');
    @Functions.FaceGetGlyphCount := Resolve('hb_face_get_glyph_count');
    @Functions.FaceGetUpem := Resolve('hb_face_get_upem');
    @Functions.FaceReferenceTable := GetProcAddress(Module, 'hb_face_reference_table');
    @Functions.FontCreate := Resolve('hb_font_create');
    @Functions.FontDestroy := Resolve('hb_font_destroy');
    @Functions.FontGetFace := Resolve('hb_font_get_face');
    @Functions.FontSetScale := Resolve('hb_font_set_scale');
    @Functions.FontSetVariations := Resolve('hb_font_set_variations');
    @Functions.FontGetExtentsForDirection := Resolve('hb_font_get_extents_for_direction');
    @Functions.OtFontSetFuncs := Resolve('hb_ot_font_set_funcs');
    @Functions.BufferCreate := Resolve('hb_buffer_create');
    @Functions.BufferDestroy := Resolve('hb_buffer_destroy');
    @Functions.BufferAllocationSuccessful := Resolve('hb_buffer_allocation_successful');
    @Functions.BufferAddUtf16 := Resolve('hb_buffer_add_utf16');
    @Functions.BufferGuessSegmentProperties := Resolve('hb_buffer_guess_segment_properties');
    @Functions.BufferSetDirection := Resolve('hb_buffer_set_direction');
    @Functions.BufferGetDirection := Resolve('hb_buffer_get_direction');
    @Functions.BufferSetScript := Resolve('hb_buffer_set_script');
    @Functions.BufferSetLanguage := Resolve('hb_buffer_set_language');
    @Functions.ScriptFromIso15924Tag := Resolve('hb_script_from_iso15924_tag');
    @Functions.LanguageFromString := Resolve('hb_language_from_string');
    @Functions.BufferGetGlyphInfos := Resolve('hb_buffer_get_glyph_infos');
    @Functions.BufferGetGlyphPositions := Resolve('hb_buffer_get_glyph_positions');
    @Functions.GlyphInfoGetGlyphFlags := Resolve('hb_glyph_info_get_glyph_flags');
    @Functions.Shape := Resolve('hb_shape');
    @Functions.ShapeFull := Resolve('hb_shape_full');
    @Functions.DrawFuncsCreate := Resolve('hb_draw_funcs_create');
    @Functions.DrawFuncsDestroy := Resolve('hb_draw_funcs_destroy');
    @Functions.DrawFuncsSetMoveTo := Resolve('hb_draw_funcs_set_move_to_func');
    @Functions.DrawFuncsSetLineTo := Resolve('hb_draw_funcs_set_line_to_func');
    @Functions.DrawFuncsSetQuadraticTo := Resolve('hb_draw_funcs_set_quadratic_to_func');
    @Functions.DrawFuncsSetCubicTo := Resolve('hb_draw_funcs_set_cubic_to_func');
    @Functions.DrawFuncsSetClosePath := Resolve('hb_draw_funcs_set_close_path_func');
    @Functions.FontDrawGlyph := Resolve('hb_font_draw_glyph');
    @Functions.FontDrawGlyphOrFail := Resolve('hb_font_draw_glyph_or_fail');
    if Missing <> '' then
      Exit(TLoadResult.Err(TGpHarfBuzzError.Create(gpHbMissingExport, Missing)));
    var Major, Minor, Micro: UInt32;
    Functions.Version(Major, Minor, Micro);
    if (Major <> GpHarfBuzzMajor) or (Minor <> GpHarfBuzzMinor) or (Micro <> GpHarfBuzzMicro) then
      Exit(TLoadResult.Err(TGpHarfBuzzError.Create(gpHbWrongVersion,
        Format('Expected HarfBuzz %d.%d.%d, got %d.%d.%d',
          [GpHarfBuzzMajor, GpHarfBuzzMinor, GpHarfBuzzMicro, Major, Minor, Micro]))));

    var LibraryObject := TGpHarfBuzzLibrary.Create;
    LibraryObject.FApi := Functions;
    LibraryObject.FModule := Module;
    Module := 0;
    Result := TLoadResult.Ok(LibraryObject);
  finally
    if Module <> 0 then
      FreeLibrary(Module);
  end;
end;

class function TGpHarfBuzz.OpenFace(const ALibrary: IGpHarfBuzzLibrary; const ABytes: TBytes;
  AFaceIndex: UInt32): TGpResult<IGpHarfBuzzFace, TGpHarfBuzzError>;
type
  TFaceResult = TGpResult<IGpHarfBuzzFace, TGpHarfBuzzError>;
begin
  if ALibrary = nil then
    Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbNoLibrary, 'HarfBuzz is unavailable')));
  if (Length(ABytes) = 0) or (Length(ABytes) >= $80000000) then
    Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbInvalidFont, 'Invalid font byte length')));

  var Functions := ALibrary.Api;
  var Blob := Functions.BlobCreateOrFail(PAnsiChar(@ABytes[0]), UInt32(Length(ABytes)),
    HbMemoryModeDuplicate, nil, nil);
  if Blob = nil then
    Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbBlobFailed, 'Unable to copy font bytes')));
  try
    var Count := Functions.FaceCount(Blob);
    if Count = 0 then
      Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbInvalidFont, 'No OpenType faces in font data')));
    // HarfBuzz uses the upper 16 bits for named instances, not collection members.
    if (AFaceIndex >= Count) or (AFaceIndex > $FFFF) then
      Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbInvalidFaceIndex, 'Face index outside font collection')));
    var Face := Functions.FaceCreate(Blob, AFaceIndex);
    try
      if (Face = nil) or (Functions.FaceGetGlyphCount(Face) = 0) then
        Exit(TFaceResult.Err(TGpHarfBuzzError.Create(gpHbInvalidFont, 'Face has no usable glyphs')));
      Functions.FaceMakeImmutable(Face);
      var GrayscaleMasks := HasOnlyMonochromeTables(Functions, Face);
      var FaceObject := TGpHarfBuzzFace.Create;
      FaceObject.FLibrary := ALibrary;
      FaceObject.FFace := Face;
      FaceObject.FCollectionIndex := AFaceIndex;
      FaceObject.FGrayscaleMasks := GrayscaleMasks;
      Face := nil;
      Result := TFaceResult.Ok(FaceObject);
    finally
      if Face <> nil then
        Functions.FaceDestroy(Face);
    end;
  finally
    Functions.BlobDestroy(Blob);
  end;
end;

end.
