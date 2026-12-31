{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Text.HarfBuzz;

interface

uses
  System.SysUtils, Gp.Base, Gp.HarfBuzz.Api;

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
  end;

implementation

uses
  Winapi.Windows;

type
  TGpHarfBuzzLibrary = class(TInterfacedObject, IGpHarfBuzzLibrary)
  private
    FModule: HMODULE;
    FApi: TGpHarfBuzzApi;
  public
    destructor Destroy; override;
    function Api: TGpHarfBuzzApi;
  end;

  TGpHarfBuzzFace = class(TInterfacedObject, IGpHarfBuzzFace)
  private
    FLibrary: IGpHarfBuzzLibrary;
    FFace: THbFace;
  public
    destructor Destroy; override;
    function Handle: THbFace;
    function Api: TGpHarfBuzzApi;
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
    @Functions.FaceCount := Resolve('hb_face_count');
    @Functions.FaceCreate := Resolve('hb_face_create');
    @Functions.FaceDestroy := Resolve('hb_face_destroy');
    @Functions.FaceMakeImmutable := Resolve('hb_face_make_immutable');
    @Functions.FaceGetGlyphCount := Resolve('hb_face_get_glyph_count');
    @Functions.FaceGetUpem := Resolve('hb_face_get_upem');
    @Functions.FontCreate := Resolve('hb_font_create');
    @Functions.FontDestroy := Resolve('hb_font_destroy');
    @Functions.FontSetScale := Resolve('hb_font_set_scale');
    @Functions.OtFontSetFuncs := Resolve('hb_ot_font_set_funcs');
    @Functions.BufferCreate := Resolve('hb_buffer_create');
    @Functions.BufferDestroy := Resolve('hb_buffer_destroy');
    @Functions.BufferAllocationSuccessful := Resolve('hb_buffer_allocation_successful');
    @Functions.BufferAddUtf16 := Resolve('hb_buffer_add_utf16');
    @Functions.BufferGuessSegmentProperties := Resolve('hb_buffer_guess_segment_properties');
    @Functions.BufferGetGlyphInfos := Resolve('hb_buffer_get_glyph_infos');
    @Functions.BufferGetGlyphPositions := Resolve('hb_buffer_get_glyph_positions');
    @Functions.Shape := Resolve('hb_shape');
    @Functions.DrawFuncsCreate := Resolve('hb_draw_funcs_create');
    @Functions.DrawFuncsDestroy := Resolve('hb_draw_funcs_destroy');
    @Functions.DrawFuncsSetMoveTo := Resolve('hb_draw_funcs_set_move_to_func');
    @Functions.DrawFuncsSetLineTo := Resolve('hb_draw_funcs_set_line_to_func');
    @Functions.DrawFuncsSetQuadraticTo := Resolve('hb_draw_funcs_set_quadratic_to_func');
    @Functions.DrawFuncsSetCubicTo := Resolve('hb_draw_funcs_set_cubic_to_func');
    @Functions.DrawFuncsSetClosePath := Resolve('hb_draw_funcs_set_close_path_func');
    @Functions.FontDrawGlyph := Resolve('hb_font_draw_glyph');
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
      var FaceObject := TGpHarfBuzzFace.Create;
      FaceObject.FLibrary := ALibrary;
      FaceObject.FFace := Face;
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
