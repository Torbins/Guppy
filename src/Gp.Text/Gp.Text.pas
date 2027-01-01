{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Text;

// Gp.Text - fonts, segmentation, bidi and glyph shaping (Delphi-native).
// Staged MVP (step 38): font matching over an OS sink (WinGDI on Win64,
// see DEPENDENCIES.md), UAX #29 grapheme segmentation, staged UAX #14
// line breaking, staged UAX #9 bidi for single paragraphs, and glyph
// runs from the sink. No sink installed = degraded 0.5em fallback metrics.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, Gp.Unicode, Gp.Css, Gp.Types, Gp.Base;

type
  TGpCodepointRange = record
    Lo, Hi: Cardinal;
  end;

  TGpFontStyleKind = (gfsNormal, gfsItalic, gfsOblique);

  TGpFontFace = record
    Family: string;
    Weight: Integer; // 1..1000
    Style: TGpFontStyleKind;
    StretchPct: Double; // 100 = normal; staged 100 for GDI faces
    FaceId: Integer; // sink-specific; -1 for loaded custom faces
    IsCustom: Boolean; // from @font-face (38.d)
    SourceUrl: string;
    UnicodeRange: string;
    CodePointRanges: TGpCssUnicodeRange;
    Display: string;
    Rule: TGpCssAtRule;
  end;

  TGpFontRequest = record
    Families: TArray<string>;
    SizePx: Double;
    Weight: Integer;
    Style: TGpFontStyleKind;
    StretchPct: Double;
    MatchText: string;
  end;

  IGpFontSink = interface
    ['{8B7A3D21-5E64-4C2A-9B31-7D2F6A1C4E55}']
    function EnumerateFamilies: TArray<string>;
    function EnumerateFaces(const AFamily: string): TArray<TGpFontFace>;
    function GenericFamily(const AGeneric: string): string;
    function ShapeGlyphs(const AFace: TGpFontFace; const ASizePx: Double; const AText: UnicodeString;
      out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>): Boolean;
    function AddMemoryFont(const AData: TBytes; const AFamilyHint: string;
      const AWeight: Integer; const AStyle: TGpFontStyleKind): Boolean;
  end;

  IGpFontMetricsSink = interface
    ['{46B95E64-E938-41E5-9ED6-677DF4262CAF}']
    function FontMetrics(const AFace: TGpFontFace; const ASizePx: Double;
      out AAscent, ADescent: Double): Boolean;
  end;

  TGpGlyphRun = record
  private
    FWidth: Double;
  public
    Face: TGpFontFace;
    SizePx: Double;
    Text: UnicodeString;
    Glyphs: TArray<Word>;
    Advances: TArray<Double>; // px per UTF-16 code unit (staged)
    property Width: Double read FWidth;
  end;

  TGpTextDirection = (gtdAuto, gtdLeftToRight, gtdRightToLeft, gtdTopToBottom, gtdBottomToTop);

  TGpOpenTypeFeature = record
    Tag, Value: UInt32;
    // Half-open, absolute UTF-16 range. Use 0 and High(UInt32) for the whole run.
    Start, Finish: UInt32;
  end;

  TGpFontVariation = record
    Tag: UInt32;
    Value: Single;
  end;

  IGpPositionedFontFace = interface
    ['{395C18E8-854E-45EF-AB2B-3A2D0059F33D}']
    // The retained interface identifies this particular immutable face.
    function CollectionIndex: UInt32;
  end;

  IGpGlyphMaskFace = interface
    ['{895D3437-D750-42D9-80C2-BC6C98C3446E}']
    function CanUseGrayscaleMasks: Boolean;
  end;

  TGpPositionedTextRequest = record
    Text: UnicodeString;
    TextStart, TextLength: Integer; // zero-based UTF-16 range in Text; the rest is shaping context
    SizePx: Double;
    Direction: TGpTextDirection;
    Script: UInt32; // ISO 15924 tag, most significant byte first; zero guesses
    Language: string; // BCP 47; empty means undetermined
    Features: TArray<TGpOpenTypeFeature>;
    Variations: TArray<TGpFontVariation>;
  end;

  TGpPositionedGlyph = record
    Id: UInt32; // zero is the missing glyph
    Cluster: UInt32; // zero-based UTF-16 offset in the original Text
    Advance, Offset: TGpPointF; // CSS pixels, X right and Y down
    UnsafeToBreak: Boolean;
  end;

  TGpPositionedFontMetrics = record
    Ascent, Descent, LineGap: Double; // CSS pixels across the baseline, with positive descent
  end;

  TGpPositionedGlyphRun = record
    Face: IGpPositionedFontFace;
    Text: UnicodeString;
    TextStart, TextLength: Integer;
    SizePx: Double; // effective size used by the shaper
    Variations: TArray<TGpFontVariation>;
    Direction: TGpTextDirection;
    Metrics: TGpPositionedFontMetrics;
    Glyphs: TArray<TGpPositionedGlyph>; // visual order, including decreasing RTL clusters
  end;

  IGpPositionedTextShaper = interface(IGpPositionedFontFace)
    ['{E6CECC92-E5C2-4C70-A65D-9CB567871E47}']
    function Shape(const ARequest: TGpPositionedTextRequest): TGpResult<TGpPositionedGlyphRun, TGpError>;
  end;

  TGpGlyphSegment = record
    Finish, Control1, Control2: TGpPointF;
    Cubic: Boolean;
  end;

  TGpGlyphContour = record
    Start: TGpPointF;
    Segments: TArray<TGpGlyphSegment>;
  end;

  TGpGlyphOutline = TArray<TGpGlyphContour>;

  IGpPositionedOutlineSink = interface
    ['{A9FE013E-4E62-4B79-91E0-ECD507F97E47}']
    function TryOutlines(const ARun: TGpPositionedGlyphRun; out AOutlines: TArray<TGpGlyphOutline>): Boolean;
  end;

  TGpTextCluster = record
    Start, Finish: Integer; // UTF-16 offsets relative to the run
    FirstGlyph, GlyphCount: Integer; // indices into the visual glyph array
    Left, Right: Double;    // pen bounds relative to the baseline origin
    UnsafeToBreak: Boolean;
  end;

  TGpTextCaret = record
    Offset: Integer;
    X: Double;
  end;

  TGpPositionedText = record
    Request: TGpPositionedTextRequest;
    Shaper: IGpPositionedTextShaper;
    Run: TGpPositionedGlyphRun;
    Origins: TArray<TGpPointF>;
    Outlines: TArray<TGpGlyphOutline>;
    Clusters: TArray<TGpTextCluster>; // logical order
    Width: Double;
    function OffsetAt(AX: Double): Integer;
    function ClusterCarets(const ACluster: TGpTextCluster): TArray<TGpTextCaret>;
    function Slice(AFirst, ACount: Integer): TGpPositionedText;
    class function TryShape(const AShaper: IGpPositionedTextShaper;
      const ARequest: TGpPositionedTextRequest; out AText: TGpPositionedText): Boolean; static;
  end;

  TGpPositionedFontLookup = reference to function(const AFamily: string;
    const ARequest: TGpFontRequest): IGpPositionedTextShaper;
  TGpMemoryFontOpener = reference to function(const ABytes: TBytes): IGpPositionedTextShaper;
  TGpFontBlockLookup = reference to function(const ARequest: TGpFontRequest): Boolean;
  // None inherits the shared lookup; Some(nil) explicitly selects legacy shaping.
  TGpPositionedFontOverride = TGpOption<TGpPositionedFontLookup>;

  IGpFontOutlineSink = interface
    ['{71852C3F-6332-4760-A86F-6498B395A494}']
    function Outlines(const ARun: TGpGlyphRun): TArray<TGpGlyphOutline>;
  end;

  TGpFontLoadFunc = reference to function(const AUrl: string): TBytes;
  TGpFontResolveFunc = reference to function(const AUrl, ASheetUrl: string): string;

  TGpFontDatabase = class
  private
    FSink: IGpFontSink;
    FCustomFaces: TArray<TGpFontFace>;
    FSources: TArray<TArray<string>>;
    FLoaded: TArray<Boolean>;
    FPositionedFaces: TArray<IGpPositionedTextShaper>;
    FCompleted: TArray<Boolean>;
    FPositionedUrls: TArray<string>;
    function FacesForFamily(const AFamily, AText: string; AIncludePending: Boolean): TArray<TGpFontFace>;
  public
    constructor Create(const ASink: IGpFontSink);
    property Sink: IGpFontSink read FSink;
    function TryMatch(const ARequest: TGpFontRequest; out AFace: TGpFontFace;
      AIncludePending: Boolean = False): Boolean;
    procedure RegisterFontFaces(const ASheets: TArray<TGpCssStyleSheet>); overload;
    procedure RegisterFontFaces(const ASheets: TArray<TGpCssStyleSheet>; const AResolve: TGpFontResolveFunc;
      const AMedia: TGpMediaContext); overload;
    procedure LoadRegisteredFaces(const ALoadFunc: TGpFontLoadFunc; const AOpen: TGpMemoryFontOpener = nil;
      const APrevious: TGpFontDatabase = nil);
    function FindPositionedFace(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper;
    function RegisteredRule(AIndex: Integer): TGpCssAtRule;
    function RegisteredSources(AIndex: Integer): TArray<string>;
    function HasUnicodeSubsets: Boolean;
    function SameRegistrations(const AOther: TGpFontDatabase): Boolean;
    function BlocksText(const ARequest: TGpFontRequest; AElapsedMs: UInt64): Boolean;
    function AcceptsLateFace(AIndex: Integer; AElapsedMs: UInt64): Boolean;
    procedure SetPositionedFace(AIndex: Integer; const AUrl: string; const AShaper: IGpPositionedTextShaper);
    function RegisteredFaceCount: Integer;
    function IsRegisteredLoaded(const AIndex: Integer): Boolean;
  end;

  TGpTextEngine = class
  private
    FSink: IGpFontSink;
    FPositionedFonts: TGpPositionedFontLookup;
    FDatabase: TGpFontDatabase;
    class var FShared: TGpTextEngine;
    class var FOutlineEngine: TGpTextEngine;
    class var FFontSerial: UInt64;
    procedure SetSink(const ASink: IGpFontSink);
    function GetPositionedFonts: TGpPositionedFontLookup;
    procedure SetPositionedFonts(const ALookup: TGpPositionedFontLookup);
    function ResolvePositionedShapers(const AFont: TGpFontRequest): TArray<IGpPositionedTextShaper>;
    function MatchFace(const ARequest: TGpFontRequest; out AFace: TGpFontFace): Boolean;
  public
    destructor Destroy; override;
    class function Shared: TGpTextEngine; static;
    class function ForOutlines: TGpTextEngine; static;
    class procedure FreeShared; static;
    class function FontSerial: UInt64; static;
    // Call on the layout thread when an existing face lookup gains or replaces a face.
    class procedure NotifyFontsChanged; static;
    class procedure WithPositionedFontOverride(const AOverride: TGpPositionedFontOverride;
      const ALayout: TProc; AHasSubsets: Boolean = False; const ABlock: TGpFontBlockLookup = nil); static;
    class function TextBlocked(const ARequest: TGpFontRequest; const AText: string): Boolean; static;
    property Sink: IGpFontSink read FSink write SetSink;
    property PositionedFonts: TGpPositionedFontLookup read GetPositionedFonts write SetPositionedFonts;
    function HasSink: Boolean;
    property Database: TGpFontDatabase read FDatabase;
    function ShapeText(const ARequest: TGpFontRequest; const AText: UnicodeString): TGpGlyphRun;
    function TryLayoutPositioned(const ARequest: TGpFontRequest; const AText: UnicodeString;
      ADirection: TGpTextDirection; out ATextRun: TGpPositionedText): Boolean;
    function ItemizePositioned(const AFont: TGpFontRequest; const AText: TGpPositionedTextRequest):
      TArray<TGpPositionedText>;
    procedure FontMetrics(const ARequest: TGpFontRequest; out AAscent, ADescent: Double);
    class function ParseFamilyList(const AValue: string): TArray<string>; static;
    class function DefaultRequest: TGpFontRequest; static;
  end;

  // Windows GDI font sink (Win64): enumeration, glyph indices/advances
  // via GetGlyphIndicesW/GetCharWidth32W, memory fonts via
  // AddFontMemResourceEx. Oblique is indistinguishable from italic and
  // stretch is reported as normal (staged, see PLAN 38.a).
  TGpWinGdiFontSink = class(TInterfacedObject, IGpFontSink, IGpFontMetricsSink, IGpFontOutlineSink)
  private
    FMemoryFonts: TArray<NativeUInt>;
  public
    destructor Destroy; override;
    function EnumerateFamilies: TArray<string>;
    function EnumerateFaces(const AFamily: string): TArray<TGpFontFace>;
    function GenericFamily(const AGeneric: string): string;
    function ShapeGlyphs(const AFace: TGpFontFace; const ASizePx: Double; const AText: UnicodeString;
      out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>): Boolean;
    function FontMetrics(const AFace: TGpFontFace; const ASizePx: Double;
      out AAscent, ADescent: Double): Boolean;
    function Outlines(const ARun: TGpGlyphRun): TArray<TGpGlyphOutline>;
    function AddMemoryFont(const AData: TBytes; const AFamilyHint: string;
      const AWeight: Integer; const AStyle: TGpFontStyleKind): Boolean;
  end;

  TGpTextSegmenter = record
  public
    // UTF-16 offsets of boundaries (excluding 0 and Length)
    class function GraphemeBreaks(const AText: UnicodeString): TArray<Integer>; static;
    class function GraphemeClusters(const AText: UnicodeString): TArray<UnicodeString>; static;
    class function LineBreakOpportunities(const AText: UnicodeString): TArray<Integer>; static;
  end;

  TGpBidi = record
  public
    class function BaseDirection(const AText: UnicodeString): string; static; // 'ltr' | 'rtl'
    class function Levels(const AText: UnicodeString; const ABase: string = 'auto'): TArray<Integer>; static; // per code point
    class function Utf16Levels(const AText: UnicodeString; const ABase: string): TArray<Integer>; static;
    class function VisualOrder(const AText: UnicodeString; const ABase: string = 'auto'): UnicodeString; static;
  end;

implementation

uses
  System.Character, System.Math, System.NetEncoding, System.Generics.Collections, Winapi.Windows, Gp.UnicodeTables;

{$I GpTextBreakTables.inc}

// ---------- range lookup ----------

function InRanges(const ARanges: array of TGpCodepointRange; const ACP: Cardinal): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := High(ARanges);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if ACP < ARanges[Mid].Lo then
      Hi := Mid - 1
    else if ACP > ARanges[Mid].Hi then
      Lo := Mid + 1
    else
      Exit(True);
  end;
  Result := False;
end;

function InTable(const ATable: Integer; const ACP: Cardinal): Boolean;
// ATable: 0=Extend 1=SpacingMark 2=Prepend 3=ExtPict (staged selector)
begin
  case ATable of
    0: Result := InRanges(CGpTextExtendRanges, ACP);
    1: Result := InRanges(CGpTextSpacingMarkRanges, ACP);
    2: Result := InRanges(CGpTextPrependRanges, ACP);
  else
    Result := InRanges(CGpTextExtPictRanges, ACP);
  end;
end;

function AsciiLowerT(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Char(Ord(Result[I]) + 32);
end;

function TrimQuotes(const S: string): string;
var
  T: string;
begin
  T := Trim(S);
  if (Length(T) >= 2) and (((T[1] = '"') and (T[Length(T)] = '"')) or ((T[1] = '''') and (T[Length(T)] = ''''))) then
    Result := Copy(T, 2, Length(T) - 2)
  else
    Result := T;
end;

// ---------- code point helpers ----------

procedure SplitCodePoints(const AText: UnicodeString; out ACps: TArray<Cardinal>; out AOffsets: TArray<Integer>);
var
  I, N, CPIdx: Integer;
  CP: Cardinal;
begin
  N := Length(AText);
  SetLength(ACps, N);
  SetLength(AOffsets, N);
  I := 1;
  CPIdx := 0;
  while I <= N do
  begin
    AOffsets[CPIdx] := I - 1;
    if (I < N) and TGpUnicode.IsHighSurrogate(AText[I]) and TGpUnicode.IsLowSurrogate(AText[I + 1]) then
    begin
      CP := TGpUnicode.SurrogatePairToCodePoint(AText[I], AText[I + 1]);
      Inc(I, 2);
    end
    else
    begin
      CP := Ord(AText[I]);
      Inc(I);
    end;
    ACps[CPIdx] := CP;
    Inc(CPIdx);
  end;
  SetLength(ACps, CPIdx);
  SetLength(AOffsets, CPIdx);
end;

function IsNdCP(const ACP: Cardinal): Boolean;
begin
  if ACP <= $FFFF then
    Exit(TGpUnicode.IsDigit(Char(ACP)));
  Result := ((ACP >= $104A0) and (ACP <= $104A9)) or ((ACP >= $10D30) and (ACP <= $10D39)) or
    ((ACP >= $11066) and (ACP <= $1106F)) or ((ACP >= $110F0) and (ACP <= $110F9)) or
    ((ACP >= $11136) and (ACP <= $1113F)) or ((ACP >= $111D0) and (ACP <= $111D9)) or
    ((ACP >= $112F0) and (ACP <= $112F9)) or ((ACP >= $11450) and (ACP <= $11459)) or
    ((ACP >= $114D0) and (ACP <= $114D9)) or ((ACP >= $11650) and (ACP <= $11659)) or
    ((ACP >= $116C0) and (ACP <= $116C9)) or ((ACP >= $11730) and (ACP <= $11739)) or
    ((ACP >= $118E0) and (ACP <= $118E9)) or ((ACP >= $11950) and (ACP <= $11959)) or
    ((ACP >= $11C50) and (ACP <= $11C59)) or ((ACP >= $11D50) and (ACP <= $11D59)) or
    ((ACP >= $11DA0) and (ACP <= $11DA9)) or ((ACP >= $11F50) and (ACP <= $11F59)) or
    ((ACP >= $16A60) and (ACP <= $16A69)) or ((ACP >= $16AC0) and (ACP <= $16AC9)) or
    ((ACP >= $16B50) and (ACP <= $16B59)) or ((ACP >= $1D7CE) and (ACP <= $1D7FF)) or
    ((ACP >= $1E140) and (ACP <= $1E149)) or ((ACP >= $1E2F0) and (ACP <= $1E2F9)) or
    ((ACP >= $1E4F0) and (ACP <= $1E4F9));
end;

function IsLetterCP(const ACP: Cardinal): Boolean;
begin
  if ACP <= $FFFF then
    Exit(TGpUnicode.IsLetter(Char(ACP)));
  Result := ((ACP >= $10400) and (ACP <= $1044F)) or ((ACP >= $104B0) and (ACP <= $104FF)) or
    ((ACP >= $10530) and (ACP <= $1056F)) or ((ACP >= $10600) and (ACP <= $10736)) or
    ((ACP >= $10800) and (ACP <= $1083F)) or ((ACP >= $10A00) and (ACP <= $10AFF)) or
    ((ACP >= $10C80) and (ACP <= $10CBF)) or ((ACP >= $10D00) and (ACP <= $10D8F)) or
    ((ACP >= $11000) and (ACP <= $1107F)) or ((ACP >= $11080) and (ACP <= $110CF)) or
    ((ACP >= $11100) and (ACP <= $11145)) or ((ACP >= $11180) and (ACP <= $111FF)) or
    ((ACP >= $112B0) and (ACP <= $112FF)) or ((ACP >= $11400) and (ACP <= $1145F)) or
    ((ACP >= $11680) and (ACP <= $116AF)) or ((ACP >= $11800) and (ACP <= $1184F)) or
    ((ACP >= $11930) and (ACP <= $1194F)) or ((ACP >= $11C00) and (ACP <= $11C6F)) or
    ((ACP >= $11D00) and (ACP <= $11D5F)) or ((ACP >= $11F00) and (ACP <= $11F5F)) or
    ((ACP >= $1C800) and (ACP <= $1C89F)) or ((ACP >= $1D2C0) and (ACP <= $1D7CB)) or
    ((ACP >= $1E800) and (ACP <= $1E8DF)) or ((ACP >= $1E900) and (ACP <= $1E95F)) or
    ((ACP >= $1EE00) and (ACP <= $1EEFF)) or ((ACP >= $20000) and (ACP <= $2FA1F)) or
    ((ACP >= $30000) and (ACP <= $3134F));
end;

function IsExtendCP(const ACP: Cardinal): Boolean;
begin
  Result := (ACP = $200C) or InTable(0, ACP);
end;

// ---------- 38.b UAX #29 grapheme segmentation (staged subset) ----------

type
  TGpGcbClass = (gcbOther, gcbCR, gcbLF, gcbControl, gcbExtend, gcbZWJ,
    gcbRegionalIndicator, gcbPrepend, gcbSpacingMark,
    gcbHangulL, gcbHangulV, gcbHangulT, gcbHangulLV, gcbHangulLVT, gcbExtPict);

function GcbClassOf(const ACP: Cardinal): TGpGcbClass;
var
  HS: TGpUnicodeHangulSyllableType;
begin
  if ACP = $000D then
    Exit(gcbCR);
  if ACP = $000A then
    Exit(gcbLF);
  if ACP = $200D then
    Exit(gcbZWJ);
  HS := TGpUnicode.HangulSyllableTypeCodePoint(ACP);
  case HS of
    uhstLeadingJamo: Exit(gcbHangulL);
    uhstVowelJamo: Exit(gcbHangulV);
    uhstTrailingJamo: Exit(gcbHangulT);
    uhstSyllable:
      begin
        if ((ACP - $AC00) mod 28) = 0 then
          Exit(gcbHangulLV)
        else
          Exit(gcbHangulLVT);
      end;
  end;
  if IsExtendCP(ACP) then
    Exit(gcbExtend);
  if (ACP >= $1F1E6) and (ACP <= $1F1FF) then
    Exit(gcbRegionalIndicator);
  if InTable(2, ACP) then
    Exit(gcbPrepend);
  if InTable(1, ACP) then
    Exit(gcbSpacingMark);
  if (ACP < $20) or ((ACP >= $7F) and (ACP <= $9F)) or (ACP = $2028) or (ACP = $2029) then
    Exit(gcbControl);
  if InTable(3, ACP) then
    Exit(gcbExtPict);
  Result := gcbOther;
end;

class function TGpTextSegmenter.GraphemeBreaks(const AText: UnicodeString): TArray<Integer>;
var
  Cps: TArray<Cardinal>;
  Offsets: TArray<Integer>;
  Classes: TArray<TGpGcbClass>;
  I, K, CountRI, Count: Integer;
  P, C: TGpGcbClass;
  NoBreak: Boolean;
begin
  Result := nil;
  SplitCodePoints(AText, Cps, Offsets);
  if Length(Cps) = 0 then
    Exit;
  SetLength(Classes, Length(Cps));
  SetLength(Result, Length(Cps) - 1);
  Count := 0;
  for I := 0 to High(Cps) do
    Classes[I] := GcbClassOf(Cps[I]);
  for I := 1 to High(Cps) do
  begin
    P := Classes[I - 1];
    C := Classes[I];
    NoBreak := False;
    if (P = gcbCR) and (C = gcbLF) then
      NoBreak := True // GB3
    else if (P = gcbCR) or (P = gcbLF) or (P = gcbControl) then
      NoBreak := False // GB4
    else if (C = gcbCR) or (C = gcbLF) or (C = gcbControl) then
      NoBreak := False // GB5
    else if (P = gcbHangulL) and ((C = gcbHangulL) or (C = gcbHangulV) or (C = gcbHangulLV) or (C = gcbHangulLVT)) then
      NoBreak := True // GB6
    else if ((P = gcbHangulLV) or (P = gcbHangulV)) and ((C = gcbHangulV) or (C = gcbHangulT)) then
      NoBreak := True // GB7
    else if ((P = gcbHangulLVT) or (P = gcbHangulT)) and (C = gcbHangulT) then
      NoBreak := True // GB8
    else if (C = gcbExtend) or (C = gcbZWJ) then
      NoBreak := True // GB9
    else if C = gcbSpacingMark then
      NoBreak := True // GB9a
    else if P = gcbPrepend then
      NoBreak := True // GB9b
    else if (P = gcbZWJ) and (C = gcbExtPict) and (I >= 2) then
    begin
      // GB11: look back over Extend for an Extended_Pictographic
      K := I - 2;
      while (K >= 0) and (Classes[K] = gcbExtend) do
        Dec(K);
      if (K >= 0) and (Classes[K] = gcbExtPict) then
        NoBreak := True;
    end
    else if (P = gcbRegionalIndicator) and (C = gcbRegionalIndicator) then
    begin
      // GB12/13: no break after an odd number of RI in this cluster
      CountRI := 0;
      K := I - 1;
      while K >= 0 do
      begin
        if Classes[K] = gcbRegionalIndicator then
          Inc(CountRI)
        else if Classes[K] <> gcbExtend then
          Break;
        Dec(K);
      end;
      if (CountRI mod 2) = 1 then
        NoBreak := True;
    end;
    if not NoBreak then
    begin
      Result[Count] := Offsets[I];
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

class function TGpTextSegmenter.GraphemeClusters(const AText: UnicodeString): TArray<UnicodeString>;
var
  Breaks: TArray<Integer>;
  I, Start: Integer;
begin
  Result := nil;
  if AText = '' then
    Exit;
  Breaks := GraphemeBreaks(AText);
  Start := 1;
  for I := 0 to High(Breaks) do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Copy(AText, Start, Breaks[I] - Start + 1);
    Start := Breaks[I] + 1;
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := Copy(AText, Start, MaxInt);
end;

// ---------- 38.b UAX #14 line breaking (staged subset) ----------

type
  TGpLbClass = (lbBK, lbCR, lbLF, lbNL, lbSP, lbZW, lbWJ, lbGL, lbCL, lbCP,
    lbOP, lbQU, lbIS, lbSY, lbNU, lbAL, lbHL, lbPR, lbPO, lbBA, lbHY,
    lbNS, lbEX, lbCB, lbCM, lbID, lbH2, lbH3, lbJL, lbJV, lbJT, lbIN, lbSA, lbB2);

function InCpList(const ACP: Cardinal; const AList: TArray<Cardinal>): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(AList) do
    if AList[I] = ACP then
      Exit(True);
end;

function InCpRanges(const ACP: Cardinal; const AList: TArray<Cardinal>): Boolean;
// AList as flat Lo,Hi pairs
var
  I: Integer;
begin
  Result := False;
  for I := 0 to (Length(AList) div 2) - 1 do
    if (ACP >= AList[I * 2]) and (ACP <= AList[I * 2 + 1]) then
      Exit(True);
end;

function LbClassOf(const ACP: Cardinal): TGpLbClass;
var
  HS: TGpUnicodeHangulSyllableType;
begin
  // mandatory breaks and spaces first
  if ACP = $000D then Exit(lbCR);
  if ACP = $000A then Exit(lbLF);
  if ACP = $0085 then Exit(lbNL);
  if (ACP = $000B) or (ACP = $000C) or (ACP = $2028) or (ACP = $2029) then Exit(lbBK);
  if ACP = $0020 then Exit(lbSP);
  if ACP = $0009 then Exit(lbBA); // tabulation: BA in the 15.1 test data
  if ACP = $200B then Exit(lbZW);
  if (ACP = $2060) or (ACP = $FEFF) then Exit(lbWJ);
  if InCpList(ACP, [$00A0, $034F, $2007, $202F, $205F, $2004, $2005, $2006, $2008, $2009, $200A]) then Exit(lbGL);
  HS := TGpUnicode.HangulSyllableTypeCodePoint(ACP);
  case HS of
    uhstLeadingJamo: Exit(lbJL);
    uhstVowelJamo: Exit(lbJV);
    uhstTrailingJamo: Exit(lbJT);
    uhstSyllable:
      begin
        if ((ACP - $AC00) mod 28) = 0 then
          Exit(lbH2)
        else
          Exit(lbH3);
      end;
  end;
  if ACP = $FFFC then Exit(lbCB);
  if (ACP = $200D) or InRanges(CGpTextExtendRanges, ACP) then Exit(lbCM);
  if InCpRanges(ACP, [$30A1,$30A1, $30A3,$30A3, $30A5,$30A5, $30A7,$30A7, $30A9,$30A9,
      $30AB,$30AB, $30ED,$30ED, $30F5,$30F6, $3041,$3041, $3043,$3043, $3045,$3045,
      $3047,$3047, $3049,$3049, $31F0,$31FF, $FF65,$FF9F, $203C,$203C, $2044,$2044,
      $3005,$3005, $303B,$303B, $309B,$309E, $30FC,$30FC]) then Exit(lbNS);
  if InCpList(ACP, [$002D]) then Exit(lbHY);
  if ACP = $2014 then Exit(lbB2); // em dash: break before and after (LB17)
  if InCpRanges(ACP, [$2010,$2010, $2012,$2013, $00AD,$00AD, $058A,$058A, $05BE,$05BE,
      $1806,$1806, $2027,$2027, $FE31,$FE32, $FE58,$FE58, $FE63,$FE63, $FF0D,$FF0D, $00B7,$00B7]) then Exit(lbBA);
  if InCpRanges(ACP, [$2024,$2026]) then Exit(lbIN);
  if InCpList(ACP, [$0024, $00A2, $00A3, $00A4, $00A5, $058F, $060B, $07FE, $07FF, $09F2, $09F3,
      $09FB, $0AF1, $0BF9, $0E3F, $17DB, $002B, $2030, $2031, $FE69, $FF04, $FFE0, $FFE1, $FFE5, $FFE6]) and
     not InCpList(ACP, [$2030, $2031]) then Exit(lbPR);
  if InCpRanges(ACP, [$20A0,$20BF]) then Exit(lbPR);
  if InCpList(ACP, [$0025, $2030, $2031, $FE6A, $FF05]) then Exit(lbPO);
  if InCpList(ACP, [$FF09, $FF3D, $FF5D, $FF60]) then Exit(lbCP);
  if InCpList(ACP, [$0029, $005D, $007D]) then Exit(lbCL);
  if InCpRanges(ACP, [$3008,$3010, $3014,$3014, $3016,$3016, $3018,$3018, $301A,$301A, $301D,$301D]) then Exit(lbOP);
  if InCpRanges(ACP, [$3009,$3011, $3015,$3015, $3017,$3017, $3019,$3019, $301B,$301B, $301E,$301F]) then Exit(lbCL);
  if InCpRanges(ACP, [$FF08,$FF08, $FF3B,$FF3B, $FF5B,$FF5B, $FF5F,$FF5F, $FF62,$FF62,
      $0028,$0028, $005B,$005B, $007B,$007B, $2045,$2045, $2768,$2775]) then Exit(lbOP);
  if InCpList(ACP, [$0022, $0027, $00AB, $00BB, $2018, $2019, $201A, $201B, $201C, $201D, $201E, $201F, $2039, $203A]) then Exit(lbQU);
  if InCpList(ACP, [$002C, $002E, $003A, $003B, $FE50, $FE51, $FE54, $FF0C, $FF0E, $FF1A, $FF1B, $0387, $FE13, $FE55]) then Exit(lbIS);
  if InCpList(ACP, [$002F, $FF0F, $2044, $005C]) then Exit(lbSY);
  if InCpList(ACP, [$0021, $003F, $FF01, $FF1F, $FE56, $FE57]) then Exit(lbEX);
  // numbers (Nd) before letters
  var Cat := TGpUnicode.CategoryOfCodePoint(ACP);
  if IsNdCP(ACP) then
    Exit(lbNU);
  if ((ACP >= $0590) and (ACP <= $05FF)) or ((ACP >= $FB1D) and (ACP <= $FB4F)) then
    Exit(lbHL); // Hebrew letters block (staged: whole block)
  if InRanges(CGpTextExtPictRanges, ACP) then
    Exit(lbID); // emoji staged as ID for LB30b/breaks
  if InCpRanges(ACP, [$1100,$11FF, $2E80,$303E, $3040,$33FF, $3400,$4DBF, $4E00,$9FFF,
      $A000,$A48F, $F900,$FAFF, $FE30,$FE6B, $FF00,$FF60, $20000,$2FA1F, $1F300,$1FAFF,
      $16FE0,$16FE4, $1F000,$1F02F]) then Exit(lbID);
  // South Asian scripts: class SA (dictionary breaks in full UAX #14;
  // the untailored test breaks between SA letters by default)
  if InCpRanges(ACP, [$0E00,$0EFF, $1000,$109F, $17B4,$17D3, $1A00,$1A1F, $1A20,$1AAF,
      $1B00,$1B7F, $1B80,$1BBF, $1BC0,$1BFF, $1C40,$1C4F, $1C50,$1C7F, $1950,$19DF,
      $A800,$A82F, $A880,$A8FF, $A900,$A92F, $A930,$A95F, $A980,$A9DF, $AA00,$AA5F,
      $AA60,$AA7F, $AA80,$AADF, $11000,$1107F]) then Exit(lbSA);
  if IsLetterCP(ACP) then Exit(lbAL);
  if (Cat = TGpUnicodeCategory.ucNonSpacingMark) or (Cat = TGpUnicodeCategory.ucCombiningMark) or (Cat = TGpUnicodeCategory.ucEnclosingMark) then
    Exit(lbCM);
  Result := lbAL; // XX/AI and everything else: staged AL
end;

class function TGpTextSegmenter.LineBreakOpportunities(const AText: UnicodeString): TArray<Integer>;
var
  Cps: TArray<Cardinal>;
  Offsets: TArray<Integer>;
  Classes, RawClasses: TArray<TGpLbClass>;
  I, J, Count: Integer;
  P, C, PEff: TGpLbClass;
  NoBreak: Boolean;

  function PrevEff(const AIdx: Integer): TGpLbClass;
  var
    K: Integer;
  begin
    K := AIdx;
    while (K > 0) and (Classes[K] = lbSP) do
      Dec(K);
    Result := Classes[K];
  end;

begin
  Result := nil;
  SplitCodePoints(AText, Cps, Offsets);
  if Length(Cps) = 0 then
    Exit;
  SetLength(Classes, Length(Cps));
  SetLength(RawClasses, Length(Cps));
  SetLength(Result, Length(Cps) - 1);
  Count := 0;
  for I := 0 to High(Cps) do
    RawClasses[I] := LbClassOf(Cps[I]);
  for I := 0 to High(Cps) do
  begin
    Classes[I] := RawClasses[I];
    if Classes[I] = lbCM then
    begin
      // LB10: CM/ZWJ take the preceding base class (AL at breaks/spaces)
      if (I = 0) or (Classes[I - 1] in [lbBK, lbCR, lbLF, lbNL, lbSP, lbZW]) then
        Classes[I] := lbAL
      else
        Classes[I] := Classes[I - 1];
    end;
  end;
  for I := 1 to High(Cps) do
  begin
    P := Classes[I - 1];
    C := Classes[I];
    PEff := PrevEff(I - 1);
    NoBreak := False;
    // LB4-LB6 mandatory breaks
    if (P = lbCR) and (C = lbLF) then
      NoBreak := True
    else if (P = lbBK) or (P = lbCR) or (P = lbLF) or (P = lbNL) then
      NoBreak := False
    else if (C = lbBK) or (C = lbCR) or (C = lbLF) or (C = lbNL) then
      NoBreak := True // LB6: do not break before a hard break
    else if (C = lbSP) or (C = lbZW) then
      NoBreak := True // LB7
    else if (P = lbZW) or (PEff = lbZW) then
      NoBreak := False // LB8: break after ZW (even after spaces)
    else if RawClasses[I] = lbCM then
      NoBreak := not ((RawClasses[I - 1] = lbBK) or (RawClasses[I - 1] = lbCR) or
        (RawClasses[I - 1] = lbLF) or (RawClasses[I - 1] = lbNL) or
        (RawClasses[I - 1] = lbSP) or (RawClasses[I - 1] = lbZW)) // LB9
    else if (C = lbWJ) or (P = lbWJ) then
      NoBreak := True // LB11
    else if (P = lbGL) then
      NoBreak := True // LB12
    else if (C = lbGL) and (P <> lbSP) and (P <> lbBA) and (P <> lbHY) then
      NoBreak := True // LB12a
    else if (C = lbCL) or (C = lbCP) or (C = lbEX) or (C = lbIS) or (C = lbSY) then
      NoBreak := True // LB13
    else if PEff = lbOP then
      NoBreak := True // LB14: OP SP* x
    else if (P = lbQU) and (C = lbOP) then
      NoBreak := True // LB15 simplified
    else if ((PEff = lbCL) or (PEff = lbCP)) and (C = lbNS) then
      NoBreak := True // LB16
    else if (PEff = lbB2) and (C = lbB2) then
      NoBreak := True // LB17: B2 SP* x B2
    else if (PEff = lbQU) and (C = lbOP) then
      NoBreak := True // LB15 (spaces allowed between QU and OP)
    else if P = lbSP then
      NoBreak := False // LB18: break after spaces (outranks LB19/LB21)
    else if (C = lbQU) or (P = lbQU) then
      NoBreak := True // LB19
    else if (C = lbCB) or (P = lbCB) then
      NoBreak := False // LB20
    else if (C = lbBA) or (C = lbHY) or (C = lbNS) then
      NoBreak := True // LB21
    else if ((P = lbHY) or (P = lbBA)) and (C = lbHL) and (I >= 2) and (Classes[I - 2] = lbHL) then
      NoBreak := True // LB21a
    else if (P = lbSY) and (C = lbHL) then
      NoBreak := True // LB21b
    else if ((P = lbEX) or (P = lbIS)) and (C = lbIN) then
      NoBreak := True // LB22
    else if ((P = lbAL) or (P = lbHL)) and (C = lbNU) then
      NoBreak := True // LB23
    else if (P = lbNU) and ((C = lbAL) or (C = lbHL)) then
      NoBreak := True // LB23
    else if ((P = lbPR) or (P = lbPO)) and (C = lbAL) then
      NoBreak := True // LB24 (AL/HL side)
    else if (P = lbNU) and ((C = lbPR) or (C = lbPO)) then
      NoBreak := True // LB25 simplified
    else if (C = lbNU) and ((P = lbPR) or (P = lbPO) or (P = lbSY) or (P = lbIS)) then
    begin
      // LB25: number context looking back over the numeric sequence
      J := I - 1;
      NoBreak := False;
      while J >= 0 do
      begin
        if Classes[J] = lbNU then
        begin
          NoBreak := True;
          Break;
        end;
        if not (Classes[J] in [lbPR, lbPO, lbOP, lbHY, lbIS, lbSY, lbCM]) then
          Break;
        Dec(J);
      end;
      if (P = lbPR) or (P = lbPO) then
        NoBreak := True; // PR/PO directly before a number
    end
    else if ((P = lbPR) or (P = lbPO)) and ((C = lbOP) or (C = lbHY)) then
    begin
      // LB25: (PR|PO) x (OP|HY)? NU — look ahead over OP/HY/CM to a digit
      J := I + 1;
      NoBreak := False;
      while J <= High(Classes) do
      begin
        if Classes[J] = lbNU then
        begin
          NoBreak := True;
          Break;
        end;
        if not (Classes[J] in [lbOP, lbHY, lbCM]) then
          Break;
        Inc(J);
      end;
    end
    else if (P = lbJL) and ((C = lbJL) or (C = lbJV) or (C = lbH2) or (C = lbH3)) then
      NoBreak := True // LB26
    else if ((P = lbJV) or (P = lbH2)) and ((C = lbJV) or (C = lbJT)) then
      NoBreak := True
    else if ((P = lbJT) or (P = lbH3)) and (C = lbJT) then
      NoBreak := True
    else if (P = lbJL) and (C = lbPO) then
      NoBreak := True // LB27 simplified
    else if ((P = lbAL) or (P = lbHL)) and ((C = lbAL) or (C = lbHL)) then
      NoBreak := True // LB28
    else if (P = lbIS) and ((C = lbAL) or (C = lbHL)) then
      NoBreak := True // LB29
    else if ((P = lbAL) or (P = lbHL) or (P = lbNU)) and ((C = lbOP) or (C = lbCP)) then
      NoBreak := True // LB30 simplified (no East-Asian context check)
    else if (P = lbPR) and (C = lbID) then
      NoBreak := True // LB23a
    else if (P = lbID) and (C = lbPO) then
      NoBreak := True; // LB23a
    if not NoBreak then
    begin
      Result[Count] := Offsets[I];
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

// ---------- 38.e bidi (staged single-paragraph UAX #9) ----------

type
  TGpBidiClass = (bcL, bcR, bcAL, bcEN, bcAN, bcES, bcCS, bcNSM, bcON, bcWS);

function BidiClassOf(const ACP: Cardinal): TGpBidiClass;
var
  Cat: TGpUnicodeCategory;
begin
  if (ACP >= $0660) and (ACP <= $0669) then Exit(bcAN);
  if (ACP >= $06F0) and (ACP <= $06F9) then Exit(bcAN);
  if (ACP >= $0590) and (ACP <= $05FF) or ((ACP >= $FB1D) and (ACP <= $FB4F)) then
  begin
    if (IsNdCP(ACP)) then
      Exit(bcEN);
    Exit(bcR);
  end;
  if ((ACP >= $0600) and (ACP <= $06FF)) or ((ACP >= $0750) and (ACP <= $077F)) or
    ((ACP >= $08A0) and (ACP <= $08FF)) then
  begin
    if IsNdCP(ACP) then
      Exit(bcAN);
    if IsLetterCP(ACP) then
      Exit(bcAL);
    // Arabic punctuation etc.: fall through to neutral handling below
    if (ACP >= $0600) and (ACP <= $06FF) and not ((ACP >= $064B) and (ACP <= $065F)) then
      Exit(bcAL);
  end;
  Cat := TGpUnicode.CategoryOfCodePoint(ACP);
  if (Cat = TGpUnicodeCategory.ucNonSpacingMark) or (Cat = TGpUnicodeCategory.ucCombiningMark) or (Cat = TGpUnicodeCategory.ucEnclosingMark) then
    Exit(bcNSM);
  if IsNdCP(ACP) then
    Exit(bcEN);
  if (ACP = $0020) or (ACP = $0009) then
    Exit(bcWS);
  if (ACP = $002B) or (ACP = $002D) then
    Exit(bcES);
  if (ACP = $002C) or (ACP = $002E) or (ACP = $002F) or (ACP = $003A) or (ACP = $003B) then
    Exit(bcCS);
  if IsLetterCP(ACP) then
    Exit(bcL);
  Result := bcON;
end;

class function TGpBidi.BaseDirection(const AText: UnicodeString): string;
var
  Cps: TArray<Cardinal>;
  Offsets: TArray<Integer>;
  I: Integer;
  BC: TGpBidiClass;
begin
  Result := 'ltr';
  SplitCodePoints(AText, Cps, Offsets);
  for I := 0 to High(Cps) do
  begin
    BC := BidiClassOf(Cps[I]);
    if BC = bcL then
      Exit('ltr');
    if (BC = bcR) or (BC = bcAL) then
      Exit('rtl');
  end;
end;

class function TGpBidi.Levels(const AText: UnicodeString; const ABase: string): TArray<Integer>;
var
  Cps: TArray<Cardinal>;
  Offsets: TArray<Integer>;
  Cls: TArray<TGpBidiClass>;
  I, J: Integer;
  BaseLevel: Integer;
  LeftCls, RightCls: TGpBidiClass;
  Resolved: TGpBidiClass;
begin
  Result := nil;
  SplitCodePoints(AText, Cps, Offsets);
  if Length(Cps) = 0 then
    Exit;
  SetLength(Cls, Length(Cps));
  for I := 0 to High(Cps) do
    Cls[I] := BidiClassOf(Cps[I]);
  if SameText(ABase, 'rtl') then
    BaseLevel := 1
  else if SameText(ABase, 'ltr') then
    BaseLevel := 0
  else
  begin
    if BaseDirection(AText) = 'rtl' then
      BaseLevel := 1
    else
      BaseLevel := 0;
  end;
  // NSM takes the previous class (staged; sos = base direction at start)
  for I := 0 to High(Cls) do
    if Cls[I] = bcNSM then
    begin
      if I = 0 then
      begin
        if BaseLevel = 1 then
          Cls[I] := bcR
        else
          Cls[I] := bcL;
      end
      else
        Cls[I] := Cls[I - 1];
    end;
  // neutrals (ON/WS/ES/CS between numbers stay numeric-adjacent in the
  // table below): resolve runs to the surrounding strong type, else base
  I := 0;
  while I <= High(Cls) do
  begin
    if (Cls[I] = bcON) or (Cls[I] = bcWS) then
    begin
      J := I;
      while (J <= High(Cls)) and ((Cls[J] = bcON) or (Cls[J] = bcWS)) do
        Inc(J);
      if I = 0 then
        LeftCls := bcL
      else
        LeftCls := Cls[I - 1];
      if J > High(Cls) then
      begin
        if BaseLevel = 1 then
          RightCls := bcR
        else
          RightCls := bcL;
      end
      else
        RightCls := Cls[J];
      // ES/CS between EN/AN are numeric, handled by levels below
      if BaseLevel = 1 then
      begin
        if (LeftCls = bcR) or (LeftCls = bcAL) then
          Resolved := bcR
        else if (RightCls = bcR) or (RightCls = bcAL) then
          Resolved := bcR
        else
          Resolved := bcR;
      end
      else
      begin
        if (LeftCls = bcL) and (RightCls = bcL) then
          Resolved := bcL
        else if ((LeftCls = bcR) or (LeftCls = bcAL)) and ((RightCls = bcR) or (RightCls = bcAL)) then
          Resolved := bcR
        else
          Resolved := bcL;
      end;
      for var K := I to J - 1 do
        Cls[K] := Resolved;
      I := J;
    end
    else
      Inc(I);
  end;
  SetLength(Result, Length(Cls));
  for I := 0 to High(Cls) do
  begin
    case Cls[I] of
      bcL:
        if BaseLevel = 1 then
          Result[I] := 2
        else
          Result[I] := 0;
      bcR, bcAL:
        Result[I] := 1;
      bcEN, bcAN:
        Result[I] := 2;
      bcES, bcCS:
        begin
          // separators keep the level of an adjacent number, else base
          var Nb := BaseLevel;
          if (I > 0) and ((Cls[I - 1] = bcEN) or (Cls[I - 1] = bcAN)) then
            Nb := 2
          else if (I < High(Cls)) and ((Cls[I + 1] = bcEN) or (Cls[I + 1] = bcAN)) then
            Nb := 2;
          Result[I] := Nb;
        end;
    else
      Result[I] := BaseLevel;
    end;
  end;
end;

class function TGpBidi.Utf16Levels(const AText: UnicodeString; const ABase: string): TArray<Integer>;
begin
  SetLength(Result, Length(AText) + 1);
  var Offset := 0;
  for var Level in Levels(AText, ABase) do
  begin
    Result[Offset] := Level;
    if (Offset + 1 < Length(AText)) and (Ord(AText[Offset + 1]) >= $D800) and
      (Ord(AText[Offset + 1]) <= $DBFF) and (Ord(AText[Offset + 2]) >= $DC00) and
      (Ord(AText[Offset + 2]) <= $DFFF) then
    begin
      Inc(Offset);
      Result[Offset] := Level;
    end;
    Inc(Offset);
  end;
  Result[High(Result)] := Ord(ABase = 'rtl');
end;

class function TGpBidi.VisualOrder(const AText: UnicodeString; const ABase: string): UnicodeString;
var
  Lev: TArray<Integer>;
  Order: TArray<Integer>;
  I, J, K, MaxLevel, MinOdd: Integer;
  Tmp: Integer;
begin
  Result := '';
  Lev := Levels(AText, ABase);
  if Length(Lev) = 0 then
    Exit;
  SetLength(Order, Length(Lev));
  for I := 0 to High(Order) do
    Order[I] := I;
  MaxLevel := Lev[0];
  MinOdd := High(Integer);
  for I := 0 to High(Lev) do
  begin
    if Lev[I] > MaxLevel then
      MaxLevel := Lev[I];
    if (Lev[I] mod 2 = 1) and (Lev[I] < MinOdd) then
      MinOdd := Lev[I];
  end;
  if MinOdd = High(Integer) then
    MinOdd := MaxLevel;
  for K := MaxLevel downto MinOdd do
  begin
    I := 0;
    while I <= High(Order) do
    begin
      if Lev[Order[I]] >= K then
      begin
        J := I;
        while (J <= High(Order)) and (Lev[Order[J]] >= K) do
          Inc(J);
        // reverse Order[I..J-1]
        var A2 := I;
        var B2 := J - 1;
        while A2 < B2 do
        begin
          Tmp := Order[A2];
          Order[A2] := Order[B2];
          Order[B2] := Tmp;
          Inc(A2);
          Dec(B2);
        end;
        I := J;
      end
      else
        Inc(I);
    end;
  end;
  for I := 0 to High(Order) do
  begin
    var Cps: TArray<Cardinal>;
    var Offs: TArray<Integer>;
    SplitCodePoints(AText, Cps, Offs);
    Result := Result + TGpUnicode.CodePointToString(Cps[Order[I]]);
  end;
end;

// ---------- font matching (38.a) ----------

function WeightPreferenceOrder(const ADesired: Integer): TArray<Integer>;
var
  W: Integer;
begin
  Result := nil;
  if ADesired = 400 then
    Result := [400, 500, 300, 200, 100, 600, 700, 800, 900]
  else if ADesired = 500 then
    Result := [500, 400, 300, 200, 100, 600, 700, 800, 900]
  else if ADesired < 400 then
  begin
    W := ADesired;
    if W < 100 then W := 100;
    if W > 400 then W := 400;
    while W >= 100 do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
      Dec(W, 100);
    end;
    W := ADesired + 100;
    while W <= 900 do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
      Inc(W, 100);
    end;
  end
  else
  begin
    W := ADesired;
    if W < 600 then W := 600;
    if W > 900 then W := 900;
    while W <= 900 do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
      Inc(W, 100);
    end;
    W := ADesired - 100;
    while W >= 100 do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
      Dec(W, 100);
    end;
  end;
end;

function StyleRank(const ADesired, AFace: TGpFontStyleKind): Integer;
begin
  if ADesired = gfsNormal then
  begin
    case AFace of
      gfsNormal: Result := 0;
      gfsOblique: Result := 1;
    else
      Result := 2;
    end;
  end
  else if ADesired = gfsItalic then
  begin
    case AFace of
      gfsItalic: Result := 0;
      gfsOblique: Result := 1;
    else
      Result := 2;
    end;
  end
  else
  begin
    case AFace of
      gfsOblique: Result := 0;
      gfsItalic: Result := 1;
    else
      Result := 2;
    end;
  end;
end;

constructor TGpFontDatabase.Create(const ASink: IGpFontSink);
begin
  inherited Create;
  FSink := ASink;
end;

function TGpFontDatabase.FacesForFamily(const AFamily, AText: string;
  AIncludePending: Boolean): TArray<TGpFontFace>;
var
  I: Integer;
begin
  Result := nil;
  for I := High(FCustomFaces) downto 0 do
    if SameText(FCustomFaces[I].Family, AFamily) and (FLoaded[I] or
      (AIncludePending and ((I >= Length(FCompleted)) or not FCompleted[I]))) and
      FCustomFaces[I].CodePointRanges.MatchesText(AText, True) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FCustomFaces[I];
      if AIncludePending then Result[High(Result)].FaceId := I;
    end;
  if FSink <> nil then
  begin
    var SinkFaces := FSink.EnumerateFaces(AFamily);
    for I := 0 to High(SinkFaces) do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := SinkFaces[I];
    end;
  end;
end;

function TGpFontDatabase.TryMatch(const ARequest: TGpFontRequest; out AFace: TGpFontFace;
  AIncludePending: Boolean): Boolean;
var
  FI, I, J: Integer;
  FamName, Mapped: string;
  Faces: TArray<TGpFontFace>;
  Best: TGpFontFace;
  BestStyle, BestWeight, BestStretch: Integer;
  WOrder: TArray<Integer>;
  WRank, SRank: Integer;
  StretchDiff: Double;
  Better: Boolean;
begin
  AFace := Default(TGpFontFace);
  Result := False;
  WOrder := WeightPreferenceOrder(ARequest.Weight);
  for FI := 0 to High(ARequest.Families) do
  begin
    FamName := Trim(ARequest.Families[FI]);
    if FamName = '' then
      Continue;
    var LowerFam := AsciiLowerT(FamName);
    if (FSink <> nil) and ((LowerFam = 'serif') or (LowerFam = 'sans-serif') or
      (LowerFam = 'monospace') or (LowerFam = 'cursive') or (LowerFam = 'fantasy') or
      (LowerFam = 'system-ui') or (LowerFam = 'ui-serif') or (LowerFam = 'ui-sans-serif') or
      (LowerFam = 'ui-monospace') or (LowerFam = 'ui-rounded') or (LowerFam = 'math') or
      (LowerFam = 'emoji') or (LowerFam = 'fangsong')) then
    begin
      Mapped := FSink.GenericFamily(LowerFam);
      if Mapped <> '' then
        FamName := Mapped;
    end;
    Faces := FacesForFamily(FamName, ARequest.MatchText, AIncludePending);
    if Length(Faces) = 0 then
      Continue;
    Best := Faces[0];
    BestStyle := StyleRank(ARequest.Style, Best.Style);
    BestWeight := High(Integer);
    for J := 0 to High(WOrder) do
      if WOrder[J] = Best.Weight then
        BestWeight := J;
    if BestWeight = High(Integer) then
      BestWeight := 100 + Abs(Best.Weight - ARequest.Weight);
    StretchDiff := Abs(Best.StretchPct - ARequest.StretchPct);
    BestStretch := Trunc(StretchDiff * 10);
    for I := 1 to High(Faces) do
    begin
      SRank := StyleRank(ARequest.Style, Faces[I].Style);
      WRank := High(Integer);
      for J := 0 to High(WOrder) do
        if WOrder[J] = Faces[I].Weight then
          WRank := J;
      if WRank = High(Integer) then
        WRank := 100 + Abs(Faces[I].Weight - ARequest.Weight);
      var SDiff := Trunc(Abs(Faces[I].StretchPct - ARequest.StretchPct) * 10);
      Better := (SRank < BestStyle) or
        ((SRank = BestStyle) and (WRank < BestWeight)) or
        ((SRank = BestStyle) and (WRank = BestWeight) and (SDiff < BestStretch));
      if Better then
      begin
        Best := Faces[I];
        BestStyle := SRank;
        BestWeight := WRank;
        BestStretch := SDiff;
      end;
    end;
    AFace := Best;
    Exit(True);
  end;
end;

function TGpFontDatabase.RegisteredFaceCount: Integer;
begin
  Result := Length(FCustomFaces);
end;

function TGpFontDatabase.IsRegisteredLoaded(const AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(FLoaded)) and FLoaded[AIndex];
end;

function SplitSpaceList(const S: string): TArray<string>;
var
  Cur: string;
  I: Integer;
begin
  Result := nil;
  Cur := '';
  for I := 1 to Length(S) do
  begin
    if CharInSet(S[I], [' ', #9]) then
    begin
      if Cur <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
        Cur := '';
      end;
    end
    else
      Cur := Cur + S[I];
  end;
  if Cur <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
  end;
end;

procedure TGpFontDatabase.RegisterFontFaces(const ASheets: TArray<TGpCssStyleSheet>);
begin
  RegisterFontFaces(ASheets, nil, TGpCss.DefaultMediaContext);
end;

procedure TGpFontDatabase.RegisterFontFaces(const ASheets: TArray<TGpCssStyleSheet>;
  const AResolve: TGpFontResolveFunc; const AMedia: TGpMediaContext);

  procedure AddFace(const AFace: TGpFontFace; const ASrcs: TArray<string>);
  begin
    SetLength(FCustomFaces, Length(FCustomFaces) + 1);
    FCustomFaces[High(FCustomFaces)] := AFace;
    SetLength(FSources, Length(FSources) + 1);
    FSources[High(FSources)] := ASrcs;
    SetLength(FLoaded, Length(FLoaded) + 1);
    FLoaded[High(FLoaded)] := False;
  end;

  procedure WalkRules(const ARules: TGpCssRuleList; const ASheetUrl: string);
  var
    I, J: Integer;
    R: TGpCssRule;
    AR: TGpCssAtRule;
    SR: TGpCssStyleRule;
    Face: TGpFontFace;
    Fam, WStr, SStr, SrcStr, Item, Url: string;
    Srcs: TArray<string>;
    Code: Integer;
    N: Double;
    Depth: Integer;
    Cur: string;
    Items: TArray<string>;
  begin
    if ARules = nil then
      Exit;
    for I := 0 to ARules.Count - 1 do
    begin
      R := ARules[I];
      if R = nil then
        Continue;
      var RuleUrl := ASheetUrl;
      if R.ImportBaseUrl <> '' then RuleUrl := R.ImportBaseUrl;
      if R.Kind = gpCssRuleStyle then
      begin
        SR := TGpCssStyleRule(R);
        WalkRules(SR.NestedRules, RuleUrl);
        Continue;
      end;
      AR := TGpCssAtRule(R);
      if Assigned(AResolve) and
        ((SameText(AR.Name, 'media') and not TGpCss.MediaMatches(AR.Prelude, AMedia)) or
         (SameText(AR.Name, 'supports') and not TGpCss.Supports(AR.Prelude))) then
        Continue;
      if SameText(AR.Name, 'font-face') then
      begin
        Fam := TrimQuotes(Trim(AR.DescriptorValue('font-family')));
        if Fam <> '' then
        begin
          Face := Default(TGpFontFace);
          Face.Family := Fam;
          Face.Weight := 400;
          WStr := Trim(AR.DescriptorValue('font-weight'));
          if WStr <> '' then
          begin
            var Parts := SplitSpaceList(WStr);
            if Length(Parts) > 0 then
            begin
              Val(Parts[0], N, Code);
              if Code = 0 then
                Face.Weight := Trunc(N)
              else if SameText(Parts[0], 'bold') then
                Face.Weight := 700;
            end;
          end;
          Face.Style := gfsNormal;
          SStr := LowerCase(Trim(AR.DescriptorValue('font-style')));
          if Pos('italic', SStr) = 1 then
            Face.Style := gfsItalic
          else if Pos('oblique', SStr) = 1 then
            Face.Style := gfsOblique;
          Face.StretchPct := 100;
          Face.FaceId := -1;
          Face.IsCustom := True;
          Face.Rule := AR;
          Face.UnicodeRange := AR.DescriptorValue('unicode-range');
          Face.CodePointRanges := TGpCssUnicodeRange.Parse(Face.UnicodeRange);
          Face.Display := LowerCase(Trim(AR.DescriptorValue('font-display')));
          Face.SourceUrl := '';
          SrcStr := AR.DescriptorValue('src');
          Srcs := nil;
          Items := nil;
          Cur := '';
          Depth := 0;
          for J := 1 to Length(SrcStr) do
          begin
            if SrcStr[J] = '(' then
              Inc(Depth)
            else if SrcStr[J] = ')' then
              Dec(Depth);
            if (SrcStr[J] = ',') and (Depth = 0) then
            begin
              SetLength(Items, Length(Items) + 1);
              Items[High(Items)] := Cur;
              Cur := '';
            end
            else
              Cur := Cur + SrcStr[J];
          end;
          if Cur <> '' then
          begin
            SetLength(Items, Length(Items) + 1);
            Items[High(Items)] := Cur;
          end;
          for J := 0 to High(Items) do
          begin
            Item := Trim(Items[J]);
            var LP := Pos('url(', LowerCase(Item));
            if LP = 0 then
              Continue;
            var CloseP := Pos(')', Copy(Item, LP, MaxInt));
            if CloseP <= 5 then
              Continue;
            Url := TrimQuotes(Trim(Copy(Item, LP + 4, CloseP - 5)));
            if Assigned(AResolve) then Url := AResolve(Url, RuleUrl);
            if Url <> '' then
            begin
              SetLength(Srcs, Length(Srcs) + 1);
              Srcs[High(Srcs)] := Url;
            end;
          end;
          if Length(Srcs) > 0 then
            Face.SourceUrl := Srcs[0];
          AddFace(Face, Srcs);
        end;
      end;
      WalkRules(AR.NestedRules, RuleUrl);
    end;
  end;

var
  SI: Integer;
begin
  for SI := 0 to High(ASheets) do
    if (ASheets[SI] <> nil) and not ASheets[SI].Disabled then
      WalkRules(ASheets[SI].Rules, ASheets[SI].Href);
end;

function TGpFontDatabase.RegisteredRule(AIndex: Integer): TGpCssAtRule;
begin
  Result := FCustomFaces[AIndex].Rule;
end;

function TGpFontDatabase.RegisteredSources(AIndex: Integer): TArray<string>;
begin
  Result := FSources[AIndex];
end;

function TGpFontDatabase.HasUnicodeSubsets: Boolean;
begin
  for var Face in FCustomFaces do
    if Face.UnicodeRange <> '' then Exit(True);
  Result := False;
end;

function TGpFontDatabase.SameRegistrations(const AOther: TGpFontDatabase): Boolean;
begin
  if (AOther = nil) or (Length(FCustomFaces) <> Length(AOther.FCustomFaces)) then Exit(False);
  for var I := 0 to High(FCustomFaces) do
  begin
    var A := FCustomFaces[I];
    var B := AOther.FCustomFaces[I];
    if (A.Rule <> B.Rule) or (A.Family <> B.Family) or (A.Style <> B.Style) or (A.Weight <> B.Weight) or
      (A.Display <> B.Display) or (A.UnicodeRange <> B.UnicodeRange) or
      (Length(FSources[I]) <> Length(AOther.FSources[I])) then Exit(False);
    for var J := 0 to High(FSources[I]) do
      if FSources[I][J] <> AOther.FSources[I][J] then Exit(False);
  end;
  Result := True;
end;

function TGpFontDatabase.BlocksText(const ARequest: TGpFontRequest; AElapsedMs: UInt64): Boolean;
begin
  var Face: TGpFontFace;
  if not TryMatch(ARequest, Face, True) or not Face.IsCustom or
    FLoaded[Face.FaceId] or (Face.Display = 'swap') then Exit(False);
  if (Face.Display = 'fallback') or (Face.Display = 'optional') then Exit(AElapsedMs < 100);
  Result := AElapsedMs < 3000;
end;

function TGpFontDatabase.AcceptsLateFace(AIndex: Integer; AElapsedMs: UInt64): Boolean;
begin
  var Display := FCustomFaces[AIndex].Display;
  Result := ((Display <> 'optional') or (AElapsedMs < 100)) and
    ((Display <> 'fallback') or (AElapsedMs < 3100));
end;

procedure TGpFontDatabase.SetPositionedFace(AIndex: Integer; const AUrl: string;
  const AShaper: IGpPositionedTextShaper);
begin
  SetLength(FPositionedFaces, Length(FCustomFaces));
  SetLength(FPositionedUrls, Length(FCustomFaces));
  SetLength(FCompleted, Length(FCustomFaces));
  FCompleted[AIndex] := True;
  FPositionedFaces[AIndex] := AShaper;
  FPositionedUrls[AIndex] := AUrl;
  FLoaded[AIndex] := AShaper <> nil;
  if FLoaded[AIndex] then FCustomFaces[AIndex].FaceId := AIndex;
end;

procedure TGpFontDatabase.LoadRegisteredFaces(const ALoadFunc: TGpFontLoadFunc;
  const AOpen: TGpMemoryFontOpener; const APrevious: TGpFontDatabase);
var
  I, J: Integer;
  Url: string;
  Bytes: TBytes;
  CommaPos: Integer;
begin
  if Assigned(AOpen) then
  begin
    SetLength(FPositionedFaces, Length(FCustomFaces));
    SetLength(FPositionedUrls, Length(FCustomFaces));
  end;
  for I := 0 to High(FCustomFaces) do
  begin
    if FLoaded[I] then
      Continue;
    for J := 0 to High(FSources[I]) do
    begin
      Url := FSources[I][J];
      Bytes := nil;
      if Assigned(AOpen) then
      begin
        if APrevious <> nil then
          for var K := 0 to High(APrevious.FPositionedUrls) do
            if APrevious.FPositionedUrls[K] = Url then
            begin
              FPositionedFaces[I] := APrevious.FPositionedFaces[K];
              Break;
            end;
        if (FPositionedFaces[I] = nil) and Assigned(ALoadFunc) then
        begin
          Bytes := ALoadFunc(Url);
          if Length(Bytes) > 0 then FPositionedFaces[I] := AOpen(Bytes);
        end;
        if FPositionedFaces[I] = nil then Continue;
        FPositionedUrls[I] := Url;
        FLoaded[I] := True;
        FCustomFaces[I].FaceId := I;
        Break;
      end;
      if Copy(LowerCase(Url), 1, 5) = 'data:' then
      begin
        CommaPos := Pos(',', Url);
        if (CommaPos > 0) and (Pos(';base64', LowerCase(Copy(Url, 1, CommaPos))) > 0) then
          Bytes := TNetEncoding.Base64.DecodeStringToBytes(Copy(Url, CommaPos + 1, MaxInt));
      end
      else if Assigned(ALoadFunc) then
        Bytes := ALoadFunc(Url);
      if (Length(Bytes) > 0) and (FSink <> nil) and
        FSink.AddMemoryFont(Bytes, FCustomFaces[I].Family, FCustomFaces[I].Weight, FCustomFaces[I].Style) then
      begin
        FLoaded[I] := True;
        TGpTextEngine.NotifyFontsChanged;
        Break;
      end;
      if (Length(Bytes) > 0) and (FSink = nil) then
      begin
        FLoaded[I] := True; // staged: bytes accepted, no sink to register with
        Break;
      end;
    end;
  end;
end;

function TGpFontDatabase.FindPositionedFace(const AFamily: string;
  const ARequest: TGpFontRequest): IGpPositionedTextShaper;
begin
  Result := nil;
  var Request := ARequest;
  Request.Families := [AFamily];
  var Face: TGpFontFace;
  if TryMatch(Request, Face) and Face.IsCustom and
    (Face.FaceId >= 0) and (Face.FaceId < Length(FPositionedFaces)) then
    Result := FPositionedFaces[Face.FaceId];
end;

// ---------- text engine / shaping (38.c) ----------

threadvar
  LayoutFontOverride: ^TGpPositionedFontOverride;
  LayoutHasSubsets: Boolean;
  LayoutFontBlock: ^TGpFontBlockLookup;

class procedure TGpTextEngine.WithPositionedFontOverride(const AOverride: TGpPositionedFontOverride;
  const ALayout: TProc; AHasSubsets: Boolean; const ABlock: TGpFontBlockLookup);
begin
  var Previous := LayoutFontOverride;
  var PreviousSubsets := LayoutHasSubsets;
  var PreviousBlock := LayoutFontBlock;
  LayoutFontOverride := @AOverride;
  LayoutHasSubsets := AHasSubsets;
  LayoutFontBlock := @ABlock;
  try
    ALayout();
  finally
    LayoutFontOverride := Previous;
    LayoutHasSubsets := PreviousSubsets;
    LayoutFontBlock := PreviousBlock;
  end;
end;

class function TGpTextEngine.TextBlocked(const ARequest: TGpFontRequest; const AText: string): Boolean;
begin
  if (LayoutFontBlock = nil) or not Assigned(LayoutFontBlock^) or (AText = '') then Exit(False);
  var Request := ARequest;
  Request.MatchText := AText;
  Result := LayoutFontBlock^(Request);
end;

function TGpTextEngine.GetPositionedFonts: TGpPositionedFontLookup;
begin
  if (Self = FShared) and (LayoutFontOverride <> nil) then
    Exit(LayoutFontOverride^.ValueOr(FPositionedFonts));
  Result := FPositionedFonts;
end;

class function TGpTextEngine.Shared: TGpTextEngine;
begin
  if FShared = nil then
    FShared := TGpTextEngine.Create;
  Result := FShared;
end;

class procedure TGpTextEngine.FreeShared;
begin
  FreeAndNil(FShared);
  FreeAndNil(FOutlineEngine);
  NotifyFontsChanged;
end;

class function TGpTextEngine.FontSerial: UInt64;
begin
  Result := FFontSerial;
end;

class procedure TGpTextEngine.NotifyFontsChanged;
begin
  Inc(FFontSerial);
end;

class function TGpTextEngine.ForOutlines: TGpTextEngine;
begin
  Result := Shared;
  if Supports(Result.Sink, IGpFontOutlineSink) then
    Exit;
  if FOutlineEngine = nil then
  begin
    FOutlineEngine := TGpTextEngine.Create;
    FOutlineEngine.Sink := TGpWinGdiFontSink.Create;
  end;
  Result := FOutlineEngine;
end;

destructor TGpTextEngine.Destroy;
begin
  FreeAndNil(FDatabase);
  inherited Destroy;
end;

function TGpTextEngine.HasSink: Boolean;
begin
  Result := FSink <> nil;
end;

procedure TGpTextEngine.SetSink(const ASink: IGpFontSink);
begin
  FSink := ASink;
  FreeAndNil(FDatabase);
  if FSink <> nil then
    FDatabase := TGpFontDatabase.Create(FSink);
  if Self = FShared then
    NotifyFontsChanged;
end;

procedure TGpTextEngine.SetPositionedFonts(const ALookup: TGpPositionedFontLookup);
begin
  FPositionedFonts := ALookup;
  if Self = FShared then
    NotifyFontsChanged;
end;

class function TGpTextEngine.DefaultRequest: TGpFontRequest;
begin
  Result.Families := nil;
  Result.SizePx := 16;
  Result.Weight := 400;
  Result.Style := gfsNormal;
  Result.StretchPct := 100;
end;

class function TGpTextEngine.ParseFamilyList(const AValue: string): TArray<string>;
var
  Cur: string;
  I: Integer;
  InQuote: Char;
begin
  Result := nil;
  Cur := '';
  InQuote := #0;
  for I := 1 to Length(AValue) do
  begin
    var Ch := AValue[I];
    if InQuote <> #0 then
    begin
      Cur := Cur + Ch;
      if Ch = InQuote then
        InQuote := #0;
    end
    else if (Ch = '"') or (Ch = '''') then
    begin
      InQuote := Ch;
      Cur := Cur + Ch;
    end
    else if Ch = ',' then
    begin
      var Fam := TrimQuotes(Trim(Cur));
      if Fam <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Fam;
      end;
      Cur := '';
    end
    else
      Cur := Cur + Ch;
  end;
  var LastFam := TrimQuotes(Trim(Cur));
  if LastFam <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := LastFam;
  end;
end;

function TGpTextEngine.ShapeText(const ARequest: TGpFontRequest; const AText: UnicodeString): TGpGlyphRun;
var
  Face: TGpFontFace;
  Cps: TArray<Cardinal>;
  Offsets: TArray<Integer>;
  I: Integer;
begin
  Result := Default(TGpGlyphRun);
  Result.SizePx := ARequest.SizePx;
  Result.Text := AText;
  if MatchFace(ARequest, Face) then
  begin
    Result.Face := Face;
    if FSink.ShapeGlyphs(Face, ARequest.SizePx, AText, Result.Glyphs, Result.Advances) then
    begin
      for I := 0 to High(Result.Advances) do
        Result.FWidth := Result.FWidth + Result.Advances[I];
      Exit;
    end;
  end;
  // Fallback advances only at grapheme starts, even though glyph IDs are per code point.
  SplitCodePoints(AText, Cps, Offsets);
  Result.Face := Default(TGpFontFace);
  Result.Face.Weight := ARequest.Weight;
  Result.Face.Style := ARequest.Style;
  Result.Face.StretchPct := ARequest.StretchPct;
  Result.Face.FaceId := -1;
  SetLength(Result.Glyphs, Length(Cps));
  Result.Advances := nil;
  SetLength(Result.Advances, Length(Cps));
  var Breaks := TGpTextSegmenter.GraphemeBreaks(AText);
  var NextBreak := 0;
  for I := 0 to High(Cps) do
  begin
    Result.Glyphs[I] := Word(Cps[I] and $FFFF);
    if (I = 0) or ((NextBreak < Length(Breaks)) and (Offsets[I] = Breaks[NextBreak])) then
    begin
      if I > 0 then
        Inc(NextBreak);
      var Category := TGpUnicode.CategoryOfCodePoint(Cps[I]);
      if not (Category in [TGpUnicodeCategory.ucFormat, TGpUnicodeCategory.ucNonSpacingMark,
        TGpUnicodeCategory.ucEnclosingMark]) then
      begin
        Result.Advances[I] := 0.5 * ARequest.SizePx;
        Result.FWidth := Result.FWidth + Result.Advances[I];
      end;
    end;
  end;
end;

function TGpPositionedText.ClusterCarets(const ACluster: TGpTextCluster): TArray<TGpTextCaret>;
begin
  var Interior: TArray<Integer>;
  var Count := ACluster.Finish - ACluster.Start;
  if Count > 1 then
    Interior := TGpTextSegmenter.GraphemeBreaks(
      Copy(Run.Text, Run.TextStart + ACluster.Start + 1, Count));
  SetLength(Result, Length(Interior) + 2);
  Result[0].Offset := ACluster.Start;
  Result[High(Result)].Offset := ACluster.Finish;
  for var I := 0 to High(Interior) do Result[I + 1].Offset := ACluster.Start + Interior[I];
  for var I := 0 to High(Result) do
  begin
    var Fraction := I / High(Result);
    if Run.Direction = gtdRightToLeft then Fraction := 1 - Fraction;
    Result[I].X := ACluster.Left + (ACluster.Right - ACluster.Left) * Fraction;
  end;
end;

function TGpPositionedText.OffsetAt(AX: Double): Integer;
var
  BestDistance: Double;
  BestOffset: Integer;

  procedure Consider(AOffset: Integer; X: Double);
  begin
    var Distance := Abs(AX - X);
    if Distance >= BestDistance then Exit;
    BestDistance := Distance;
    BestOffset := AOffset;
  end;

begin
  BestOffset := 0;
  BestDistance := Infinity;
  for var Cluster in Clusters do
  begin
    if Run.Direction = gtdRightToLeft then
    begin
      Consider(Cluster.Start, Cluster.Right);
      Consider(Cluster.Finish, Cluster.Left);
    end
    else
    begin
      Consider(Cluster.Start, Cluster.Left);
      Consider(Cluster.Finish, Cluster.Right);
    end;
    if (Cluster.Finish - Cluster.Start > 1) and
      (AX > Min(Cluster.Left, Cluster.Right)) and (AX < Max(Cluster.Left, Cluster.Right)) then
      for var Caret in ClusterCarets(Cluster) do Consider(Caret.Offset, Caret.X);
  end;
  Result := BestOffset;
end;

function TGpPositionedText.Slice(AFirst, ACount: Integer): TGpPositionedText;
begin
  if (AFirst = 0) and (ACount = Length(Clusters)) then
    Exit(Self);
  var First := Clusters[AFirst];
  var Last := Clusters[AFirst + ACount - 1];
  var Left := Min(First.Left, Last.Left);
  var FirstGlyph := Min(First.FirstGlyph, Last.FirstGlyph);
  var AfterGlyph := Max(First.FirstGlyph + First.GlyphCount, Last.FirstGlyph + Last.GlyphCount);
  var Count := AfterGlyph - FirstGlyph;
  Result.Run := Run;
  Result.Request := Request;
  Result.Shaper := Shaper;
  Inc(Result.Run.TextStart, First.Start);
  Result.Run.TextLength := Last.Finish - First.Start;
  Result.Request.TextStart := Result.Run.TextStart;
  Result.Request.TextLength := Result.Run.TextLength;
  Result.Run.Glyphs := Copy(Run.Glyphs, FirstGlyph, Count);
  Result.Outlines := Copy(Outlines, FirstGlyph, Count);
  Result.Origins := Copy(Origins, FirstGlyph, Count);
  for var I := 0 to High(Result.Origins) do
    Result.Origins[I].X := Result.Origins[I].X - Left;
  Result.Clusters := Copy(Clusters, AFirst, ACount);
  for var I := 0 to High(Result.Clusters) do
  begin
    Dec(Result.Clusters[I].Start, First.Start);
    Dec(Result.Clusters[I].Finish, First.Start);
    Dec(Result.Clusters[I].FirstGlyph, FirstGlyph);
    Result.Clusters[I].Left := Result.Clusters[I].Left - Left;
    Result.Clusters[I].Right := Result.Clusters[I].Right - Left;
  end;
  Result.Width := Max(First.Right, Last.Right) - Left;
end;

function TGpTextEngine.ResolvePositionedShapers(const AFont: TGpFontRequest): TArray<IGpPositionedTextShaper>;
begin
  Result := nil;
  var Lookup := PositionedFonts;
  if not Assigned(Lookup) then Exit;
  for var Family in AFont.Families do
  begin
    var Name := Family;
    if FSink <> nil then
    begin
      var Generic := FSink.GenericFamily(AsciiLowerT(Family));
      if Generic <> '' then
        Name := Generic;
    end;
    var Shaper := Lookup(Name, AFont);
    if Shaper <> nil then
      Result := Result + [Shaper];
  end;
end;

function TGpTextEngine.TryLayoutPositioned(const ARequest: TGpFontRequest; const AText: UnicodeString;
  ADirection: TGpTextDirection; out ATextRun: TGpPositionedText): Boolean;
begin
  ATextRun := Default(TGpPositionedText);
  if not (ADirection in [gtdAuto, gtdLeftToRight, gtdRightToLeft]) then
    Exit(False);
  var Request := Default(TGpPositionedTextRequest);
  Request.Text := AText;
  Request.TextLength := Length(AText);
  Request.SizePx := ARequest.SizePx;
  Request.Direction := ADirection;
  var Font := ARequest;
  Font.MatchText := AText;
  for var Shaper in ResolvePositionedShapers(Font) do
    if TGpPositionedText.TryShape(Shaper, Request, ATextRun) then
      Exit(True);
  Result := False;
end;

class function TGpPositionedText.TryShape(const AShaper: IGpPositionedTextShaper;
  const ARequest: TGpPositionedTextRequest; out AText: TGpPositionedText): Boolean;
begin
  AText := Default(TGpPositionedText);
  var Outliner: IGpPositionedOutlineSink;
  if not Supports(AShaper, IGpPositionedOutlineSink, Outliner) then
    Exit(False);
  var Shaped := AShaper.Shape(ARequest);
  if Shaped.IsError then
    Exit(False);
  var Run := Shaped.Value;
  for var Glyph in Run.Glyphs do
    if Glyph.Id = 0 then
      Exit(False);
  var Outlines: TArray<TGpGlyphOutline>;
  if not Outliner.TryOutlines(Run, Outlines) then
    Exit(False);

  AText.Request := ARequest;
  AText.Shaper := AShaper;
  AText.Run := Run;
  AText.Outlines := Outlines;
  SetLength(AText.Origins, Length(Run.Glyphs));
  SetLength(AText.Clusters, Length(Run.Glyphs));
  var Pen := Default(TGpPointF);
  var Count := 0;
  for var I := 0 to High(Run.Glyphs) do
  begin
    var Glyph := Run.Glyphs[I];
    var Offset := Integer(Glyph.Cluster) - Run.TextStart;
    if (Count = 0) or (AText.Clusters[Count - 1].Start <> Offset) then
    begin
      AText.Clusters[Count].Start := Offset;
      AText.Clusters[Count].Left := Pen.X;
      AText.Clusters[Count].FirstGlyph := I;
      Inc(Count);
    end;
    Inc(AText.Clusters[Count - 1].GlyphCount);
    AText.Origins[I] := Pen + Glyph.Offset;
    Pen := Pen + Glyph.Advance;
    AText.Clusters[Count - 1].Right := Pen.X;
    if Glyph.UnsafeToBreak then
      AText.Clusters[Count - 1].UnsafeToBreak := True;
  end;
  SetLength(AText.Clusters, Count);
  if Run.Direction = gtdRightToLeft then
    for var I := 0 to Count div 2 - 1 do
    begin
      var Temp := AText.Clusters[I];
      AText.Clusters[I] := AText.Clusters[Count - 1 - I];
      AText.Clusters[Count - 1 - I] := Temp;
    end;
  if Count > 0 then
  begin
    AText.Clusters[0].Start := 0;
    for var I := 0 to Count - 2 do
      AText.Clusters[I].Finish := AText.Clusters[I + 1].Start;
    AText.Clusters[Count - 1].Finish := Run.TextLength;
  end;
  AText.Width := Pen.X;
  Result := True;
end;

function TGpTextEngine.ItemizePositioned(const AFont: TGpFontRequest; const AText: TGpPositionedTextRequest):
  TArray<TGpPositionedText>;
var
  Shapers: TArray<IGpPositionedTextShaper>;
  Stops: TArray<Integer>;
  Items: TList<TGpPositionedText>;

  function SliceRequest(AFirst, AAfter: Integer; AScript: UInt32): TGpPositionedTextRequest;
  begin
    Result := AText;
    Result.SizePx := AFont.SizePx;
    Result.TextStart := AText.TextStart + Stops[AFirst];
    Result.TextLength := Stops[AAfter] - Stops[AFirst];
    Result.Script := AScript;
  end;

  procedure ShapeScript(AFirst, AAfter: Integer; AScript: UInt32);
  begin
    var Request := SliceRequest(AFirst, AAfter, AScript);
    var Item: TGpPositionedText;
    if not LayoutHasSubsets and (Length(Shapers) > 0) and
      TGpPositionedText.TryShape(Shapers[0], Request, Item) then
    begin
      Items.Add(Item);
      Exit;
    end;
    if not LayoutHasSubsets and (Length(Shapers) = 0) then
    begin
      Item.Request := Request;
      Items.Add(Item);
      Exit;
    end;

    // Pick a face for each complete grapheme, then shape contiguous choices together.
    var Choices: TArray<IGpPositionedTextShaper>;
    var Probes: TArray<TGpPositionedText>;
    var Blocked: TArray<Boolean>;
    SetLength(Choices, AAfter - AFirst);
    SetLength(Probes, Length(Choices));
    SetLength(Blocked, Length(Choices));
    for var I := 0 to High(Choices) do
    begin
      Request := SliceRequest(AFirst + I, AFirst + I + 1, AScript);
      var Candidates := Shapers;
      if LayoutHasSubsets then
      begin
        var Font := AFont;
        Font.MatchText := Copy(Request.Text, Request.TextStart + 1, Request.TextLength);
        Candidates := ResolvePositionedShapers(Font);
        Blocked[I] := TextBlocked(Font, Font.MatchText);
      end;
      for var Candidate in Candidates do
        if TGpPositionedText.TryShape(Candidate, Request, Probes[I]) then
        begin
          Choices[I] := Candidate;
          Break;
        end;
    end;
    var Start := 0;
    for var I := 1 to Length(Choices) do
      if (I = Length(Choices)) or (Choices[I] <> Choices[Start]) or (Blocked[I] <> Blocked[Start]) then
      begin
        Request := SliceRequest(AFirst + Start, AFirst + I, AScript);
        var Choice := Choices[Start];
        if Choice = nil then
        begin
          Item := Default(TGpPositionedText);
          Item.Request := Request;
          Items.Add(Item);
        end
        else if I = Start + 1 then
          Items.Add(Probes[Start])
        else if TGpPositionedText.TryShape(Choice, Request, Item) then
          Items.Add(Item)
        else
          for var J := Start to I - 1 do
            Items.Add(Probes[J]);
        Start := I;
      end;
  end;

begin
  Result := nil;
  if (AText.TextLength <= 0) or (AText.TextStart < 0) or
    (AText.TextLength > Length(AText.Text) - AText.TextStart) then Exit;
  Shapers := ResolvePositionedShapers(AFont);
  var Text := Copy(AText.Text, AText.TextStart + 1, AText.TextLength);
  Stops := [0] + TGpTextSegmenter.GraphemeBreaks(Text) + [Length(Text)];
  Items := TList<TGpPositionedText>.Create;
  try
    var First := 0;
    var Script := AText.Script;
    if (Script = 0) and ((Length(Shapers) > 0) or LayoutHasSubsets) then
    begin
      var CodePoints: TArray<Cardinal>;
      var Offsets: TArray<Integer>;
      SplitCodePoints(Text, CodePoints, Offsets);
      var CodeIndex := 0;
      for var I := 0 to High(Stops) - 1 do
      begin
        var Tag: UInt32 := 0;
        while (CodeIndex < Length(Offsets)) and (Offsets[CodeIndex] < Stops[I + 1]) do
        begin
          if Tag = 0 then Tag := TGpUnicodeScriptTag(CodePoints[CodeIndex]);
          Inc(CodeIndex);
        end;
        if Tag = 0 then Continue;
        if (Script <> 0) and (Script <> Tag) then
        begin
          ShapeScript(First, I, Script);
          First := I;
        end;
        Script := Tag;
      end;
    end;
    ShapeScript(First, High(Stops), Script);
    Result := Items.ToArray;
  finally
    Items.Free;
  end;
end;

function TGpTextEngine.MatchFace(const ARequest: TGpFontRequest; out AFace: TGpFontFace): Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.TryMatch(ARequest, AFace);
  if Result and (FSink is TGpWinGdiFontSink) then
  begin
    // Ask GDI for the same synthesized bold or slant that the painter uses.
    if (ARequest.Weight >= 600) and (AFace.Weight < 600) then
      AFace.Weight := ARequest.Weight;
    if AFace.Style = gfsNormal then
      AFace.Style := ARequest.Style;
  end;
end;

procedure TGpTextEngine.FontMetrics(const ARequest: TGpFontRequest; out AAscent, ADescent: Double);
begin
  var Metrics: IGpFontMetricsSink;
  var Face: TGpFontFace;
  if (ARequest.SizePx > 0) and Supports(FSink, IGpFontMetricsSink, Metrics) and
    MatchFace(ARequest, Face) and Metrics.FontMetrics(Face, ARequest.SizePx, AAscent, ADescent) then
    Exit;
  AAscent := ARequest.SizePx * 0.8;
  ADescent := ARequest.SizePx - AAscent;
end;

// ---------- WinGDI sink (38.a/38.c) ----------

function AddFontMemResourceEx(P: Pointer; CJ: Cardinal; PDV: Pointer; var PCFonts: Cardinal): NativeUInt; stdcall;
  external 'gdi32.dll' name 'AddFontMemResourceEx';
function RemoveFontMemResourceEx(H: NativeUInt): LongBool; stdcall;
  external 'gdi32.dll' name 'RemoveFontMemResourceEx';

type
  TGpEnumFontNames = TArray<string>;
  PGpEnumFontNames = ^TGpEnumFontNames;
  TGpEnumFontFaces = TArray<TGpFontFace>;
  PGpEnumFontFaces = ^TGpEnumFontFaces;

function EnumFamiliesCallback(LPElf: PEnumLogFontExW; LPNTM: PTextMetricW; FontType: UINT; LParam: LPARAM): Integer; stdcall;
var
  Name: string;
  I: Integer;
  Found: Boolean;
begin
  Result := 1;
  Name := Trim(LPElf.elfLogFont.lfFaceName);
  if Name = '' then
    Exit;
  Found := False;
  var Names := PGpEnumFontNames(LParam);
  for I := 0 to High(Names^) do
    if SameText(Names^[I], Name) then
      Found := True;
  if not Found then
  begin
    SetLength(Names^, Length(Names^) + 1);
    Names^[High(Names^)] := Name;
  end;
end;

function EnumFacesCallback(LPElf: PEnumLogFontExW; LPNTM: PTextMetricW; FontType: UINT; LParam: LPARAM): Integer; stdcall;
var
  Face: TGpFontFace;
begin
  Result := 1;
  Face := Default(TGpFontFace);
  Face.Family := Trim(LPElf.elfLogFont.lfFaceName);
  Face.Weight := LPElf.elfLogFont.lfWeight;
  if LPElf.elfLogFont.lfItalic <> 0 then
    Face.Style := gfsItalic
  else
    Face.Style := gfsNormal;
  Face.StretchPct := 100; // GDI LOGFONT has no reliable stretch (staged)
  var Faces := PGpEnumFontFaces(LParam);
  Face.FaceId := Length(Faces^);
  Face.IsCustom := False;
  Face.SourceUrl := '';
  SetLength(Faces^, Length(Faces^) + 1);
  Faces^[High(Faces^)] := Face;
end;

destructor TGpWinGdiFontSink.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FMemoryFonts) do
    RemoveFontMemResourceEx(FMemoryFonts[I]);
  inherited Destroy;
end;

function TGpWinGdiFontSink.EnumerateFamilies: TArray<string>;
var
  DC: HDC;
  LF: TLogFontW;
begin
  Result := nil;
  DC := GetDC(0);
  if DC = 0 then
    Exit(nil);
  try
    LF := Default(TLogFontW);
    LF.lfCharSet := DEFAULT_CHARSET;
    EnumFontFamiliesExW(DC, LF, @EnumFamiliesCallback, LPARAM(@Result), 0);
  finally
    ReleaseDC(0, DC);
  end;
end;

function TGpWinGdiFontSink.EnumerateFaces(const AFamily: string): TArray<TGpFontFace>;
var
  DC: HDC;
  LF: TLogFontW;
begin
  Result := nil;
  if Length(AFamily) >= LF_FACESIZE then
    Exit;
  DC := GetDC(0);
  if DC = 0 then
    Exit(nil);
  try
    LF := Default(TLogFontW);
    LF.lfCharSet := DEFAULT_CHARSET;
    StrLCopy(@LF.lfFaceName[0], PWideChar(AFamily), LF_FACESIZE - 1);
    EnumFontFamiliesExW(DC, LF, @EnumFacesCallback, LPARAM(@Result), 0);
  finally
    ReleaseDC(0, DC);
  end;
end;

function TGpWinGdiFontSink.GenericFamily(const AGeneric: string): string;
begin
  if AGeneric = 'serif' then
    Result := 'Times New Roman'
  else if AGeneric = 'sans-serif' then
    Result := 'Arial'
  else if AGeneric = 'monospace' then
    Result := 'Courier New'
  else if AGeneric = 'cursive' then
    Result := 'Comic Sans MS'
  else if AGeneric = 'fantasy' then
    Result := 'Impact'
  else if (AGeneric = 'system-ui') or (AGeneric = 'ui-sans-serif') then
    Result := 'Segoe UI'
  else if AGeneric = 'ui-monospace' then
    Result := 'Consolas'
  else
    Result := '';
end;

function CreateGdiFont(const AFace: TGpFontFace; const ASizePx: Double): HFONT;
var
  LF: TLogFontW;
begin
  LF := Default(TLogFontW);
  LF.lfHeight := -Max(1, Round(ASizePx));
  LF.lfWeight := AFace.Weight;
  if AFace.Style <> gfsNormal then
    LF.lfItalic := 1;
  LF.lfCharSet := DEFAULT_CHARSET;
  LF.lfOutPrecision := OUT_DEFAULT_PRECIS;
  LF.lfQuality := CLEARTYPE_QUALITY;
  LF.lfPitchAndFamily := DEFAULT_PITCH;
  StrLCopy(@LF.lfFaceName[0], PWideChar(AFace.Family), LF_FACESIZE - 1);
  Result := CreateFontIndirectW(LF);
end;

function TGpWinGdiFontSink.FontMetrics(const AFace: TGpFontFace; const ASizePx: Double;
  out AAscent, ADescent: Double): Boolean;
begin
  Result := False;
  var Font := CreateGdiFont(AFace, ASizePx);
  if Font = 0 then
    Exit;
  var DC := GetDC(0);
  try
    if DC = 0 then
      Exit;
    var OldFont := SelectObject(DC, Font);
    var Metrics: TTextMetricW;
    Result := GetTextMetricsW(DC, Metrics);
    if Result then
    begin
      AAscent := Metrics.tmAscent;
      ADescent := Metrics.tmDescent;
    end;
    SelectObject(DC, OldFont);
  finally
    if DC <> 0 then
      ReleaseDC(0, DC);
    DeleteObject(Font);
  end;
end;

function TGpWinGdiFontSink.ShapeGlyphs(const AFace: TGpFontFace; const ASizePx: Double;
  const AText: UnicodeString; out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>): Boolean;
var
  DC: HDC;
  Font: HFONT;
  OldFont: HGDIOBJ;
  I, Previous, Fit: Integer;
  GlyphBuf: TArray<Word>;
begin
  AGlyphs := nil;
  AAdvances := nil;
  Result := False;
  if (AText = '') or (ASizePx <= 0) then
    Exit(True);
  Font := CreateGdiFont(AFace, ASizePx);
  if Font = 0 then
    Exit;
  DC := GetDC(0);
  if DC = 0 then
  begin
    DeleteObject(Font);
    Exit;
  end;
  try
    OldFont := SelectObject(DC, Font);
    try
      SetLength(GlyphBuf, Length(AText));
      if GetGlyphIndicesW(DC, PWideChar(AText), Length(AText), @GlyphBuf[0], 0) = GDI_ERROR then // GGO_IDENTITY = 0
        Exit;
      var Extent: TSize;
      var Widths: TArray<Integer>;
      SetLength(Widths, Length(AText));
      if not GetTextExtentExPointW(DC, PWideChar(AText), Length(AText), MaxInt, @Fit, @Widths[0], Extent) then
        Exit;
      SetLength(AAdvances, Length(Widths));
      Previous := 0;
      for I := 0 to High(Widths) do
      begin
        AAdvances[I] := Widths[I] - Previous;
        Previous := Widths[I];
      end;
      AGlyphs := GlyphBuf;
      Result := True;
    finally
      SelectObject(DC, OldFont);
    end;
  finally
    ReleaseDC(0, DC);
    DeleteObject(Font);
  end;
end;

function TGpWinGdiFontSink.AddMemoryFont(const AData: TBytes; const AFamilyHint: string;
  const AWeight: Integer; const AStyle: TGpFontStyleKind): Boolean;
var
  Count: Cardinal;
  H: NativeUInt;
begin
  Result := False;
  if Length(AData) = 0 then
    Exit;
  Count := 0;
  H := AddFontMemResourceEx(@AData[0], Cardinal(Length(AData)), nil, Count);
  if (H <> 0) and (Count > 0) then
  begin
    SetLength(FMemoryFonts, Length(FMemoryFonts) + 1);
    FMemoryFonts[High(FMemoryFonts)] := H;
    Result := True;
  end;
end;

function TGpWinGdiFontSink.Outlines(const ARun: TGpGlyphRun): TArray<TGpGlyphOutline>;
const
  NativeGlyphOutline = 2 or $0080; // GGO_NATIVE or GGO_GLYPH_INDEX
  LineSegment = 1;
  QuadraticSpline = 2;
  CubicSpline = 3;
var
  DC: HDC;
  Matrix: TMat2;

  function Point(const P: TPointFX): TGpPointF;
  begin
    Result := TGpPointF.Create(P.x.value + P.x.fract / 65536, -P.y.value - P.y.fract / 65536);
  end;

  function Mix(const A, B: TGpPointF; T: Double): TGpPointF;
  begin
    Result := TGpPointF.Create(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T);
  end;

  function ReadOutline(Glyph: Word): TGpGlyphOutline;
  var
    Metrics: TGlyphMetrics;
  begin
    Result := nil;
    if Glyph = $FFFF then
      Exit;
    var Size := GetGlyphOutlineW(DC, Glyph, NativeGlyphOutline, Metrics, 0, nil, Matrix);
    if (Size = 0) or (Size = GDI_ERROR) or (Size > 1024 * 1024) then
      Exit;
    var Data: TBytes;
    SetLength(Data, Size);
    if GetGlyphOutlineW(DC, Glyph, NativeGlyphOutline, Metrics, Size, @Data[0], Matrix) <> Size then
      Exit;
    var Contours := TList<TGpGlyphContour>.Create;
    var Segments := TList<TGpGlyphSegment>.Create;
    try
      var Offset := 0;
      while Offset + SizeOf(TTTPolygonHeader) <= Length(Data) do
      begin
        var Header := PTTPolygonHeader(@Data[Offset]);
        if (Header.cb < SizeOf(TTTPolygonHeader)) or (Header.cb > Cardinal(Length(Data) - Offset)) then
          Exit;
        var Last := Offset + Integer(Header.cb);
        var Contour: TGpGlyphContour;
        Contour.Start := Point(Header.pfxStart);
        var Previous := Contour.Start;
        Inc(Offset, SizeOf(TTTPolygonHeader));
        Segments.Clear;
        while Offset + 4 <= Last do
        begin
          var Curve := PTTPolyCurve(@Data[Offset]);
          var Count := Integer(Curve.cpfx);
          Inc(Offset, 4);
          if (Count = 0) or (Count > (Last - Offset) div SizeOf(TPointFX)) then
            Exit;
          var Index := 0;
          while Index < Count do
          begin
            var S := Default(TGpGlyphSegment);
            var P := Point(PPointFX(@Data[Offset + Index * SizeOf(TPointFX)])^);
            Inc(Index);
            S.Finish := P;
            case Curve.wType of
              LineSegment: ;
              QuadraticSpline:
                begin
                  if Index >= Count then
                    Exit;
                  S.Finish := Point(PPointFX(@Data[Offset + Index * SizeOf(TPointFX)])^);
                  if Index + 1 = Count then
                    Inc(Index)
                  else
                    S.Finish := Mix(P, S.Finish, 0.5);
                  S.Cubic := True;
                  S.Control1 := Mix(Previous, P, 2 / 3);
                  S.Control2 := Mix(S.Finish, P, 2 / 3);
                end;
              CubicSpline:
                begin
                  if Index + 1 >= Count then
                    Exit;
                  S.Cubic := True;
                  S.Control1 := P;
                  S.Control2 := Point(PPointFX(@Data[Offset + Index * SizeOf(TPointFX)])^);
                  S.Finish := Point(PPointFX(@Data[Offset + (Index + 1) * SizeOf(TPointFX)])^);
                  Inc(Index, 2);
                end;
            else
              Exit;
            end;
            Segments.Add(S);
            Previous := S.Finish;
          end;
          Inc(Offset, Count * SizeOf(TPointFX));
        end;
        if Offset <> Last then
          Exit;
        Contour.Segments := Segments.ToArray;
        Contours.Add(Contour);
      end;
      if Offset = Length(Data) then
        Result := Contours.ToArray;
    finally
      Segments.Free;
      Contours.Free;
    end;
  end;

begin
  SetLength(Result, Length(ARun.Glyphs));
  if (Length(Result) = 0) or (ARun.Face.Family = '') or (ARun.SizePx <= 0) then
    Exit;
  var Font := CreateGdiFont(ARun.Face, ARun.SizePx);
  if Font = 0 then
    Exit;
  DC := GetDC(0);
  try
    if DC = 0 then
      Exit;
    var Old := SelectObject(DC, Font);
    var Cache := TDictionary<Word, TGpGlyphOutline>.Create;
    try
      Matrix := Default(TMat2);
      Matrix.eM11.value := 1;
      Matrix.eM22.value := 1;
      for var I := 0 to High(Result) do
      begin
        var Glyph := ARun.Glyphs[I];
        if not Cache.TryGetValue(Glyph, Result[I]) then
        begin
          Result[I] := ReadOutline(Glyph);
          Cache.Add(Glyph, Result[I]);
        end;
      end;
    finally
      Cache.Free;
      SelectObject(DC, Old);
    end;
  finally
    if DC <> 0 then
      ReleaseDC(0, DC);
    DeleteObject(Font);
  end;
end;

initialization

finalization
  TGpTextEngine.FreeShared;

end.
