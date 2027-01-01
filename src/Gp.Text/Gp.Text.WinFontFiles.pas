{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Text.WinFontFiles;

interface

uses
  System.SysUtils, Winapi.D2D1, Gp.Base;

type
  TGpFontFileData = record
    Bytes: TBytes;
    FaceIndex: UInt32;
  end;

  TGpWinFontFiles = record
    class function DecodeWebFont(const ABytes: TBytes): TBytes; static;
    class function ResolveInstalled(const AFamily: string; AWeight: DWRITE_FONT_WEIGHT;
      AStretch: DWRITE_FONT_STRETCH; AStyle: DWRITE_FONT_STYLE):
      TGpResult<TGpFontFileData, TGpError>; static;
    class function ReadFace(const AFace: IDWriteFontFace):
      TGpResult<TGpFontFileData, TGpError>; static;
  end;

implementation

uses
  Winapi.Windows;

type
  TFontFileResult = TGpResult<TGpFontFileData, TGpError>;
  TGpUnpackFontFile = function(AFactory: Pointer; AContainer: Cardinal; AData: Pointer;
    ASize: Cardinal; out AStream: IDWriteFontFileStream): HRESULT; stdcall;
  TGpDWriteFactory5Slots = array[0..47] of Pointer;
  PGpDWriteFactory5Slots = ^TGpDWriteFactory5Slots;

class function TGpWinFontFiles.DecodeWebFont(const ABytes: TBytes): TBytes;
const
  Factory5: TGUID = '{958DB99A-BE2A-4F09-AF7D-65189803D1D3}';
  MaxDecodedSize = 64 * 1024 * 1024;
begin
  Result := nil;
  if Length(ABytes) < 4 then Exit;
  var Container: Cardinal;
  if (ABytes[0] = Ord('w')) and (ABytes[1] = Ord('O')) and (ABytes[2] = Ord('F')) then
    case ABytes[3] of
      Ord('F'): Container := 1;
      Ord('2'): Container := 2;
    else Exit;
    end
  else
    Exit(ABytes);
  if Length(ABytes) < 20 then Exit;
  var Expanded := (Cardinal(ABytes[16]) shl 24) or (Cardinal(ABytes[17]) shl 16) or
    (Cardinal(ABytes[18]) shl 8) or ABytes[19];
  if (Expanded = 0) or (Expanded > MaxDecodedSize) then Exit;
  var Factory: IUnknown;
  if Failed(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, Factory5, Factory)) then Exit;
  // Delphi's DirectWrite headers stop before IDWriteFactory5::UnpackFontFile.
  var Slots := PGpDWriteFactory5Slots(PPointer(Pointer(Factory))^);
  var Unpack: TGpUnpackFontFile;
  Pointer(Unpack) := Slots^[47];
  var Stream: IDWriteFontFileStream;
  if Failed(Unpack(Pointer(Factory), Container, @ABytes[0], Length(ABytes), Stream)) or
    (Stream = nil) then Exit;
  var Size: UInt64 := 0;
  if Failed(Stream.GetFileSize(Size)) or (Size = 0) or (Size > MaxDecodedSize) then Exit;
  var Fragment, Context: Pointer;
  if Failed(Stream.ReadFileFragment(Fragment, 0, Size, Context)) then Exit;
  try
    SetLength(Result, Integer(Size));
    Move(Fragment^, Result[0], Integer(Size));
  finally
    Stream.ReleaseFileFragment(Context);
  end;
end;

function FontFileError(AStatus: HRESULT; const AMessage: string): TFontFileResult;
begin
  Result := TFontFileResult.Err(TGpError.Create(TGpStatus(AStatus), AMessage));
end;

class function TGpWinFontFiles.ResolveInstalled(const AFamily: string; AWeight: DWRITE_FONT_WEIGHT;
  AStretch: DWRITE_FONT_STRETCH; AStyle: DWRITE_FONT_STYLE): TGpResult<TGpFontFileData, TGpError>;
