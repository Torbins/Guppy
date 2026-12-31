{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Text.Positioned.Tests;

interface

procedure TestPositionedRuns;

implementation

uses
  System.SysUtils, System.IOUtils, System.JSON, System.Math,
  Gp.Base, Gp.Text, Gp.Text.HarfBuzz;

procedure Check(ACondition: Boolean; const AName: string);
begin
  if not ACondition then
    raise Exception.Create(AName);
end;

function Direction(const AName: string): TGpTextDirection;
begin
  if AName = '' then
    Exit(gtdAuto);
  if AName = 'ltr' then
    Exit(gtdLeftToRight);
  if AName = 'rtl' then
    Exit(gtdRightToLeft);
  if AName = 'ttb' then
    Exit(gtdTopToBottom);
  if AName = 'btt' then
    Exit(gtdBottomToTop);
  raise Exception.Create('Unknown direction in shaping test: ' + AName);
end;

function Tag(const AText: string): UInt32;
begin
  if AText = '' then
    Exit(0);
  Check(Length(AText) = 4, 'OpenType tag length');
  Result := 0;
  for var C in AText do
    Result := (Result shl 8) or Ord(C);
end;

function OpenShaper(const ALibrary: IGpHarfBuzzLibrary; const ACase: TJSONObject): IGpPositionedTextShaper;
begin
  var Bytes := TFile.ReadAllBytes(ACase.GetValue<string>('font'));
  var Opened := TGpHarfBuzz.OpenFace(ALibrary, Bytes, ACase.GetValue<UInt32>('faceIndex'));
  Check(Opened.IsOk, 'Open oracle font: ' + Opened.Error.Message);
  Check(Supports(Opened.Value, IGpPositionedTextShaper, Result), 'Face exposes optional positioned shaper');
end;

function TestOracleCase(const ALibrary: IGpHarfBuzzLibrary; const ACase: TJSONObject): TGpPositionedGlyphRun;
begin
  var Name := ACase.GetValue<string>('name');
  var Shaper := OpenShaper(ALibrary, ACase);
  var Request := Default(TGpPositionedTextRequest);
  Request.Text := ACase.GetValue<string>('text');
  Request.TextStart := ACase.GetValue<Integer>('start');
  Request.TextLength := ACase.GetValue<Integer>('length');
  Request.SizePx := ACase.GetValue<Integer>('scale') / 64;
  Request.Direction := Direction(ACase.GetValue<string>('direction'));
  Request.Script := Tag(ACase.GetValue<string>('script'));
  Request.Language := ACase.GetValue<string>('language');
  var FeatureFinish := ACase.GetValue<UInt32>('featureFinish');
  if FeatureFinish <> 0 then
  begin
    SetLength(Request.Features, 1);
    Request.Features[0].Tag := Tag('liga');
    Request.Features[0].Value := 0;
    Request.Features[0].Start := ACase.GetValue<UInt32>('featureStart');
    Request.Features[0].Finish := FeatureFinish;
  end;
  var Weight := ACase.GetValue<Integer>('weight');
  if Weight <> 0 then
  begin
    SetLength(Request.Variations, 1);
    Request.Variations[0].Tag := Tag('wght');
    Request.Variations[0].Value := Weight;
  end;

  var Shaped := Shaper.Shape(Request);
  Check(Shaped.IsOk, Name + ': ' + Shaped.Error.Message);
  var Run := Shaped.Value;
  Check((Run.Text = Request.Text) and (Run.TextStart = Request.TextStart) and
    (Run.TextLength = Request.TextLength) and (Run.SizePx = Request.SizePx), Name + ': run source and size');
  var Face: IGpPositionedFontFace := Shaper;
  Check((Run.Face = Face) and (Run.Face.CollectionIndex = ACase.GetValue<UInt32>('faceIndex')),
    Name + ': face identity');
  Check(Run.Direction = Direction(ACase.GetValue<string>('expectedDirection')), Name + ': direction');
  Check(Length(Run.Variations) = Length(Request.Variations), Name + ': variation count');
  if Weight <> 0 then
  begin
    Request.Variations[0].Value := 100;
    Check((Run.Variations[0].Tag = Tag('wght')) and (Run.Variations[0].Value = Weight),
      Name + ': run owns variation settings');
  end;

  var Expected := ACase.GetValue<TJSONArray>('glyphs');
  Check(Length(Run.Glyphs) = Expected.Count, Name + ': glyph count');
  for var I := 0 to Expected.Count - 1 do
  begin
    var Glyph := Run.Glyphs[I];
    var ExpectedGlyph := Expected.Items[I] as TJSONObject;
    var LabelText := Format('%s glyph %d', [Name, I]);
    Check(Glyph.Id = ExpectedGlyph.GetValue<UInt32>('id'), LabelText + ': ID');
    Check(Glyph.Cluster = ExpectedGlyph.GetValue<UInt32>('cluster'), LabelText + ': UTF-16 cluster');
    Check((Glyph.Advance.X * 64 = ExpectedGlyph.GetValue<Integer>('ax')) and
      (Glyph.Advance.Y * 64 = ExpectedGlyph.GetValue<Integer>('ay')), LabelText + ': advance');
    Check((Glyph.Offset.X * 64 = ExpectedGlyph.GetValue<Integer>('dx')) and
      (Glyph.Offset.Y * 64 = ExpectedGlyph.GetValue<Integer>('dy')), LabelText + ': offset');
    Check(Glyph.UnsafeToBreak = ((ExpectedGlyph.GetValue<Integer>('flags') and 1) <> 0),
      LabelText + ': unsafe-to-break');
  end;
  Writeln('HARFBUZZ B2 ', Name, ': ', Length(Run.Glyphs), ' glyphs match hb-shape');
  Result := Run;
end;

procedure TestRunReuse(const ARun: TGpPositionedGlyphRun);
begin
  var Shaper: IGpPositionedTextShaper;
  Check(Supports(ARun.Face, IGpPositionedTextShaper, Shaper), 'Run retained its shaper');

  var Request := Default(TGpPositionedTextRequest);
  Request.SizePx := ARun.SizePx * 2;
  var Shaped := Shaper.Shape(Request);
  Check(Shaped.IsOk, 'Empty shaping request: ' + Shaped.Error.Message);
  var Empty := Shaped.Value;
  Check((Length(Empty.Glyphs) = 0) and (Empty.Direction = gtdLeftToRight) and
    (Abs(Empty.Metrics.Ascent - ARun.Metrics.Ascent * 2) <= 1 / 64) and
    (Abs(Empty.Metrics.Descent - ARun.Metrics.Descent * 2) <= 1 / 64), 'Empty run and scaled metrics');

  Request.Text := 'ffi';
  Request.TextLength := 3;
  Request.SizePx := 0;
  Shaped := Shaper.Shape(Request);
  Check(Shaped.IsOk, 'Shape at zero CSS size');
  var Zero := Shaped.Value;
  Check((Zero.SizePx = 0) and (Length(Zero.Glyphs) = 1) and
    (Zero.Glyphs[0].Advance.X = 0), 'Zero CSS size preserves glyphs without advance');

  Request.Text := #$DBC5#$DF23 + 'a';
  Request.TextStart := 1;
  Request.TextLength := 1;
  Shaped := Shaper.Shape(Request);
  Check(Shaped.IsError and (Shaped.Error.Code = GpStatusInvalidArgument), 'Reject split surrogate');
  Request.TextStart := 0;
  Request.TextLength := 4;
  Shaped := Shaper.Shape(Request);
  Check(Shaped.IsError and (Shaped.Error.Code = GpStatusInvalidArgument), 'Reject out-of-bounds slice');
  Request.TextLength := Length(Request.Text);
  Request.SizePx := Infinity;
  Shaped := Shaper.Shape(Request);
  Check(Shaped.IsError and (Shaped.Error.Code = GpStatusInvalidArgument), 'Reject infinite scale');
end;

procedure TestPositionedRuns;
begin
  if GetEnvironmentVariable('GP_HB_B2_REQUIRED') <> '1' then
  begin
    Writeln('SKIP HarfBuzz native B2: run run-harfbuzz-b2.ps1 to require it');
    Exit;
  end;

  var DllPath := GetEnvironmentVariable('GP_HB_B2_DLL');
  var Manifest := GetEnvironmentVariable('GP_HB_B2_ORACLE');
  Check((DllPath <> '') and (Manifest <> ''), 'required positioned run test inputs');
  var Loaded := TGpHarfBuzz.Load(DllPath);
  Check(Loaded.IsOk, 'Load oracle HarfBuzz DLL: ' + Loaded.Error.Message);
  var LibraryRef := Loaded.Value;
  Loaded := Default(TGpResult<IGpHarfBuzzLibrary, TGpHarfBuzzError>);

  var Root := TJSONObject.ParseJSONValue(TFile.ReadAllText(Manifest, TEncoding.UTF8));
  try
    Check(Root is TJSONArray, 'Expected an hb-shape fixture array');
    var Cases := Root as TJSONArray;
    Check(Cases.Count = 10, 'Expected ten hb-shape cases');
    var Ligature := TestOracleCase(LibraryRef, Cases.Items[0] as TJSONObject);
    Check((Length(Ligature.Glyphs) = 1) and (Ligature.Glyphs[0].Id <> 0), 'ffi forms a ligature');
    Check((Ligature.Metrics.Ascent > 0) and (Ligature.Metrics.Descent > 0), 'Horizontal metrics');
    for var I := 1 to Cases.Count - 1 do
      TestOracleCase(LibraryRef, Cases.Items[I] as TJSONObject);
    LibraryRef := nil;
    TestRunReuse(Ligature);
  finally
    Root.Free;
  end;
end;

end.
