{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.HarfBuzz.Api;

{$ALIGN 8}

interface

const
  GpHarfBuzzMajor = 12;
  GpHarfBuzzMinor = 3;
  GpHarfBuzzMicro = 2;
  HbMemoryModeDuplicate = 0;
  HbDirectionLtr = 4;
  HbDirectionRtl = 5;
  HbDirectionTtb = 6;
  HbDirectionBtt = 7;
  HbGlyphFlagUnsafeToBreak = 1;

type
  THbBlob = type Pointer;
  THbFace = type Pointer;
  THbFont = type Pointer;
  THbBuffer = type Pointer;
  THbDrawFuncs = type Pointer;
  THbBool = type Int32;
  THbLanguage = type Pointer;

  PHbFeature = ^THbFeature;
  THbFeature = record
    Tag, Value, Start, Finish: UInt32;
  end;

  PHbVariation = ^THbVariation;
  THbVariation = record
    Tag: UInt32;
    Value: Single;
  end;

  THbFontExtents = record
    Ascender, Descender, LineGap: Int32;
    Reserved: array[0..8] of Int32;
  end;

  PHbGlyphInfo = ^THbGlyphInfo;
  THbGlyphInfo = record
    Codepoint, Mask, Cluster, Reserved1, Reserved2: UInt32;
  end;

  PHbGlyphPosition = ^THbGlyphPosition;
  THbGlyphPosition = record
    XAdvance, YAdvance, XOffset, YOffset: Int32;
    Reserved: UInt32;
  end;

  PHbDrawState = ^THbDrawState;
  THbDrawState = record
    PathOpen: THbBool;
    PathStartX, PathStartY, CurrentX, CurrentY: Single;
    Reserved: array[0..6] of UInt32;
  end;

  THbDestroyFunc = procedure(Data: Pointer); cdecl;
  THbDrawPointFunc = procedure(Funcs: THbDrawFuncs; DrawData: Pointer;
    State: PHbDrawState; X, Y: Single; UserData: Pointer); cdecl;
  THbDrawQuadraticFunc = procedure(Funcs: THbDrawFuncs; DrawData: Pointer;
    State: PHbDrawState; CX, CY, X, Y: Single; UserData: Pointer); cdecl;
  THbDrawCubicFunc = procedure(Funcs: THbDrawFuncs; DrawData: Pointer;
    State: PHbDrawState; C1X, C1Y, C2X, C2Y, X, Y: Single; UserData: Pointer); cdecl;
  THbDrawCloseFunc = procedure(Funcs: THbDrawFuncs; DrawData: Pointer;
    State: PHbDrawState; UserData: Pointer); cdecl;

  TGpHarfBuzzApi = record
    Version: procedure(out Major, Minor, Micro: UInt32); cdecl;
    BlobCreateOrFail: function(Data: PAnsiChar; Length: UInt32; Mode: Int32;
      UserData: Pointer; Destroy: THbDestroyFunc): THbBlob; cdecl;
    BlobDestroy: procedure(Blob: THbBlob); cdecl;
    BlobGetLength: function(Blob: THbBlob): UInt32; cdecl;
    FaceCount: function(Blob: THbBlob): UInt32; cdecl;
    FaceCreate: function(Blob: THbBlob; Index: UInt32): THbFace; cdecl;
    FaceDestroy: procedure(Face: THbFace); cdecl;
    FaceMakeImmutable: procedure(Face: THbFace); cdecl;
    FaceGetGlyphCount: function(Face: THbFace): UInt32; cdecl;
    FaceGetUpem: function(Face: THbFace): UInt32; cdecl;
    FaceReferenceTable: function(Face: THbFace; Tag: UInt32): THbBlob; cdecl;
    FontCreate: function(Face: THbFace): THbFont; cdecl;
    FontDestroy: procedure(Font: THbFont); cdecl;
    FontGetFace: function(Font: THbFont): THbFace; cdecl;
    FontSetScale: procedure(Font: THbFont; XScale, YScale: Int32); cdecl;
    FontSetVariations: procedure(Font: THbFont; Variations: PHbVariation; Count: UInt32); cdecl;
    FontGetExtentsForDirection: procedure(Font: THbFont; Direction: Int32;
      out Extents: THbFontExtents); cdecl;
    OtFontSetFuncs: procedure(Font: THbFont); cdecl;
    BufferCreate: function: THbBuffer; cdecl;
    BufferDestroy: procedure(Buffer: THbBuffer); cdecl;
    BufferAllocationSuccessful: function(Buffer: THbBuffer): THbBool; cdecl;
    BufferAddUtf16: procedure(Buffer: THbBuffer; Text: PWord; TextLength: Int32;
      ItemOffset: UInt32; ItemLength: Int32); cdecl;
    BufferGuessSegmentProperties: procedure(Buffer: THbBuffer); cdecl;
    BufferSetDirection: procedure(Buffer: THbBuffer; Direction: Int32); cdecl;
    BufferGetDirection: function(Buffer: THbBuffer): Int32; cdecl;
    BufferSetScript: procedure(Buffer: THbBuffer; Script: UInt32); cdecl;
    BufferSetLanguage: procedure(Buffer: THbBuffer; Language: THbLanguage); cdecl;
    ScriptFromIso15924Tag: function(Tag: UInt32): UInt32; cdecl;
    LanguageFromString: function(Text: PAnsiChar; Length: Int32): THbLanguage; cdecl;
    BufferGetGlyphInfos: function(Buffer: THbBuffer; out Length: UInt32): PHbGlyphInfo; cdecl;
    BufferGetGlyphPositions: function(Buffer: THbBuffer; out Length: UInt32): PHbGlyphPosition; cdecl;
    GlyphInfoGetGlyphFlags: function(Info: PHbGlyphInfo): UInt32; cdecl;
    Shape: procedure(Font: THbFont; Buffer: THbBuffer; Features: PHbFeature;
      FeatureCount: UInt32); cdecl;
    ShapeFull: function(Font: THbFont; Buffer: THbBuffer; Features: PHbFeature;
      FeatureCount: UInt32; Shapers: PPAnsiChar): THbBool; cdecl;
    DrawFuncsCreate: function: THbDrawFuncs; cdecl;
    DrawFuncsDestroy: procedure(Funcs: THbDrawFuncs); cdecl;
    DrawFuncsSetMoveTo: procedure(Funcs: THbDrawFuncs; Callback: THbDrawPointFunc;
      UserData: Pointer; Destroy: THbDestroyFunc); cdecl;
    DrawFuncsSetLineTo: procedure(Funcs: THbDrawFuncs; Callback: THbDrawPointFunc;
      UserData: Pointer; Destroy: THbDestroyFunc); cdecl;
    DrawFuncsSetQuadraticTo: procedure(Funcs: THbDrawFuncs; Callback: THbDrawQuadraticFunc;
      UserData: Pointer; Destroy: THbDestroyFunc); cdecl;
    DrawFuncsSetCubicTo: procedure(Funcs: THbDrawFuncs; Callback: THbDrawCubicFunc;
      UserData: Pointer; Destroy: THbDestroyFunc); cdecl;
    DrawFuncsSetClosePath: procedure(Funcs: THbDrawFuncs; Callback: THbDrawCloseFunc;
      UserData: Pointer; Destroy: THbDestroyFunc); cdecl;
    FontDrawGlyph: procedure(Font: THbFont; Glyph: UInt32; Funcs: THbDrawFuncs;
      DrawData: Pointer); cdecl;
    FontDrawGlyphOrFail: function(Font: THbFont; Glyph: UInt32; Funcs: THbDrawFuncs;
      DrawData: Pointer): THbBool; cdecl;
  end;

implementation

end.
