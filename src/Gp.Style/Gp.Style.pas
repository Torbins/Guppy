{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Style;

// Gp.Style — computed style on top of Gp.Css.
// Reference (algorithms only, no linkage): firefox/layout/style, firefox/servo.
// Builds on Gp.Css cascade matching; adds a *staged property subset*:
//   - inheritance for inherited properties (per CSS inheritance table, subset)
//   - initial values for a staged property set
//   - `inherit`, `initial`, `unset`, `revert` keywords
//   - `var(--custom-prop, fallback)` resolution with spec cycle detection
//     (32.e): cyclic/missing references are guaranteed-invalid -> fallback,
//     else invalid at computed-value time (unset behavior)
//   - custom properties `--x` (inherited; initial = guaranteed-invalid/empty),
//     plus @property registration (32.e)
// `revert` (32.b, origin rollback) and `revert-layer` (CSS Cascade 5)
// resolved by Gp.Css before inheritance; `all` expanded there too (32.c).
// `@media`/`@supports`/`@layer` in cascade via Gp.Css; default media
// context (screen 1024x768 landscape light); `ComputedStyleCtx` /
// `ComputedStyleFromCtx` accept `TGpMediaContext`.
// NOT full CSS: no origin reversal, no CSS nesting,
// `margin`/`padding` + `border-width`/`border-style`/`border-color` 4-value + `overflow` 1/2-value + `border` (all-sides) shorthand expansion staged (explicit longhand
// wins; no shorthand-vs-longhand ordering across origins/orders);
// no full shorthand expansion / property normalization,
// no computed-value type conversion. `@scope` (32.d) is in Gp.Css.
// Unsupported = not supported; unknown props passed through.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, Gp.Dom, Gp.Css;

type
  TGpStyledProperty = record
    Name: string;
    Value: string;
  end;

  TGpStyledPropertyList = TArray<TGpStyledProperty>;

  // O(1) name -> position index over a computed style's items (first
  // occurrence wins, matching the linear-scan semantics). Held through
  // an interface so records can be copied freely without ownership
  // hazards; built by TGpComputedStyle.Create for larger styles.
  IGpComputedStyleIndex = interface
    ['{7E3A9C21-4B5D-4E8F-9A01-2C3D4E5F6071}']
    function TryGetIndex(const AKey: string; out AIndex: Integer): Boolean;
  end;

  TGpComputedStyleIndex = class(TInterfacedObject, IGpComputedStyleIndex)
  private
    FMap: TDictionary<string, Integer>;
  public
    constructor Create(const AItems: TGpStyledPropertyList);
    destructor Destroy; override;
    function TryGetIndex(const AKey: string; out AIndex: Integer): Boolean;
  end;

  TGpComputedStyle = record
  private
    FItems: TGpStyledPropertyList;
    FIndex: IGpComputedStyleIndex;
    FSvgPresentationTransform, FSvgDeclaredTransformOrigin: Boolean;
  public
    class function Create(const AItems: TGpStyledPropertyList): TGpComputedStyle; static;
    function Count: Integer; inline;
    function HasProperty(const AName: string): Boolean;
    function GetPropertyValue(const AName: string): string; // '' when absent
    function TryGetPropertyValue(const AName: string; out AValue: string): Boolean;
    property Items: TGpStyledPropertyList read FItems;
    property SvgPresentationTransform: Boolean read FSvgPresentationTransform;
    property SvgDeclaredTransformOrigin: Boolean read FSvgDeclaredTransformOrigin;
  end;

  TGpStylePropInfo = record
    Name: string;
    Initial: string;
    Inherit: Boolean;
  end;

  TGpStyle = record
  public
    // staged property table (subset; see header)
    class function StagedProperties: TArray<TGpStylePropInfo>; static;
    class function IsInheritedProperty(const AName: string): Boolean; static;
    class function InitialValue(const AName: string): string; static;

    // computed style for element; recursively computes parent chain
    class function ComputedStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpComputedStyle; static;
    // as ComputedStyle with explicit media context (@media/@supports); default = screen 1024x768 landscape light
    class function ComputedStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpComputedStyle; static;
    // explicit parent (caller-built), nil = no parent
    class function ComputedStyleFrom(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean): TGpComputedStyle; static;
    class function ComputedStyleFromCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean): TGpComputedStyle; static;
    // Pseudo-element computed style (31.b): cascade restricted to
    // APseudo ('::before' etc.); inherited properties and custom
    // properties come from the originating element's computed style.
    class function ComputedStyleForPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const APseudo: string): TGpComputedStyle; static;
    class function ComputedStyleForPseudoCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const APseudo: string): TGpComputedStyle; static;
    class function ComputedStyleFromCtxPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean; const APseudo: string): TGpComputedStyle; static;
    // @starting-style values (35.f, staged): the cascaded declarations
    // from @starting-style rules only (no inheritance/initial filling,
    // no typed-value resolution) — enough to seed a transition from.
    class function StartingStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpComputedStyle; static;

    // `var()` resolution against a custom-property provider
    class function ResolveValue(const AValue: string; const ACustomProps: TGpComputedStyle; const ADepth: Integer = 0): string; static;
    // Resolve deferred px-and-percentage math against a definite layout basis.
    class function TryResolveLengthPercentage(const AValue: string; APercentBasis: Double;
      out APx: Double): Boolean; static;
    class function TryResolveSvgLength(const AValue: string; APercentBasis, AFont, ARootFont,
      AViewportWidth, AViewportHeight: Double;
      out APx: Double): Boolean; static;
  end;

implementation

uses
  System.StrUtils,
  Gp.Color, // modern color computed-value serialization (33.b/33.d)
  System.Math; // Min/Max for viewport units

function IsCustomProperty(const Name: string): Boolean; inline;
begin
  Result := (Length(Name) >= 2) and (Name[1] = '-') and (Name[2] = '-');
end;

