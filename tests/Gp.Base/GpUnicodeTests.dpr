{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpUnicodeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Character,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas';
procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

const
  MathBoldA = $1D400;   // U+1D400 astral letter
  Emoji = $1F600;       // U+1F600

var
  S: UnicodeString;
  CPs: TArray<Cardinal>;

begin
  ReportMemoryLeaksOnShutdown := True;

  // --- code point iteration ---
  Check(TGpUnicode.CodePointCount('abc') = 3, 'ascii count');
  Check(TGpUnicode.CodePointCount('') = 0, 'empty count');
  Check(TGpUnicode.CodePointCount(#$00E9 + 'x') = 2, 'bmp count');

  S := #$D835 + #$DC00;   // U+1D400 surrogate pair
  Check(Length(S) = 2, 'astral utf16 len 2');
  Check(TGpUnicode.CodePointCount(S) = 1, 'astral count 1');
  CPs := TGpUnicode.CodePoints(S);
  Check((Length(CPs) = 1) and (CPs[0] = MathBoldA), 'astral codepoint');

  S := 'a' + #$D835 + #$DC00 + 'z';
  CPs := TGpUnicode.CodePoints(S);
  Check(Length(CPs) = 3, 'mixed count');
  Check((CPs[0] = Ord('a')) and (CPs[1] = MathBoldA) and (CPs[2] = Ord('z')), 'mixed values');
  Check(TGpUnicode.CodePointCount(S) = 3, 'mixed CodePointCount');

  // emoji
  CPs := TGpUnicode.CodePoints(TGpUnicode.CodePointToString(Emoji));
  Check((Length(CPs) = 1) and (CPs[0] = Emoji), 'emoji roundtrip');

  // combining mark stays separate code point
  CPs := TGpUnicode.CodePoints('e' + #$0301);
  Check((Length(CPs) = 2) and (CPs[1] = $0301), 'combining separate');

  // for-in over code points
  var Sum: Cardinal := 0;
  for var CP in TGpUnicode.CodePoints('a' + #$D835 + #$DC00 + 'c') do
    Sum := Sum + CP;
  Check(Sum = Ord('a') + MathBoldA + Ord('c'), 'for-in codepoints');

  // surrogate helpers
  Check(TGpUnicode.IsHighSurrogate(#$D835) and TGpUnicode.IsLowSurrogate(#$DC00), 'surrogate classify');
  Check(TGpUnicode.IsSurrogate(#$D835) and (not TGpUnicode.IsSurrogate('a')), 'IsSurrogate');
  Check(TGpUnicode.SurrogatePairToCodePoint(#$D835, #$DC00) = MathBoldA, 'pair to cp');
  Check(TGpUnicode.CodePointToString(MathBoldA) = #$D835 + #$DC00, 'cp to pair');
  Check(TGpUnicode.CodePointToString(Ord('x')) = 'x', 'cp to char');

  // --- general category ---
  Check(TGpUnicode.IsLetter('a'), 'letter a');
  Check(TGpUnicode.IsLetter(#$00E9), 'letter e-acute');
  Check(not TGpUnicode.IsLetter('5'), 'not letter digit');
  Check(TGpUnicode.IsDigit('5'), 'digit');
  Check(not TGpUnicode.IsDigit('a'), 'not digit');
  Check(TGpUnicode.IsLetterOrDigit('a') and TGpUnicode.IsLetterOrDigit('5'), 'letterordigit');
  Check(TGpUnicode.IsCombiningMark(#$0301), 'combining mark');
  Check(not TGpUnicode.IsCombiningMark('a'), 'not combining');
  Check(TGpUnicode.Category('a') = TUnicodeCategory.ucLowercaseLetter, 'category lowercase');
  Check(TGpUnicode.Category('A') = TUnicodeCategory.ucUppercaseLetter, 'category uppercase');
  Check(TGpUnicode.Category('5') = TUnicodeCategory.ucDecimalNumber, 'category number');
  Check(TGpUnicode.CategoryOfCodePoint(MathBoldA) = TUnicodeCategory.ucUppercaseLetter, 'astral category');
  Check(TGpUnicode.IsIDStartCodePoint(MathBoldA), 'astral ID_Start');

  // --- whitespace ---
  Check(TGpUnicode.IsWhiteSpace(#9), 'tab ws');
  Check(TGpUnicode.IsWhiteSpace(#32), 'space ws');
  Check(TGpUnicode.IsWhiteSpace(#$00A0), 'nbsp ws');
  Check(TGpUnicode.IsWhiteSpace(#$000B), 'vtab ws');
  Check(not TGpUnicode.IsWhiteSpace('a'), 'not ws');
  Check(TGpUnicode.IsWhiteSpaceCodePoint(9), 'ws codepoint');

  // --- ID_Start / ID_Continue ---
  Check(TGpUnicode.IsIDStart('a'), 'idstart a');
  Check(TGpUnicode.IsIDStart(#$00E9), 'idstart e-acute');
  Check(not TGpUnicode.IsIDStart('5'), 'not idstart digit');
  Check(not TGpUnicode.IsIDStart('_'), 'not idstart underscore');
  Check(not TGpUnicode.IsIDStart('$'), 'not idstart dollar');
  Check(not TGpUnicode.IsIDStart(#$0301), 'not idstart combining');
  Check(TGpUnicode.IsIDContinue('a'), 'idcontinue a');
  Check(TGpUnicode.IsIDContinue('5'), 'idcontinue digit');
  Check(TGpUnicode.IsIDContinue('_'), 'idcontinue underscore');
  Check(TGpUnicode.IsIDContinue(#$0301), 'idcontinue combining');
  Check(not TGpUnicode.IsIDContinue('$'), 'not idcontinue dollar');
  Check(not TGpUnicode.IsIDContinue(#32), 'not idcontinue space');

  // --- case folding ---
  Check(TGpUnicode.ToUpper('a') = 'A', 'toupper');
  Check(TGpUnicode.ToLower('A') = 'a', 'tolower');
  Check(TGpUnicode.ToUpper(#$00E9) = #$00C9, 'toupper accented');   // é -> É
  Check(TGpUnicode.ToLower(#$00C9) = #$00E9, 'tolower accented');
  Check(TGpUnicode.SimpleCaseFold('A') = 'a', 'casefold');
  Check(TGpUnicode.ToUpperText('aBc') = 'ABC', 'toupper text');
  Check(TGpUnicode.ToLowerText('aBc') = 'abc', 'tolower text');
  Check(TGpUnicode.FoldCase('AbC') = 'abc', 'foldcase');

  // --- Canonical_Combining_Class (64.g: Gp.UnicodeTables, Unicode 17.0) ---
  Check(TGpUnicode.CanonicalCombiningClass(#$0301) = 230, 'ccc acute 230');
  Check(TGpUnicode.CanonicalCombiningClassCodePoint($0301) = 230, 'ccc acute codepoint');
  Check(TGpUnicode.CanonicalCombiningClass(#$0315) = 232, 'ccc comma above right 232');
  Check(TGpUnicode.CanonicalCombiningClass(#$0591) = 220, 'ccc hebrew accent 220');
  Check(TGpUnicode.CanonicalCombiningClass(#$064B) = 27, 'ccc arabic fathatan 27');
  Check(TGpUnicode.CanonicalCombiningClass(#$094D) = 9, 'ccc devanagari virama 9');
  Check(TGpUnicode.CanonicalCombiningClassCodePoint($302A) = 218, 'ccc ideographic tone 218');
  Check(TGpUnicode.CanonicalCombiningClassCodePoint($1D165) = 216, 'ccc musical stem 216');
  Check(TGpUnicode.CanonicalCombiningClass(#$034F) = 0, 'ccc graphheme joiner 0');
  Check(TGpUnicode.CanonicalCombiningClass('a') = 0, 'ccc ascii 0');
  Check(TGpUnicode.CanonicalCombiningClass(#$1160) = 0, 'ccc hangul filler 0');
  Check(TGpUnicode.CanonicalCombiningClassCodePoint($110000) = 0, 'ccc out of range 0');

  // --- Default_Ignorable_Code_Point (64.g: Gp.UnicodeTables, Unicode 17.0) ---
  Check(TGpUnicode.IsDefaultIgnorable(#$00AD), 'di soft hyphen');
  Check(TGpUnicode.IsDefaultIgnorable(#$034F), 'di grapheme joiner');
  Check(TGpUnicode.IsDefaultIgnorable(#$200B), 'di zero width space');
  Check(TGpUnicode.IsDefaultIgnorable(#$2060), 'di word joiner');
  Check(TGpUnicode.IsDefaultIgnorable(#$2065), 'di reserved 2065');
  Check(TGpUnicode.IsDefaultIgnorable(#$180E), 'di mongolian vowel separator');
  Check(TGpUnicode.IsDefaultIgnorable(#$FEFF), 'di zero width no-break space');
  Check(TGpUnicode.IsDefaultIgnorable(#$FE00), 'di variation selector 1');
  Check(not TGpUnicode.IsDefaultIgnorable('a'), 'di ascii false');
  Check(not TGpUnicode.IsDefaultIgnorable(#$0301), 'di combining acute false');
  Check(not TGpUnicode.IsDefaultIgnorable(#$FFFD), 'di replacement false');
  Check(not TGpUnicode.IsDefaultIgnorable(#$FFFF), 'di noncharacter false');
  Check(TGpUnicode.IsDefaultIgnorableCodePoint($E0020), 'di tag space (astral)');
  Check(TGpUnicode.IsDefaultIgnorableCodePoint($1D173), 'di musical combining 1D173');
  Check(TGpUnicode.IsDefaultIgnorableCodePoint($1BCA0), 'di 1BCA0');
  Check(not TGpUnicode.IsDefaultIgnorableCodePoint($110000), 'di out of range false');

  Writeln('PASS');
end.