begin
  if (AFamily = '') or (Pos(#0, AFamily) <> 0) then
    Exit(FontFileError(E_INVALIDARG, 'Expected an installed font family name'));
  var Unknown: IUnknown;
  var Status := DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, IID_IDWriteFactory, Unknown);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to create DirectWrite factory'));
  var Factory: IDWriteFactory;
  Status := Unknown.QueryInterface(IID_IDWriteFactory, Factory);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to query DirectWrite factory'));
  var Collection: IDWriteFontCollection;
  Status := Factory.GetSystemFontCollection(Collection, True);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to read system font collection'));

  var Index: UInt32 := 0;
  var Exists: BOOL := False;
  Status := Collection.FindFamilyName(PChar(AFamily), Index, Exists);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to look up font family: ' + AFamily));
  if not Exists then
    Exit(FontFileError(HRESULT($80070002), 'Font family not installed: ' + AFamily));

  var Family: IDWriteFontFamily;
  Status := Collection.GetFontFamily(Index, Family);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to read font family: ' + AFamily));
  var Font: IDWriteFont;
  Status := Family.GetFirstMatchingFont(AWeight, AStretch, AStyle, Font);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to match font in family: ' + AFamily));
  var Face: IDWriteFontFace;
  Status := Font.CreateFontFace(Face);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to open installed font face: ' + AFamily));
  Result := ReadFace(Face);
end;

class function TGpWinFontFiles.ReadFace(const AFace: IDWriteFontFace):
  TGpResult<TGpFontFileData, TGpError>;
begin
  if AFace = nil then
    Exit(FontFileError(E_INVALIDARG, 'Expected a DirectWrite font face'));
  if AFace.GetSimulations <> DWRITE_FONT_SIMULATIONS_NONE then
    Exit(FontFileError(E_NOTIMPL, 'Simulated font faces cannot be represented by font bytes'));
  if not (AFace.GetType in [DWRITE_FONT_FACE_TYPE_CFF, DWRITE_FONT_FACE_TYPE_TRUETYPE,
      DWRITE_FONT_FACE_TYPE_TRUETYPE_COLLECTION]) then
    Exit(FontFileError(E_NOTIMPL, 'Expected a single-file OpenType face'));

  var FileCount: UInt32 := 1;
  var FontFile: IDWriteFontFile;
  var Status := AFace.GetFiles(FileCount, FontFile);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to get DirectWrite font file'));
  if (FileCount <> 1) or (FontFile = nil) then
    Exit(FontFileError(E_NOTIMPL, 'Expected one DirectWrite font file'));
  var Key: Pointer := nil;
  var KeySize: UInt32 := 0;
  Status := FontFile.GetReferenceKey(Key, KeySize);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to get font file reference key'));
  var Loader: IDWriteFontFileLoader;
  Status := FontFile.GetLoader(Loader);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to get DirectWrite font file loader'));
  var Stream: IDWriteFontFileStream;
  Status := Loader.CreateStreamFromKey(Key, KeySize, Stream);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to open DirectWrite font stream'));

  var ByteCount: UInt64 := 0;
  Status := Stream.GetFileSize(ByteCount);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to get DirectWrite font file size'));
  if (ByteCount = 0) or (ByteCount > High(Integer)) then
    Exit(FontFileError(E_INVALIDARG, 'Font size is outside the supported range'));
  var Data: TGpFontFileData;
  try
    SetLength(Data.Bytes, Integer(ByteCount));
  except
    on EOutOfMemory do
      Exit(FontFileError(E_OUTOFMEMORY, 'Unable to allocate font bytes'));
  end;
  var Fragment: Pointer := nil;
  var Context: Pointer := nil;
  Status := Stream.ReadFileFragment(Fragment, 0, ByteCount, Context);
  if Failed(Status) then
    Exit(FontFileError(Status, 'Unable to read DirectWrite font stream'));
  try
    Move(Fragment^, Data.Bytes[0], Integer(ByteCount));
  finally
    Stream.ReleaseFileFragment(Context);
  end;
  Data.FaceIndex := AFace.GetIndex;
  Result := TFontFileResult.Ok(Data);
end;

end.