function AsciiLower(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

function PropKey(const Name: string): string; inline;
begin
  if IsCustomProperty(Name) then
    Result := Name
  else
    Result := AsciiLower(Name);
end;

// Allocation-free equivalent of PropKey(A) = PropKey(B).
function PropNameEquals(const A, B: string): Boolean; inline;
var
  I, N: Integer;
  Ca, Cb: Char;
begin
  if IsCustomProperty(A) or IsCustomProperty(B) then
    Exit(A = B);
  N := Length(A);
  if N <> Length(B) then
    Exit(False);
  for I := 1 to N do
  begin
    Ca := A[I];
    Cb := B[I];
    if Ca = Cb then
      Continue;
    if (Ca >= 'A') and (Ca <= 'Z') then
      Ca := Char(Ord(Ca) + 32);
    if (Cb >= 'A') and (Cb <= 'Z') then
      Cb := Char(Ord(Cb) + 32);
    if Ca <> Cb then
      Exit(False);
  end;
  Result := True;
end;

// Cached staged-property table + name index (built once from the
// Gp.Css registry; see TGpStyle.StagedProperties).
var
  GStagedCache: TArray<TGpStylePropInfo> = nil;
  GStagedIndex: TDictionary<string, Integer> = nil;
  GCssNumberFormat: TFormatSettings;

constructor TGpComputedStyleIndex.Create(const AItems: TGpStyledPropertyList);
var
  I: Integer;
  Key: string;
begin
  inherited Create;
  FMap := TDictionary<string, Integer>.Create(Length(AItems));
  for I := 0 to High(AItems) do
  begin
    Key := PropKey(AItems[I].Name);
    if not FMap.ContainsKey(Key) then
      FMap.Add(Key, I);
  end;
end;

destructor TGpComputedStyleIndex.Destroy;
begin
  FMap.Free;
  inherited Destroy;
end;

function TGpComputedStyleIndex.TryGetIndex(const AKey: string; out AIndex: Integer): Boolean;
begin
  Result := FMap.TryGetValue(AKey, AIndex);
end;

// ---------- typed length evaluation (33.b) ----------
// Lengths resolve to px at computed-value time: em against the
// property's font-size basis (parent for font-size itself), rem
// against the root element's font-size, vw/vh against the media
// context viewport, % only where a basis exists (font-size against
// the parent, line-height against own font-size; elsewhere % stays
// specified per spec). ch/ex use a 0.5em approximation (no font
// metrics in Gp.Text yet — staged).

type
  TGpLengthContext = record
    EmPx: Double;
    RemPx: Double;
    PercentBasisPx: Double;
    PercentOk: Boolean;
    ViewportW: Double;
    ViewportH: Double;
    ContainerW: Double; // negative denotes an unavailable basis
    ContainerH: Double;
    PixelsAndPercentOnly: Boolean;
  end;

  TGpCssNumber = record
    V: Double;
    IsLength: Boolean;
  end;

function FormatPxValue(const AV: Double): string;
var
  S: string;
begin
  S := FloatToStr(Round(AV * 10000) / 10000, GCssNumberFormat);
  Result := S + 'px';
end;

function TryEvalLengthExpr(const AValue: string; const ACtx: TGpLengthContext; out AResult: TGpCssNumber): Boolean;
var
  S: string;
  PosIdx: Integer;
  Failed: Boolean;

  procedure SkipWs;
  begin
    while (PosIdx <= Length(S)) and (S[PosIdx] <= ' ') do
      Inc(PosIdx);
  end;

  function ParseExpr: TGpCssNumber; forward;

  function ParseAtom: TGpCssNumber;
  var
    Start, I: Integer;
    NumStr, UnitStr: string;
    Num: Double;
    FuncName: string;
    Args: TArray<TGpCssNumber>;
    Arg: TGpCssNumber;
  begin
    Result.V := 0;
    Result.IsLength := False;
    SkipWs;
    if Failed then
      Exit;
    if PosIdx > Length(S) then
    begin
      Failed := True;
      Exit;
    end;
    if S[PosIdx] = '(' then
    begin
      Inc(PosIdx);
      Result := ParseExpr;
      SkipWs;
      if (PosIdx > Length(S)) or (S[PosIdx] <> ')') then
        Failed := True
      else
        Inc(PosIdx);
      Exit;
    end;
    // function?
    Start := PosIdx;
    while (PosIdx <= Length(S)) and (CharInSet(S[PosIdx], ['a'..'z', 'A'..'Z', '-'])) do
      Inc(PosIdx);
    if (PosIdx <= Length(S)) and (S[PosIdx] = '(') and (PosIdx > Start) then
    begin
      FuncName := AsciiLower(Copy(S, Start, PosIdx - Start));
      Inc(PosIdx); // past '('
      Args := nil;
      SkipWs;
      if (PosIdx <= Length(S)) and (S[PosIdx] = ')') then
      begin
        Inc(PosIdx);
        Failed := True;
        Exit;
      end;
      while True do
      begin
        Arg := ParseExpr;
        if Failed then
          Exit;
        SetLength(Args, Length(Args) + 1);
        Args[High(Args)] := Arg;
        SkipWs;
        if (PosIdx <= Length(S)) and (S[PosIdx] = ',') then
        begin
          Inc(PosIdx);
          Continue;
        end;
        Break;
      end;
      SkipWs;
      if (PosIdx > Length(S)) or (S[PosIdx] <> ')') then
      begin
        Failed := True;
        Exit;
      end;
      Inc(PosIdx);
      if FuncName = 'calc' then
      begin
        if Length(Args) <> 1 then
        begin
          Failed := True;
          Exit;
        end;
        Result := Args[0];
      end
      else if FuncName = 'min' then
      begin
        if Length(Args) = 0 then
        begin
          Failed := True;
          Exit;
        end;
        Result := Args[0];
        for I := 1 to High(Args) do
        begin
          if Args[I].IsLength <> Result.IsLength then
            Failed := True;
          if Args[I].V < Result.V then
            Result := Args[I];
        end;
      end
      else if FuncName = 'max' then
      begin
        if Length(Args) = 0 then
        begin
          Failed := True;
          Exit;
        end;
        Result := Args[0];
        for I := 1 to High(Args) do
        begin
          if Args[I].IsLength <> Result.IsLength then
            Failed := True;
          if Args[I].V > Result.V then
            Result := Args[I];
        end;
      end
      else if FuncName = 'clamp' then
      begin
        if Length(Args) <> 3 then
        begin
          Failed := True;
          Exit;
        end;
        Result := Args[1];
        if Args[0].IsLength <> Result.IsLength then
          Failed := True;
        if Args[2].IsLength <> Result.IsLength then
          Failed := True;
        Result.V := Max(Args[0].V, Min(Result.V, Args[2].V));
      end
      else
        Failed := True;
      Exit;
    end;
    PosIdx := Start;
    // number with optional unit / %
    I := PosIdx;
    if (I <= Length(S)) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    var SeenDigit := False;
    while (I <= Length(S)) and (((S[I] >= '0') and (S[I] <= '9')) or (S[I] = '.')) do
    begin
      if (S[I] >= '0') and (S[I] <= '9') then
        SeenDigit := True;
      Inc(I);
    end;
    if not SeenDigit then
    begin
      Failed := True;
      Exit;
    end;
    if (I < Length(S)) and CharInSet(S[I], ['e', 'E']) then
    begin
      var Exponent := I + 1;
      if CharInSet(S[Exponent], ['+', '-']) then
        Inc(Exponent);
      if (Exponent <= Length(S)) and CharInSet(S[Exponent], ['0'..'9']) then
      begin
        I := Exponent + 1;
        while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
          Inc(I);
      end;
    end;
    NumStr := Copy(S, PosIdx, I - PosIdx);
    if not TryStrToFloat(NumStr, Num, GCssNumberFormat) then
    begin
      Failed := True;
      Exit;
    end;
    PosIdx := I;
    Start := PosIdx;
    while (PosIdx <= Length(S)) and (CharInSet(S[PosIdx], ['a'..'z', 'A'..'Z', '%'])) do
      Inc(PosIdx);
    UnitStr := AsciiLower(Copy(S, Start, PosIdx - Start));
    Result.V := Num;
    Result.IsLength := UnitStr <> '';
    if UnitStr = '' then
      Exit;
    if ACtx.PixelsAndPercentOnly and (UnitStr <> 'px') and (UnitStr <> '%') then
    begin
      Failed := True;
      Exit;
    end;
    if UnitStr = '%' then
    begin
      if not ACtx.PercentOk then
      begin
        Failed := True;
        Exit;
      end;
      Result.V := Num / 100 * ACtx.PercentBasisPx;
    end
    else if UnitStr = 'px' then
      Result.V := Num
    else if UnitStr = 'em' then
      Result.V := Num * ACtx.EmPx
    else if UnitStr = 'rem' then
      Result.V := Num * ACtx.RemPx
    else if UnitStr = 'vw' then
    begin
      if ACtx.ViewportW <= 0 then Failed := True
      else Result.V := Num * ACtx.ViewportW / 100;
    end
    else if UnitStr = 'vh' then
    begin
      if ACtx.ViewportH <= 0 then Failed := True
      else Result.V := Num * ACtx.ViewportH / 100;
    end
    else if UnitStr = 'vmin' then
    begin
      if (ACtx.ViewportW <= 0) or (ACtx.ViewportH <= 0) then Failed := True
      else Result.V := Num * Min(ACtx.ViewportW, ACtx.ViewportH) / 100;
    end
    else if UnitStr = 'vmax' then
    begin
      if (ACtx.ViewportW <= 0) or (ACtx.ViewportH <= 0) then Failed := True
      else Result.V := Num * Max(ACtx.ViewportW, ACtx.ViewportH) / 100;
    end
    else if (UnitStr = 'svw') or (UnitStr = 'lvw') or (UnitStr = 'dvw') then
    begin
      if ACtx.ViewportW <= 0 then Failed := True
      else Result.V := Num * ACtx.ViewportW / 100;
    end
    else if (UnitStr = 'svh') or (UnitStr = 'lvh') or (UnitStr = 'dvh') then
    begin
      if ACtx.ViewportH <= 0 then Failed := True
      else Result.V := Num * ACtx.ViewportH / 100;
    end
    else if (UnitStr = 'cqw') or (UnitStr = 'cqi') then
    begin
      if ACtx.ContainerW < 0 then Failed := True
      else Result.V := Num * ACtx.ContainerW / 100;
    end
    else if (UnitStr = 'cqh') or (UnitStr = 'cqb') then
    begin
      if ACtx.ContainerH < 0 then Failed := True
      else Result.V := Num * ACtx.ContainerH / 100;
    end
    else if UnitStr = 'cqmin' then
    begin
      if (ACtx.ContainerW < 0) or (ACtx.ContainerH < 0) then Failed := True
      else Result.V := Num * Min(ACtx.ContainerW, ACtx.ContainerH) / 100;
    end
    else if UnitStr = 'cqmax' then
    begin
      if (ACtx.ContainerW < 0) or (ACtx.ContainerH < 0) then Failed := True
      else Result.V := Num * Max(ACtx.ContainerW, ACtx.ContainerH) / 100;
    end
    else if UnitStr = 'ch' then
      Result.V := Num * ACtx.EmPx * 0.5 // staged approximation (no font metrics)
    else if UnitStr = 'ex' then
      Result.V := Num * ACtx.EmPx * 0.5 // staged approximation
    else if UnitStr = 'pt' then
      Result.V := Num * 96 / 72
    else if UnitStr = 'pc' then
      Result.V := Num * 16
    else if UnitStr = 'in' then
      Result.V := Num * 96
    else if UnitStr = 'cm' then
      Result.V := Num * 96 / 2.54
    else if UnitStr = 'mm' then
      Result.V := Num * 96 / 25.4
    else if UnitStr = 'q' then
      Result.V := Num * 96 / 101.6
    else
      Failed := True;
  end;

  function ParseFactor: TGpCssNumber;
  var
    Neg: Boolean;
  begin
    Neg := False;
    SkipWs;
    while (PosIdx <= Length(S)) and ((S[PosIdx] = '+') or (S[PosIdx] = '-')) do
    begin
      if S[PosIdx] = '-' then
        Neg := not Neg;
      Inc(PosIdx);
      SkipWs;
    end;
    Result := ParseAtom;
    if Neg then
      Result.V := -Result.V;
  end;

  function ParseTerm: TGpCssNumber;
  var
    RHS: TGpCssNumber;
  begin
    Result := ParseFactor;
    while True do
    begin
      SkipWs;
      if Failed or (PosIdx > Length(S)) or ((S[PosIdx] <> '*') and (S[PosIdx] <> '/')) then
        Break;
      var Op := S[PosIdx];
      Inc(PosIdx);
      RHS := ParseFactor;
      if Failed then
        Break;
      if Op = '*' then
      begin
        if Result.IsLength and RHS.IsLength then
          Failed := True;
        Result.V := Result.V * RHS.V;
        Result.IsLength := Result.IsLength or RHS.IsLength;
      end
      else
      begin
        if RHS.IsLength or (RHS.V = 0) then
        begin
          Failed := True;
          Break;
        end;
        Result.V := Result.V / RHS.V;
      end;
    end;
  end;

  function ParseExpr: TGpCssNumber;
  var
    RHS: TGpCssNumber;
  begin
    Result := ParseTerm;
    while True do
    begin
      SkipWs;
      if Failed or (PosIdx > Length(S)) or ((S[PosIdx] <> '+') and (S[PosIdx] <> '-')) then
        Break;
      var Op := S[PosIdx];
      Inc(PosIdx);
      RHS := ParseTerm;
      if Failed then
        Break;
      if Result.IsLength <> RHS.IsLength then
      begin
        Failed := True;
        Break;
      end;
      if Op = '+' then
        Result.V := Result.V + RHS.V
      else
        Result.V := Result.V - RHS.V;
    end;
  end;

begin
  AResult := Default(TGpCssNumber);
  Result := False;
  S := Trim(AValue);
  if S = '' then
    Exit;
  PosIdx := 1;
  Failed := False;
  var Res := ParseExpr;
  SkipWs;
  if Failed or (PosIdx <= Length(S)) then
    Exit;
  AResult := Res;
  Result := True;
end;

class function TGpStyle.TryResolveLengthPercentage(const AValue: string; APercentBasis: Double;
  out APx: Double): Boolean;
var
  Ctx: TGpLengthContext;
  Number: TGpCssNumber;
begin
  Ctx := Default(TGpLengthContext);
  Ctx.PercentOk := True;
  Ctx.PercentBasisPx := APercentBasis;
  Ctx.PixelsAndPercentOnly := True;
  APx := 0;
  Result := TryEvalLengthExpr(AValue, Ctx, Number) and (Number.IsLength or (Number.V = 0));
  if Result then
    APx := Number.V;
end;

class function TGpStyle.TryResolveSvgLength(const AValue: string; APercentBasis, AFont, ARootFont,
  AViewportWidth, AViewportHeight: Double; out APx: Double): Boolean;
begin
  var Context := Default(TGpLengthContext);
  Context.EmPx := AFont;
  Context.RemPx := ARootFont;
  Context.ViewportW := AViewportWidth;
  Context.ViewportH := AViewportHeight;
  Context.ContainerW := -1;
  Context.ContainerH := -1;
  Context.PercentOk := APercentBasis >= 0;
  Context.PercentBasisPx := APercentBasis;
  var Number: TGpCssNumber;
  Result := TryEvalLengthExpr(AValue, Context, Number) and not IsNan(Number.V) and not IsInfinite(Number.V);
  APx := 0;
  if Result then
    APx := Number.V;
end;

// Absolute font-size keywords (UA-dependent in spec; staged table)
function FontSizeKeywordPx(const ALower: string; const AParentPx: Double; out APx: Double): Boolean;
begin
  Result := True;
  if ALower = 'xx-small' then APx := 9
  else if ALower = 'x-small' then APx := 10
  else if ALower = 'small' then APx := 13
  else if ALower = 'medium' then APx := 16
  else if ALower = 'large' then APx := 18
  else if ALower = 'x-large' then APx := 24
  else if ALower = 'xx-large' then APx := 32
  else if ALower = 'xxx-large' then APx := 48
  else if ALower = 'smaller' then APx := AParentPx / 1.2
  else if ALower = 'larger' then APx := AParentPx * 1.2
  else
    Result := False;
end;

function FontSizeValueToPx(const AValue: string; const AParentPx, ARemPx, AW, AH: Double;
  const AContainerW: Double = -1; const AContainerH: Double = -1): Double;
var
  Ctx: TGpLengthContext;
  Number: TGpCssNumber;
begin
  Result := -1;
  if FontSizeKeywordPx(AsciiLower(Trim(AValue)), AParentPx, Result) then
    Exit;
  Ctx := Default(TGpLengthContext);
  Ctx.EmPx := AParentPx;
  Ctx.RemPx := ARemPx;
  Ctx.PercentBasisPx := AParentPx;
  Ctx.PercentOk := True;
  Ctx.ViewportW := AW;
  Ctx.ViewportH := AH;
  Ctx.ContainerW := AContainerW;
  Ctx.ContainerH := AContainerH;
  if TryEvalLengthExpr(AValue, Ctx, Number) then
    Result := Number.V;
end;

// ---------- staged property table ----------

function MakeProp(const N, Init: string; const Inh: Boolean): TGpStylePropInfo; inline;
begin
  Result := Default(TGpStylePropInfo);
  Result.Name := N;
  Result.Initial := Init;
  Result.Inherit := Inh;
end;

class function TGpStyle.StagedProperties: TArray<TGpStylePropInfo>;
var
  Reg: TGpCssPropertyInfoList;
  I, N: Integer;
begin
  // Single source of truth (33.c): the Gp.Css property registry;
  // Staged entries are the subset emitted in computed style. The
  // registry is immutable after first build, so cache the projection
  // (and a name index) instead of rebuilding it on every call --
  // computed style runs this per element.
  if GStagedCache <> nil then
    Exit(GStagedCache);
  Reg := TGpCss.PropertyRegistry;
  N := 0;
  for I := 0 to High(Reg) do
    if Reg[I].Staged then
      Inc(N);
  SetLength(Result, N);
  GStagedIndex := TDictionary<string, Integer>.Create(N);
  N := 0;
  for I := 0 to High(Reg) do
    if Reg[I].Staged then
    begin
      Result[N] := MakeProp(Reg[I].Name, Reg[I].Initial, Reg[I].IsInherited);
      if not GStagedIndex.ContainsKey(Result[N].Name) then
        GStagedIndex.Add(Result[N].Name, N);
      Inc(N);
    end;
  GStagedCache := Result;
end;

function StagedIndexOf(const AName: string): Integer;
begin
  Result := -1;
  if GStagedIndex = nil then
    TGpStyle.StagedProperties; // builds cache + index
  if GStagedIndex.TryGetValue(AName, Result) then
    Exit;
  // Non-canonical casing: fall back to the normalized key.
  if not GStagedIndex.TryGetValue(PropKey(AName), Result) then
    Result := -1;
end;

class function TGpStyle.IsInheritedProperty(const AName: string): Boolean;
var
  Idx: Integer;
begin
  if IsCustomProperty(AName) then
    Exit(True); // custom properties inherit
  Idx := StagedIndexOf(AName);
  if Idx >= 0 then
    Exit(GStagedCache[Idx].Inherit);
  Result := False; // unknown props: not inherited (CSS default for unknown)
end;

class function TGpStyle.InitialValue(const AName: string): string;
var
  Idx: Integer;
begin
  if IsCustomProperty(AName) then
    Exit(''); // custom property initial = guaranteed-invalid
  Idx := StagedIndexOf(AName);
  if Idx >= 0 then
    Exit(GStagedCache[Idx].Initial);
  Result := ''; // unknown prop: no known initial
end;

// ---------- TGpComputedStyle ----------

class function TGpComputedStyle.Create(const AItems: TGpStyledPropertyList): TGpComputedStyle;
begin
  Result := Default(TGpComputedStyle);
  Result.FItems := AItems;
  // Styles are typically ~140 entries and are queried heavily by
  // layout/paint; small styles (custom-property providers) stay on
  // the linear path where a hash build would not pay off.
  if Length(AItems) > 16 then
    Result.FIndex := TGpComputedStyleIndex.Create(AItems);
end;

function TGpComputedStyle.Count: Integer;
begin
  Result := Length(FItems);
end;

function TGpComputedStyle.TryGetPropertyValue(const AName: string; out AValue: string): Boolean;
var
  I, Idx: Integer;
begin
  if FIndex <> nil then
  begin
    if FIndex.TryGetIndex(PropKey(AName), Idx) then
    begin
      AValue := FItems[Idx].Value;
      Exit(True);
    end;
    AValue := '';
    Exit(False);
  end;
  for I := 0 to High(FItems) do
    if PropNameEquals(FItems[I].Name, AName) then
    begin
      AValue := FItems[I].Value;
      Exit(True);
    end;
  AValue := '';
  Result := False;
end;

function TGpComputedStyle.HasProperty(const AName: string): Boolean;
var
  V: string;
begin
  Result := TryGetPropertyValue(AName, V);
end;

function TGpComputedStyle.GetPropertyValue(const AName: string): string;
begin
  if not TryGetPropertyValue(AName, Result) then
    Result := '';
end;

// ---------- var() resolution ----------

function FindVarEnd(const S: string; OpenParen: Integer): Integer;
// OpenParen points at '(' after 'var'; returns index of matching ')' or 0
var
  Depth, I: Integer;
begin
  Depth := 0;
  for I := OpenParen to Length(S) do
  begin
    if S[I] = '(' then
      Inc(Depth)
    else if S[I] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  end;
  Result := 0;
end;

// split top-level comma inside a var() body
function SplitVarArg(const S: string; out NamePart, FallbackPart: string; out HasFallback: Boolean): Boolean;
var
  Depth, I, CommaPos: Integer;
begin
  Depth := 0;
  CommaPos := 0;
  for I := 1 to Length(S) do
  begin
    if S[I] = '(' then
      Inc(Depth)
    else if S[I] = ')' then
      Dec(Depth)
    else if (S[I] = ',') and (Depth = 0) then
    begin
      CommaPos := I;
      Break;
    end;
  end;
  if CommaPos > 0 then
  begin
    NamePart := Trim(Copy(S, 1, CommaPos - 1));
    FallbackPart := Trim(Copy(S, CommaPos + 1, MaxInt));
    HasFallback := True;
  end
  else
  begin
    NamePart := Trim(S);
    FallbackPart := '';
    HasFallback := False;
  end;
  Result := (NamePart <> '') and IsCustomProperty(NamePart);
end;

// var() substitution with spec cycle detection (32.e): a reference to
// a custom property already being resolved (or missing/empty, i.e.
// guaranteed-invalid) uses its fallback if present, else the whole
// substitution fails (AOk=False; public ResolveValue maps that to ''
// and callers apply unset). AResolving is the dependency chain.
function FindVarCall(const S: string; const AStart: Integer): Integer;
var
  P, N: Integer;
  function LowerChar(C: Char): Char; inline;
  begin
    if (C >= 'A') and (C <= 'Z') then
      Result := Char(Ord(C) + 32)
    else
      Result := C;
  end;
begin
  Result := 0;
  N := Length(S);
  P := AStart;
  while P + 3 <= N do
  begin
    if (LowerChar(S[P]) = 'v') and (LowerChar(S[P + 1]) = 'a') and
      (LowerChar(S[P + 2]) = 'r') and (S[P + 3] = '(') then
    begin
      // token boundary: preceding char must not be an ident char
      if (P <= 1) or not (((S[P - 1] >= 'a') and (S[P - 1] <= 'z')) or
        ((S[P - 1] >= 'A') and (S[P - 1] <= 'Z')) or ((S[P - 1] >= '0') and (S[P - 1] <= '9')) or
        (S[P - 1] = '-') or (S[P - 1] = '_')) then
        Exit(P);
    end;
    Inc(P);
  end;
end;

function ResolveVarInternal(const AValue: string; const ACustomProps: TGpComputedStyle;
  const AResolving: TArray<string>; const ADepth: Integer; out AOk: Boolean): string;
var
  Rest, OutText, NamePart, FallbackPart, Body, Sub, RefText: string;
  HasFallback, FailRef, SubOk: Boolean;
  P, E, I: Integer;
  NewSet: TArray<string>;
begin
  Result := '';
  AOk := True;
  OutText := '';
  Rest := AValue;
  if ADepth > 256 then // safety net only; cycles end via AResolving
  begin
    AOk := False;
    Exit;
  end;
  while True do
  begin
    P := FindVarCall(Rest, 1);
    if P = 0 then
    begin
      OutText := OutText + Rest;
      Break;
    end;
    E := FindVarEnd(Rest, P + 3);
    if E = 0 then
    begin
      AOk := False;
      Exit;
    end;
    Body := Copy(Rest, P + 4, E - (P + 4));
    if not SplitVarArg(Body, NamePart, FallbackPart, HasFallback) then
    begin
      AOk := False; // malformed var() name
      Exit;
    end;
    FailRef := False;
    RefText := '';
    for I := 0 to High(AResolving) do
      if AResolving[I] = NamePart then
        FailRef := True; // dependency cycle (32.e)
    if not FailRef then
    begin
      if not ACustomProps.HasProperty(NamePart) then
        FailRef := True
      else
      begin
        Sub := ACustomProps.GetPropertyValue(NamePart);
        if Trim(Sub) = '' then
          FailRef := True // guaranteed-invalid (or empty): no usable value
        else
        begin
          SetLength(NewSet, Length(AResolving) + 1);
          for I := 0 to High(AResolving) do
            NewSet[I] := AResolving[I];
          NewSet[High(NewSet)] := NamePart;
          RefText := ResolveVarInternal(Sub, ACustomProps, NewSet, ADepth + 1, SubOk);
          if not SubOk then
            FailRef := True;
        end;
      end;
    end;
    if FailRef then
    begin
      if HasFallback then
      begin
        RefText := ResolveVarInternal(FallbackPart, ACustomProps, AResolving, ADepth + 1, SubOk);
        if not SubOk then
        begin
          AOk := False;
          Exit;
        end;
      end
      else
      begin
        AOk := False;
        Exit;
      end;
    end;
    OutText := OutText + Copy(Rest, 1, P - 1) + RefText;
    Rest := Copy(Rest, E + 1, MaxInt);
  end;
  Result := OutText;
end;

class function TGpStyle.ResolveValue(const AValue: string; const ACustomProps: TGpComputedStyle; const ADepth: Integer): string;
var
  Ok: Boolean;
begin
  // ADepth is the starting depth (legacy signature); termination is by
  // cycle detection now, not the old depth cap (32.e).
  Result := ResolveVarInternal(AValue, ACustomProps, nil, ADepth, Ok);
  if not Ok then
    Result := '';
end;

// ---------- cascade + inheritance ----------

function HasPropName(const Items: TGpCssDeclarationList; const Name: string): Boolean;
var
  K: Integer;
begin
  Result := False;
  for K := 0 to High(Items) do
    if PropNameEquals(Items[K].Name, Name) then
      Exit(True);
end;

// split top-level whitespace (not inside parens/strings)
function SplitTopLevelSpace(const S: string; ACommaSeparates: Boolean = False): TArray<string>;
var
  Depth, I, N: Integer;
  Cur: string;
  InStr: Char;
begin
  Result := nil;
  Depth := 0;
  Cur := '';
  InStr := #0;
  N := Length(S);
  I := 1;
  while I <= N do
  begin
    var Ch := S[I];
    if InStr <> #0 then
    begin
      Cur := Cur + Ch;
      if Ch = InStr then
        InStr := #0;
      Inc(I);
      Continue;
    end;
    if (Ch = '"') or (Ch = '''') then
    begin
      InStr := Ch;
      Cur := Cur + Ch;
      Inc(I);
      Continue;
    end;
    if (Ch = '(') or (Ch = '[') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') then
      Dec(Depth);
    if (Depth = 0) and ((Ch <= ' ') or (ACommaSeparates and (Ch = ','))) then
    begin
      if Cur <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
        Cur := '';
      end;
    end
    else
      Cur := Cur + Ch;
    Inc(I);
  end;
  if Cur <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
  end;
end;

procedure AppendDecl(var Items: TGpCssDeclarationList; const Name, Value: string);
begin
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)].Name := Name;
  Items[High(Items)].Value := Value;
end;

function IsBorderStyleKw(const L: string): Boolean;
begin
  Result := (L = 'none') or (L = 'hidden') or (L = 'dotted') or (L = 'dashed') or (L = 'solid') or
    (L = 'double') or (L = 'groove') or (L = 'ridge') or (L = 'inset') or (L = 'outset');
end;

function IsBorderWidthVal(const L: string): Boolean;
begin
  Result := (L = 'thin') or (L = 'medium') or (L = 'thick');
  if Result then
    Exit;
  Result := (L <> '') and CharInSet(L[1], ['0'..'9', '.', '+', '-']);
end;

procedure ApplyBorderSide(var Items: TGpCssDeclarationList; const Side, W, St, Col: string);
begin
  if not HasPropName(Items, 'border-' + Side + '-width') then AppendDecl(Items, 'border-' + Side + '-width', W);
  if not HasPropName(Items, 'border-' + Side + '-style') then AppendDecl(Items, 'border-' + Side + '-style', St);
  if not HasPropName(Items, 'border-' + Side + '-color') then AppendDecl(Items, 'border-' + Side + '-color', Col);
end;

// `margin`/`padding` 4-value shorthand -> longhands; explicit longhands win
// (originals first; expanded appended; lookups return first match).
// staged subset; no shorthand-vs-longhand ordering across origins/orders.
function ExpandShorthands(const CS: TGpCssComputedStyle): TGpCssComputedStyle;
var
  Items: TGpCssDeclarationList;
  I: Integer;
  Name, Val, Prefix: string;
  Parts: TArray<string>;
  V: array[0..3] of string;
  Top, Right, Bottom, Left: string;
begin
  Items := nil;
  for I := 0 to CS.Count - 1 do
    AppendDecl(Items, CS.Items[I].Name, CS.Items[I].Value);
  for I := 0 to CS.Count - 1 do
    begin
      Name := AsciiLower(CS.Items[I].Name);
      if (Name <> 'margin') and (Name <> 'padding') then
        Continue;
      Prefix := Name;
      Val := CS.Items[I].Value;
      Parts := SplitTopLevelSpace(Trim(Val));
      case Length(Parts) of
        1:
          begin V[0] := Parts[0]; V[1] := Parts[0]; V[2] := Parts[0]; V[3] := Parts[0]; end;
        2:
          begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[0]; V[3] := Parts[1]; end;
        3:
          begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[1]; end;
        4:
          begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[3]; end;
      else
        Continue; // invalid shorthand: don't expand
      end;
      Top := V[0]; Right := V[1]; Bottom := V[2]; Left := V[3];
      // don't append a longhand that is explicitly declared (original wins)
      if not HasPropName(Items, Prefix + '-top') then AppendDecl(Items, Prefix + '-top', Top);
      if not HasPropName(Items, Prefix + '-right') then AppendDecl(Items, Prefix + '-right', Right);
      if not HasPropName(Items, Prefix + '-bottom') then AppendDecl(Items, Prefix + '-bottom', Bottom);
      if not HasPropName(Items, Prefix + '-left') then AppendDecl(Items, Prefix + '-left', Left);
    end;
  // `border-width`/`border-style`/`border-color` 4-value shorthand -> border-*-* longhands
  for I := 0 to CS.Count - 1 do
  begin
    Name := AsciiLower(CS.Items[I].Name);
    var Kind: string;
    if (Name = 'border-width') then Kind := 'width'
    else if (Name = 'border-style') then Kind := 'style'
    else if (Name = 'border-color') then Kind := 'color'
    else Continue;
    Val := CS.Items[I].Value;
    Parts := SplitTopLevelSpace(Trim(Val));
    case Length(Parts) of
      1: begin V[0] := Parts[0]; V[1] := Parts[0]; V[2] := Parts[0]; V[3] := Parts[0]; end;
      2: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[0]; V[3] := Parts[1]; end;
      3: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[1]; end;
      4: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[3]; end;
    else
      Continue;
    end;
    Top := V[0]; Right := V[1]; Bottom := V[2]; Left := V[3];
    if not HasPropName(Items, 'border-top-' + Kind) then AppendDecl(Items, 'border-top-' + Kind, Top);
    if not HasPropName(Items, 'border-right-' + Kind) then AppendDecl(Items, 'border-right-' + Kind, Right);
    if not HasPropName(Items, 'border-bottom-' + Kind) then AppendDecl(Items, 'border-bottom-' + Kind, Bottom);
    if not HasPropName(Items, 'border-left-' + Kind) then AppendDecl(Items, 'border-left-' + Kind, Left);
  end;
  // `overflow` shorthand -> overflow-x + overflow-y (1- or 2-value)
  for I := 0 to CS.Count - 1 do
  begin
    Name := AsciiLower(CS.Items[I].Name);
    if Name <> 'overflow' then Continue;
    Parts := SplitTopLevelSpace(Trim(CS.Items[I].Value));
    if (Length(Parts) < 1) or (Length(Parts) > 2) then Continue;
    var OX := Parts[0];
    var OY: string;
    if Length(Parts) = 2 then OY := Parts[1] else OY := Parts[0];
    if not HasPropName(Items, 'overflow-x') then AppendDecl(Items, 'overflow-x', OX);
    if not HasPropName(Items, 'overflow-y') then AppendDecl(Items, 'overflow-y', OY);
  end;
  // `border` shorthand -> all-sides width+style+color; unspecified reset to initial
  for I := 0 to CS.Count - 1 do
  begin
    Name := AsciiLower(CS.Items[I].Name);
    if Name <> 'border' then Continue;
    Parts := SplitTopLevelSpace(Trim(CS.Items[I].Value));
    if Length(Parts) = 0 then Continue;
    var BW: string := 'medium';
    var BSt: string := 'none';
    var BCol: string := 'currentcolor';
    for var BI := 0 to High(Parts) do
    begin
      var LP := AsciiLower(Parts[BI]);
      if IsBorderStyleKw(LP) then
        BSt := Parts[BI]
      else if IsBorderWidthVal(LP) then
        BW := Parts[BI]
      else
        BCol := Parts[BI];
    end;
    ApplyBorderSide(Items, 'top', BW, BSt, BCol);
    ApplyBorderSide(Items, 'right', BW, BSt, BCol);
    ApplyBorderSide(Items, 'bottom', BW, BSt, BCol);
    ApplyBorderSide(Items, 'left', BW, BSt, BCol);
  end;
  Result := TGpCssComputedStyle.Create(Items);
end;

function DefaultGpStyleMediaCtx: TGpMediaContext; inline;
begin
  Result := TGpCss.DefaultMediaContext;
end;

class function TGpStyle.ComputedStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpComputedStyle;
begin
  Result := ComputedStyleCtx(AElement, ASheets, DefaultGpStyleMediaCtx);
end;

class function TGpStyle.ComputedStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpComputedStyle;
var
  ParentStyle: TGpComputedStyle;
  HasParent: Boolean;
  P: TGpNode;
  ParentEl: TGpElement;
begin
  ParentStyle := TGpComputedStyle.Create(nil);
  HasParent := False;
  if AElement <> nil then
  begin
    P := AElement.ComposedParent;
    while (P <> nil) and (P.Kind <> gpNodeElement) do
      P := P.Parent;
    if (P <> nil) and (P.Kind = gpNodeElement) then
    begin
      ParentEl := TGpElement(P);
      ParentStyle := ComputedStyleCtx(ParentEl, ASheets, AMediaContext);
      HasParent := True;
    end;
  end;
  Result := ComputedStyleFromCtx(AElement, ASheets, AMediaContext, ParentStyle, HasParent);
end;

class function TGpStyle.ComputedStyleFrom(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean): TGpComputedStyle;
begin
  Result := ComputedStyleFromCtx(AElement, ASheets, DefaultGpStyleMediaCtx, AParentStyle, AHasParent);
end;

class function TGpStyle.ComputedStyleFromCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean): TGpComputedStyle;
begin
  Result := ComputedStyleFromCtxPseudo(AElement, ASheets, AMediaContext, AParentStyle, AHasParent, '');
end;

class function TGpStyle.ComputedStyleForPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const APseudo: string): TGpComputedStyle;
begin
  Result := ComputedStyleForPseudoCtx(AElement, ASheets, DefaultGpStyleMediaCtx, APseudo);
end;

class function TGpStyle.ComputedStyleForPseudoCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const APseudo: string): TGpComputedStyle;
var
  OriginStyle: TGpComputedStyle;
begin
  // A pseudo-element inherits from its originating element (31.b).
  OriginStyle := TGpComputedStyle.Create(nil);
  if AElement <> nil then
    OriginStyle := ComputedStyleCtx(AElement, ASheets, AMediaContext);
  Result := ComputedStyleFromCtxPseudo(AElement, ASheets, AMediaContext, OriginStyle, AElement <> nil, APseudo);
end;

function ComputedQueryStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const ACtx: TGpMediaContext; const AParent: TGpCssComputedStyle; const AHasParent: Boolean): TGpCssComputedStyle;
var
  ParentItems: TGpStyledPropertyList;
  Items: TGpCssDeclarationList;
begin
  SetLength(ParentItems, AParent.Count);
  for var I := 0 to High(ParentItems) do
  begin
    ParentItems[I].Name := AParent.Items[I].Name;
    ParentItems[I].Value := AParent.Items[I].Value;
  end;
  var Style := TGpStyle.ComputedStyleFromCtx(AElement, ASheets, ACtx, TGpComputedStyle.Create(ParentItems), AHasParent);
  SetLength(Items, Style.Count);
  for var I := 0 to High(Items) do
  begin
    Items[I].Name := Style.Items[I].Name;
    Items[I].Value := Style.Items[I].Value;
  end;
  Result := TGpCssComputedStyle.Create(Items);
end;

class function TGpStyle.StartingStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpComputedStyle;
var
  Base: TGpCssComputedStyle;
  Items: TGpStyledPropertyList;
  I: Integer;
begin
  Items := nil;
  if AElement <> nil then
  begin
  Base := TGpCss.GetStartingStyleCtx(AElement, ASheets, AMediaContext, ComputedQueryStyle);
    for I := 0 to Base.Count - 1 do
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)].Name := Base.Items[I].Name;
      Items[High(Items)].Value := Base.Items[I].Value;
    end;
  end;
  Result := TGpComputedStyle.Create(Items);
end;

class function TGpStyle.ComputedStyleFromCtxPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle; const AHasParent: Boolean; const APseudo: string): TGpComputedStyle;
var
  Base: TGpCssComputedStyle;
  Props: TArray<TGpStylePropInfo>;
  Items: TGpStyledPropertyList;
  I: Integer;
  CustomKeys: TArray<string>;
  CustomCount: Integer;
  // first pass: resolve custom properties (they may reference each other)
  CustomResolved: TGpComputedStyle;
  Regs: TGpCssRegisteredPropertyList;
  // typed-value resolution state (33.b)
  OwnFontPx: Double;
  ParentFontPx: Double;
  RemPxCache: Double;
  // container size cache (35.c): computed once per element style
  ContainerCacheW, ContainerCacheH: Double;
  ContainerCacheDone: Boolean;
  // Per-element lookup maps (built once from Base / parent style /
  // registrations below): keys are PropKey()s, first occurrence wins.
  // Replaces repeated linear Has/Get scans over ~140 staged props.
  ItemCount: Integer;
  BaseMap, ParentMap: TDictionary<string, string>;
  RegMap: TDictionary<string, Integer>;

  procedure AddItem(const AName, AValue: string);
  begin
    if ItemCount = Length(Items) then
      SetLength(Items, Length(Items) + 64); // amortized growth, trimmed at the end
    Items[ItemCount].Name := AName;
    Items[ItemCount].Value := AValue;
    Inc(ItemCount);
  end;

  function IsCascadeKeyword(const V: string): Boolean;
  begin
    var L := AsciiLower(Trim(V));
    Result := (L = 'inherit') or (L = 'initial') or (L = 'unset') or (L = 'revert') or (L = 'revert-layer');
  end;

  procedure AddSvgProperty(const AName, AInitial: string; AInherit: Boolean);
  begin
    for var Index := 0 to High(Props) do
      if Props[Index].Name = AName then
      begin
        Props[Index].Initial := AInitial;
        Props[Index].Inherit := AInherit;
        Exit;
      end;
    var Prop: TGpStylePropInfo;
    Prop.Name := AName;
    Prop.Initial := AInitial;
    Prop.Inherit := AInherit;
    Props := Props + [Prop];
  end;

  // @property registration lookup by exact (case-sensitive) name (32.e)
  function FindReg(const AName: string): Integer;
  var
    RI: Integer;
  begin
    Result := -1;
    if RegMap <> nil then
    begin
      if not RegMap.TryGetValue(AName, Result) then
        Result := -1;
      Exit;
    end;
    for RI := 0 to High(Regs) do
      if Regs[RI].Name = AName then
        Exit(RI);
  end;

  function RegInitial(const ARegIndex: Integer): string;
  begin
    if (ARegIndex >= 0) and Regs[ARegIndex].HasInitialValue then
      Result := Regs[ARegIndex].InitialValue
    else
      Result := '';
  end;

  function RootFontSizePx: Double;
  var
    Top: TGpNode;
    TopStyle: TGpComputedStyle;
    Px: Double;
  begin
    Result := 16;
    if AElement = nil then
      Exit;
    Top := AElement;
    while (Top.Parent <> nil) and (Top.Parent.Kind = gpNodeElement) do
      Top := Top.Parent;
    if Top = AElement then
      Exit; // root element itself: rem basis is the initial size
    TopStyle := TGpStyle.ComputedStyleCtx(TGpElement(Top), ASheets, AMediaContext);
    Px := FontSizeValueToPx(TopStyle.GetPropertyValue('font-size'), 16, 16, AMediaContext.Width, AMediaContext.Height);
    if Px >= 0 then
      Result := Px;
  end;

  function RemBasisPx: Double;
  begin
    if RemPxCache < 0 then
      RemPxCache := RootFontSizePx;
    Result := RemPxCache;
  end;

  function RelativeFontWeight(const AKeyword: string): string;
  begin
    var Weight: Double;
    var Code: Integer;
    var ParentWeight := '';
    if AHasParent then
      ParentMap.TryGetValue('font-weight', ParentWeight);
    Val(ParentWeight, Weight, Code);
    if Code <> 0 then
    begin
      Weight := 400;
      if SameText(Trim(ParentWeight), 'bold') then
        Weight := 700;
    end;
    if AKeyword = 'bolder' then
    begin
      if Weight < 350 then Exit('400');
      if Weight < 550 then Exit('700');
      if Weight < 900 then Exit('900');
    end
    else
    begin
      if Weight >= 750 then Exit('700');
      if Weight >= 550 then Exit('400');
      if Weight >= 100 then Exit('100');
    end;
    Result := FloatToStr(Weight, GCssNumberFormat);
  end;

  // Resolve lengths, relative font weights and modern functional colors.
  function TypedValue(const AName, AValue: string): string;
  var
    Info: TGpCssPropertyInfo;
    Ctx: TGpLengthContext;
    Px: Double;
    Number: TGpCssNumber;
    Col: TGpColor;
    LV: string;
  begin
    Ctx := Default(TGpLengthContext);
    Result := AValue;
    if AName = 'font-weight' then
    begin
      var WeightKeyword := AsciiLower(Trim(AValue));
      if (WeightKeyword = 'bolder') or (WeightKeyword = 'lighter') then
        Exit(RelativeFontWeight(WeightKeyword));
    end;
    if (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
      ((AName = 'stroke-width') or (AName = 'stroke-dasharray') or (AName = 'stroke-dashoffset')) then
    begin
      Ctx.EmPx := OwnFontPx;
      if Pos('rem', AsciiLower(AValue)) > 0 then
        Ctx.RemPx := RemBasisPx;
      Ctx.ViewportW := AMediaContext.Width;
      Ctx.ViewportH := AMediaContext.Height;
      Ctx.ContainerW := -1;
      Ctx.ContainerH := -1;
      if AName = 'stroke-dasharray' then
      begin
        var Parts := SplitTopLevelSpace(AValue, True);
        for var I := 0 to High(Parts) do
          if TryEvalLengthExpr(Parts[I], Ctx, Number) and Number.IsLength and
            not IsInfinite(Number.V) and not IsNan(Number.V) then
            Parts[I] := FloatToStr(Number.V, GCssNumberFormat) + 'px';
        Exit(string.Join(' ', Parts));
      end;
      if TryEvalLengthExpr(AValue, Ctx, Number) and Number.IsLength and
        not IsInfinite(Number.V) and not IsNan(Number.V) then
        Result := FloatToStr(Number.V, GCssNumberFormat) + 'px';
      Exit;
    end;
    if not TGpCss.FindProperty(AName, Info) then
      Exit;
    if (Info.Kind in [gpCssPropLength, gpCssPropLengthPct, gpCssPropLengthPctAuto]) and
      not ContainerCacheDone and (Pos('cq', AsciiLower(AValue)) > 0) then
    begin
      ContainerCacheDone := True;
      TGpCss.ContainerSizeFor(AElement, ASheets, AMediaContext, ContainerCacheW, ContainerCacheH,
        APseudo <> '', ComputedQueryStyle);
    end;
    if AName = 'font-size' then
    begin
      var RemPx: Double := 16;
      if Pos('rem', AsciiLower(AValue)) > 0 then
        RemPx := RemBasisPx;
      Px := FontSizeValueToPx(AValue, ParentFontPx, RemPx, AMediaContext.Width, AMediaContext.Height,
        ContainerCacheW, ContainerCacheH);
      if Px >= 0 then
      begin
        OwnFontPx := Px;
        Result := FormatPxValue(Px);
      end
      else
        OwnFontPx := ParentFontPx;
      Exit;
    end;
    case Info.Kind of
      gpCssPropLength, gpCssPropLengthPct, gpCssPropLengthPctAuto:
        begin
           LV := AsciiLower(AValue);
          Ctx.EmPx := OwnFontPx;
          // Resolving either basis can cascade styles on ancestors.
          if Pos('rem', LV) > 0 then
            Ctx.RemPx := RemBasisPx;
          Ctx.ViewportW := AMediaContext.Width;
          Ctx.ViewportH := AMediaContext.Height;
          Ctx.ContainerW := ContainerCacheW;
          Ctx.ContainerH := ContainerCacheH;
          if AName = 'line-height' then
          begin
            Ctx.PercentBasisPx := OwnFontPx;
            Ctx.PercentOk := True;
          end
          else
          begin
            Ctx.PercentBasisPx := 0;
            Ctx.PercentOk := False;
          end;
          if AName = 'border-spacing' then
          begin
            var Parts := SplitTopLevelSpace(AValue);
            for var I := 0 to High(Parts) do
              if TryEvalLengthExpr(Parts[I], Ctx, Number) then
                Parts[I] := FormatPxValue(Max(0, Number.V));
            Exit(string.Join(' ', Parts));
          end;
          if TryEvalLengthExpr(AValue, Ctx, Number) then
          begin
            // An inherited line-height number scales with the child's font.
            if (AName = 'line-height') and not Number.IsLength then
              Result := FloatToStr(Number.V, GCssNumberFormat)
            else
              Result := FormatPxValue(Number.V);
          end;
        end;
      gpCssPropColor:
        begin
          LV := AsciiLower(Trim(AValue));
          if (Copy(LV, 1, 4) = 'hsl(') or (Copy(LV, 1, 5) = 'hsla(') or
            (Copy(LV, 1, 4) = 'hwb(') or (Copy(LV, 1, 4) = 'lab(') or
            (Copy(LV, 1, 4) = 'lch(') or (Copy(LV, 1, 6) = 'oklab(') or
            (Copy(LV, 1, 7) = 'oklch(') or (Copy(LV, 1, 6) = 'color(') then
            if TGpColor.TryParseCssColor(AValue, Col) then
              Result := Col.ToCssString;
        end;
    end;
  end;

begin
  Items := nil;
  ItemCount := 0;
  BaseMap := nil;
  ParentMap := nil;
  RegMap := nil;
  Props := TGpStyle.StagedProperties;
  if AElement = nil then
    Exit(TGpComputedStyle.Create(nil));

  Base := TGpCss.GetComputedStyleCtxPseudo(AElement, ASheets, AMediaContext, APseudo, ComputedQueryStyle);
  Base := ExpandShorthands(Base);

  // Lookup maps for the passes below (freed before returning).
  BaseMap := TDictionary<string, string>.Create(Base.Count + 16);
  for var BI := 0 to Base.Count - 1 do
  begin
    var BKey := PropKey(Base.Items[BI].Name);
    if not BaseMap.ContainsKey(BKey) then
      BaseMap.Add(BKey, Base.Items[BI].Value);
  end;
  var SvgPresentationTransform := False;
  var SvgDeclaredTransformOrigin := False;
  if (AElement is TGpMathMLElement) and (APseudo = '') then
  begin
    var Value: string;
    if AElement.LocalName = 'mfrac' then
    begin
      BaseMap.TryAdd('padding-left', '1px');
      BaseMap.TryAdd('padding-right', '1px');
    end;
    if AElement.LocalName = 'math' then
    begin
      BaseMap.TryAdd('font-family', 'Cambria Math, Cambria, serif');
      if SameText(Trim(AElement.GetAttributeOrDefault('display', '')), 'block') then
      begin
        BaseMap.TryAdd('display', 'block');
        BaseMap.TryAdd('text-align', 'center');
      end;
    end;
    if not BaseMap.ContainsKey('direction') and AElement.GetAttribute('dir', Value) and
      (SameText(Value, 'ltr') or SameText(Value, 'rtl')) then
      BaseMap.Add('direction', LowerCase(Value));
    if not BaseMap.ContainsKey('color') and AElement.GetAttribute('mathcolor', Value) and
      TGpCss.SupportsPropertyValue('color', Value) then
      BaseMap.Add('color', Value);
    if not BaseMap.ContainsKey('background-color') and AElement.GetAttribute('mathbackground', Value) and
      TGpCss.SupportsPropertyValue('background-color', Value) then
      BaseMap.Add('background-color', Value);
    if not BaseMap.ContainsKey('font-size') and AElement.GetAttribute('mathsize', Value) and
      TGpCss.SupportsPropertyValue('font-size', Value) then
      BaseMap.Add('font-size', Value);
  end;
  if AElement.NamespaceURI = 'http://www.w3.org/2000/svg' then
  begin
    Props := Copy(Props);
    AddSvgProperty('fill', 'black', True);
    AddSvgProperty('fill-rule', 'nonzero', True);
    AddSvgProperty('clip-rule', 'nonzero', True);
    AddSvgProperty('clip-path', 'none', False);
    AddSvgProperty('filter', 'none', False);
    AddSvgProperty('mask', 'none', False);
    AddSvgProperty('mask-image', 'none', False);
    AddSvgProperty('mask-mode', 'match-source', False);
    AddSvgProperty('mask-type', 'luminance', False);
    AddSvgProperty('flood-color', 'black', False);
    AddSvgProperty('flood-opacity', '1', False);
    AddSvgProperty('color-interpolation-filters', 'linearRGB', True);
    AddSvgProperty('color-interpolation', 'sRGB', True);
    AddSvgProperty('fill-opacity', '1', True);
    AddSvgProperty('stroke', 'none', True);
    AddSvgProperty('stroke-opacity', '1', True);
    AddSvgProperty('stroke-width', '1', True);
    AddSvgProperty('stroke-linecap', 'butt', True);
    AddSvgProperty('stroke-linejoin', 'miter', True);
    AddSvgProperty('stroke-miterlimit', '4', True);
    AddSvgProperty('stroke-dasharray', 'none', True);
    AddSvgProperty('stroke-dashoffset', '0', True);
    AddSvgProperty('vector-effect', 'none', False);
    AddSvgProperty('pointer-events', 'auto', True);
    AddSvgProperty('transform-origin', '0px 0px', False);
    if SameText(AElement.LocalName, 'svg') and ((AElement.ParentElement = nil) or
      (AElement.ParentElement.NamespaceURI <> AElement.NamespaceURI)) then
      AddSvgProperty('transform-origin', '50% 50%', False);
    AddSvgProperty('marker-start', 'none', True);
    AddSvgProperty('marker-mid', 'none', True);
    AddSvgProperty('marker-end', 'none', True);
    AddSvgProperty('x', '0', False);
    AddSvgProperty('y', '0', False);
    AddSvgProperty('cx', '0', False);
    AddSvgProperty('cy', '0', False);
    AddSvgProperty('r', '0', False);
    AddSvgProperty('rx', 'auto', False);
    AddSvgProperty('ry', 'auto', False);
    AddSvgProperty('d', 'none', False);
    AddSvgProperty('stop-color', 'black', False);
    AddSvgProperty('stop-opacity', '1', False);
    AddSvgProperty('text-anchor', 'start', True);
    AddSvgProperty('dominant-baseline', 'auto', True);
    AddSvgProperty('alignment-baseline', 'baseline', False);
    AddSvgProperty('baseline-shift', '0', False);
    if APseudo = '' then
    begin
      var Value: string;
      for var Name in ['fill', 'fill-rule', 'fill-opacity', 'stroke', 'stroke-opacity', 'stroke-width',
        'stroke-linecap', 'stroke-linejoin', 'stroke-miterlimit', 'stroke-dasharray', 'stroke-dashoffset',
        'vector-effect', 'pointer-events', 'transform-origin', 'marker-start', 'marker-mid', 'marker-end',
        'stop-color', 'stop-opacity', 'x', 'y', 'cx', 'cy', 'r', 'rx', 'ry', 'width', 'height',
        'd', 'font-size', 'font-family', 'font-weight', 'font-style', 'visibility', 'text-anchor',
         'dominant-baseline', 'alignment-baseline', 'baseline-shift', 'direction', 'letter-spacing',
         'word-spacing', 'white-space', 'clip-path', 'clip-rule', 'mask', 'mask-type', 'filter',
         'flood-color', 'flood-opacity', 'color-interpolation-filters', 'color-interpolation'] do
      begin
         if not BaseMap.ContainsKey(Name) and AElement.GetAttribute(Name, Value) then
         begin
           var Info: TGpCssPropertyInfo;
           if not TGpCss.FindProperty(Name, Info) or (Info.Kind <> gpCssPropSvg) or
             TGpCss.SupportsPropertyValue(Name, Value) then
             BaseMap.Add(Name, Trim(Value));
         end;
      end;
      if AElement.GetAttribute('marker', Value) and TGpCss.SupportsPropertyValue('marker', Value) then
        for var Part in ['marker-start', 'marker-mid', 'marker-end'] do
          if not BaseMap.ContainsKey(Part) then
            BaseMap.Add(Part, Trim(Value));
      if not BaseMap.ContainsKey('mask-image') and AElement.GetAttribute('mask', Value) and
        TGpCss.SupportsPropertyValue('mask-image', Value) then
        BaseMap.Add('mask-image', Trim(Value));
      if not BaseMap.ContainsKey('transform') and AElement.GetAttribute('transform', Value) then
      begin
        SvgPresentationTransform := True;
        BaseMap.Add('transform', Trim(Value));
      end;
      SvgDeclaredTransformOrigin := BaseMap.ContainsKey('transform-origin');
      if not BaseMap.ContainsKey('opacity') and AElement.GetAttribute('opacity', Value) then
        BaseMap.Add('opacity', Trim(Value));
      if SameText(AElement.LocalName, 'svg') or SameText(AElement.LocalName, 'marker') or
        SameText(AElement.LocalName, 'symbol') or SameText(AElement.LocalName, 'foreignObject') then
      begin
        if not AElement.GetAttribute('overflow', Value) then
        begin
          Value := 'visible';
          if (AElement.ParentElement <> nil) or SameText(AElement.LocalName, 'marker') then
            Value := 'hidden';
        end;
        for var Axis in ['x', 'y'] do
        begin
          var Name := 'overflow-' + Axis;
          if not BaseMap.ContainsKey(Name) then
            BaseMap.Add(Name, Value);
        end;
      end;
    end;
  end;
  ParentMap := TDictionary<string, string>.Create(AParentStyle.Count + 16);
  if AHasParent then
    for var PI2 := 0 to AParentStyle.Count - 1 do
    begin
      var PKey2 := PropKey(AParentStyle.Items[PI2].Name);
      if not ParentMap.ContainsKey(PKey2) then
        ParentMap.Add(PKey2, AParentStyle.Items[PI2].Value);
    end;

  // ---- custom properties first (inherited unless @property says otherwise;
  // inherit/initial/unset keywords; @property registration 32.e) ----
  Regs := TGpCss.RegisteredProperties(ASheets);
  RegMap := TDictionary<string, Integer>.Create(Length(Regs) + 16);
  for var RI2 := 0 to High(Regs) do
    if not RegMap.ContainsKey(Regs[RI2].Name) then
      RegMap.Add(Regs[RI2].Name, RI2);
  // gather custom-property names from base + parent + registrations
  // (dedup against BaseMap/ParentMap instead of rescanning CustomKeys)
  CustomKeys := nil;
  CustomCount := 0;
  for var CI := 0 to Base.Count - 1 do
    if IsCustomProperty(Base.Items[CI].Name) then
    begin
      SetLength(CustomKeys, CustomCount + 1);
      CustomKeys[CustomCount] := Base.Items[CI].Name;
      Inc(CustomCount);
    end;
  if AHasParent then
    for var PI := 0 to AParentStyle.Count - 1 do
      if IsCustomProperty(AParentStyle.Items[PI].Name) then
      begin
        var K := AParentStyle.Items[PI].Name;
        if not BaseMap.ContainsKey(K) then
        begin
          SetLength(CustomKeys, CustomCount + 1);
          CustomKeys[CustomCount] := K;
          Inc(CustomCount);
        end;
      end;
  for var RG := 0 to High(Regs) do
  begin
    var RK := Regs[RG].Name;
    if not BaseMap.ContainsKey(RK) and not ParentMap.ContainsKey(RK) then
    begin
      SetLength(CustomKeys, CustomCount + 1);
      CustomKeys[CustomCount] := RK;
      Inc(CustomCount);
    end;
  end;

  // custom props resolved against (base-custom + inherited-custom) provider
  var RawCustomItems: TGpStyledPropertyList := nil;
  for var CK := 0 to CustomCount - 1 do
  begin
    var CKName := CustomKeys[CK];
    var RawVal: string;
    var OwnedVal: string;
    var Owned := BaseMap.TryGetValue(CKName, OwnedVal);
    var InheritedVal := '';
    var InheritedPresent := False;
    if AHasParent then
      InheritedPresent := ParentMap.TryGetValue(CKName, InheritedVal);
    var Keyword := AsciiLower(Trim(OwnedVal));
    var RegIdx := FindReg(CKName);
    if Owned and (Keyword = 'inherit') then
    begin
      // no parent value: fall back to the registered initial (32.e)
      if InheritedPresent then
        RawVal := InheritedVal
      else
        RawVal := RegInitial(RegIdx);
    end
    else if Owned and (Keyword = 'initial') then
      RawVal := RegInitial(RegIdx) // '' for unregistered (previous behavior)
    else if Owned and (Keyword = 'unset') then
    begin
      // unset: inherit when the property inherits, else its initial (32.e)
      if (RegIdx >= 0) and not Regs[RegIdx].Inherits then
        RawVal := RegInitial(RegIdx)
      else
        RawVal := InheritedVal;
    end
    else if Owned then
      RawVal := OwnedVal
    else if (RegIdx >= 0) and not Regs[RegIdx].Inherits then
      RawVal := RegInitial(RegIdx) // registered non-inherited: initial, never parent's
    else if InheritedPresent then
      RawVal := InheritedVal // inherit when not specified
    else
      RawVal := RegInitial(RegIdx); // registered with no ancestor value: initial ('' if none)
    SetLength(RawCustomItems, Length(RawCustomItems) + 1);
    RawCustomItems[High(RawCustomItems)].Name := CKName;
    RawCustomItems[High(RawCustomItems)].Value := RawVal;
  end;
  CustomResolved := TGpComputedStyle.Create(RawCustomItems);

  // resolve var() inside custom props (seeded with the property itself
  // so self-references and cycles become guaranteed-invalid, 32.e)
  var CustomItems: TGpStyledPropertyList := nil;
  for var RI := 0 to Length(RawCustomItems) - 1 do
  begin
    var COk: Boolean;
    var CSeed: TArray<string>;
    SetLength(CSeed, 1);
    CSeed[0] := RawCustomItems[RI].Name;
    SetLength(CustomItems, Length(CustomItems) + 1);
    CustomItems[High(CustomItems)].Name := RawCustomItems[RI].Name;
    CustomItems[High(CustomItems)].Value := ResolveVarInternal(RawCustomItems[RI].Value, CustomResolved, CSeed, 0, COk);
    if not COk then
      CustomItems[High(CustomItems)].Value := '';
  end;

  // @property syntax validation (32.e): a resolved value that does not
  // parse against the registered syntax (or is a var()-produced
  // css-wide keyword) becomes guaranteed-invalid ('' here)
  for var VI := 0 to High(CustomItems) do
  begin
    var VReg := FindReg(CustomItems[VI].Name);
    if VReg < 0 then
      Continue;
    var VVal := CustomItems[VI].Value;
    if Trim(VVal) = '' then
      Continue; // already guaranteed-invalid
    if IsCascadeKeyword(VVal) or not TGpCss.RegisteredValueValid(Regs[VReg].Syntax, VVal) then
      CustomItems[VI].Value := '';
  end;
  CustomResolved := TGpComputedStyle.Create(CustomItems);

  // emit custom properties
  for var EI := 0 to Length(CustomItems) - 1 do
    AddItem(CustomItems[EI].Name, CustomItems[EI].Value);

  // ---- staged known properties ----
  // provider for var(): custom props + (for resolution) we use custom-only provider
  ParentFontPx := 16;
  if AHasParent then
  begin
    var ParentFont: string;
    if ParentMap.TryGetValue('font-size', ParentFont) then
    begin
      var PF := FontSizeValueToPx(ParentFont, 16, 16, AMediaContext.Width, AMediaContext.Height);
      if PF >= 0 then
        ParentFontPx := PF;
    end;
  end;
  OwnFontPx := ParentFontPx;
  RemPxCache := -1;
  ContainerCacheDone := False;
  ContainerCacheW := -1;
  ContainerCacheH := -1;
  for I := 0 to High(Props) do
  begin
    var PName := Props[I].Name;
    var PKey := PropKey(PName);
    var Declared: Boolean;
    var RawValue: string;
    Declared := BaseMap.TryGetValue(PKey, RawValue);
    var Kw := AsciiLower(Trim(RawValue));
    var FinalValue: string;
    var ParentVal: string := '';
    var HasParentVal := AHasParent and ParentMap.TryGetValue(PKey, ParentVal);

    // var() resolution on declared value
    var ResolvedValue := RawValue;
    if Declared then
      ResolvedValue := TGpStyle.ResolveValue(RawValue, CustomResolved, 0);
    var ResolvedKw := '';
    if Declared then
      ResolvedKw := AsciiLower(Trim(ResolvedValue));

    if Declared and ((ResolvedKw = 'inherit') or (Kw = 'inherit')) then
    begin
      if HasParentVal then
        FinalValue := ParentVal
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared and ((ResolvedKw = 'initial') or (Kw = 'initial')) then
      FinalValue := Props[I].Initial
    else if Declared and (Kw = 'revert') then
    begin
      // 32.b: literal `revert` is resolved by the Gp.Css cascade (origin
      // rollback); reaching here with a raw `revert` means it came from a
      // caller-built base — fall back as `unset` (next-best behavior).
      if Props[I].Inherit and HasParentVal then
        FinalValue := ParentVal
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared and ((ResolvedKw = 'unset') or (Kw = 'unset') or
      (ResolvedKw = 'revert')) then
    begin
      // final clause: a var()-produced `revert` is invalid per spec
      // (revert cannot be produced by var()) -> unset behavior (32.b)
      if Props[I].Inherit and HasParentVal then
        FinalValue := ParentVal
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared then
      FinalValue := ResolvedValue
    else if Props[I].Inherit and HasParentVal then
      FinalValue := ParentVal
    else
      FinalValue := Props[I].Initial;

    // Invalid substitution is treated as unset.
    var Info: TGpCssPropertyInfo;
    if Declared and not IsCascadeKeyword(RawValue) and
      (((Trim(ResolvedValue) = '') and (Trim(RawValue) <> '')) or
       ((RawValue <> ResolvedValue) and TGpCss.FindProperty(PName, Info) and
        (Info.Kind = gpCssPropSvg) and not TGpCss.ValidatePropertyValue(Info, ResolvedValue))) then
    begin
      if Props[I].Inherit and HasParentVal then
        FinalValue := ParentVal
      else
        FinalValue := Props[I].Initial;
    end;

    // typed computed values (33.b): lengths/calc resolve to px,
    // font-size resolves first (sets OwnFontPx for the rest)
    if Declared then
      FinalValue := TypedValue(PName, FinalValue);
    if (PName = 'display') and (Pos('math', LowerCase(FinalValue)) > 0) then
    begin
      var DisplayTokens := LowerCase(FinalValue).Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
      if Length(DisplayTokens) = 2 then
      begin
        if (DisplayTokens[0] = 'math') and MatchStr(DisplayTokens[1], ['inline', 'block']) then
          FinalValue := DisplayTokens[1] + ' math'
        else if (DisplayTokens[1] = 'math') and MatchStr(DisplayTokens[0], ['inline', 'block']) then
          FinalValue := DisplayTokens[0] + ' math';
      end;
    end;

    AddItem(PName, FinalValue);
  end;

  // unknown (non-staged, non-custom) declared properties: pass through with var() resolved
  for var UI := 0 to Base.Count - 1 do
  begin
    var UName := Base.Items[UI].Name;
    var UKey := PropKey(UName);
    if IsCustomProperty(UName) then
      Continue;
    if StagedIndexOf(UKey) >= 0 then
      Continue;
    if AElement.NamespaceURI = 'http://www.w3.org/2000/svg' then
    begin
      var Emitted := False;
      for var Prop in Props do
        if Prop.Name = UKey then
        begin
          Emitted := True;
          Break;
        end;
      if Emitted then
        Continue;
    end;
    AddItem(UName, TypedValue(UName, TGpStyle.ResolveValue(Base.Items[UI].Value, CustomResolved, 0)));
  end;

  SetLength(Items, ItemCount);
  FreeAndNil(BaseMap);
  FreeAndNil(ParentMap);
  FreeAndNil(RegMap);
  Result := TGpComputedStyle.Create(Items);
  Result.FSvgPresentationTransform := SvgPresentationTransform;
  Result.FSvgDeclaredTransformOrigin := SvgDeclaredTransformOrigin;
end;

initialization
  GCssNumberFormat := TFormatSettings.Invariant;
  GCssNumberFormat.ThousandSeparator := #0;

finalization
  FreeAndNil(GStagedIndex);

end.

