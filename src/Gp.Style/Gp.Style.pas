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

  TGpComputedStyle = record
  private
    FItems: TGpStyledPropertyList;
  public
    class function Create(const AItems: TGpStyledPropertyList): TGpComputedStyle; static;
    function Count: Integer; inline;
    function HasProperty(const AName: string): Boolean;
    function GetPropertyValue(const AName: string): string; // '' when absent
    property Items: TGpStyledPropertyList read FItems;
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

    // `var()` resolution against a custom-property provider
    class function ResolveValue(const AValue: string; const ACustomProps: TGpComputedStyle; const ADepth: Integer = 0): string; static;
  end;

implementation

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

// ---------- staged property table ----------

function MakeProp(const N, Init: string; const Inh: Boolean): TGpStylePropInfo; inline;
begin
  Result.Name := N;
  Result.Initial := Init;
  Result.Inherit := Inh;
end;

class function TGpStyle.StagedProperties: TArray<TGpStylePropInfo>;
begin
  Result := [
    // inherited (subset)
    MakeProp('color', 'canvastext', True),
    MakeProp('font-family', 'sans-serif', True),
    MakeProp('font-size', 'medium', True),
    MakeProp('font-weight', 'normal', True),
    MakeProp('font-style', 'normal', True),
    MakeProp('font-variant', 'normal', True),
    MakeProp('line-height', 'normal', True),
    MakeProp('letter-spacing', 'normal', True),
    MakeProp('word-spacing', 'normal', True),
    MakeProp('text-align', 'start', True),
    MakeProp('text-indent', '0', True),
    MakeProp('text-transform', 'none', True),
    MakeProp('white-space', 'normal', True),
    MakeProp('word-break', 'normal', True),
    MakeProp('overflow-wrap', 'normal', True),
    MakeProp('direction', 'ltr', True),
    MakeProp('writing-mode', 'horizontal-tb', True),
    MakeProp('list-style-type', 'disc', True),
    MakeProp('list-style-position', 'outside', True),
    MakeProp('list-style-image', 'none', True),
    MakeProp('visibility', 'visible', True),
    MakeProp('cursor', 'auto', True),
    MakeProp('border-collapse', 'separate', True),
    MakeProp('caption-side', 'top', True),
    MakeProp('empty-cells', 'show', True),
    // not inherited (subset)
    MakeProp('display', 'inline', False),
    MakeProp('position', 'static', False),
    MakeProp('top', 'auto', False),
    MakeProp('right', 'auto', False),
    MakeProp('bottom', 'auto', False),
    MakeProp('left', 'auto', False),
    MakeProp('float', 'none', False),
    MakeProp('clear', 'none', False),
    MakeProp('width', 'auto', False),
    MakeProp('height', 'auto', False),
    MakeProp('min-width', 'auto', False),
    MakeProp('max-width', 'none', False),
    MakeProp('min-height', 'auto', False),
    MakeProp('max-height', 'none', False),
    MakeProp('margin-top', '0', False),
    MakeProp('margin-right', '0', False),
    MakeProp('margin-bottom', '0', False),
    MakeProp('margin-left', '0', False),
    MakeProp('margin', '0', False),
    MakeProp('padding-top', '0', False),
    MakeProp('padding-right', '0', False),
    MakeProp('padding-bottom', '0', False),
    MakeProp('padding-left', '0', False),
    MakeProp('padding', '0', False),
    MakeProp('border-top-width', 'medium', False),
    MakeProp('border-right-width', 'medium', False),
    MakeProp('border-bottom-width', 'medium', False),
    MakeProp('border-left-width', 'medium', False),
    MakeProp('border-width', 'medium', False),
    MakeProp('border-top-style', 'none', False),
    MakeProp('border-right-style', 'none', False),
    MakeProp('border-bottom-style', 'none', False),
    MakeProp('border-left-style', 'none', False),
    MakeProp('border-style', 'none', False),
    MakeProp('border-top-color', 'currentcolor', False),
    MakeProp('border-right-color', 'currentcolor', False),
    MakeProp('border-bottom-color', 'currentcolor', False),
    MakeProp('border-left-color', 'currentcolor', False),
    MakeProp('border-color', 'currentcolor', False),
    MakeProp('background-color', 'transparent', False),
    MakeProp('background-image', 'none', False),
    MakeProp('background-position', '0% 0%', False),
    MakeProp('background-repeat', 'repeat', False),
    MakeProp('background-size', 'auto', False),
    MakeProp('opacity', '1', False),
    MakeProp('z-index', 'auto', False),
    MakeProp('overflow', 'visible', False),
    MakeProp('overflow-x', 'visible', False),
    MakeProp('overflow-y', 'visible', False),
    MakeProp('vertical-align', 'baseline', False),
    MakeProp('text-decoration-line', 'none', False),
    MakeProp('text-decoration-color', 'currentcolor', False),
    MakeProp('text-decoration-style', 'solid', False),
    MakeProp('box-sizing', 'content-box', False),
    MakeProp('clip-path', 'none', False),
    MakeProp('transform', 'none', False),
    MakeProp('pointer-events', 'auto', False),
    MakeProp('user-select', 'auto', False),
    MakeProp('content', 'normal', False)
  ];
end;

class function TGpStyle.IsInheritedProperty(const AName: string): Boolean;
var
  I: Integer;
  Props: TArray<TGpStylePropInfo>;
  Key: string;
begin
  Key := PropKey(AName);
  if IsCustomProperty(Key) then
    Exit(True); // custom properties inherit
  Props := StagedProperties;
  for I := 0 to High(Props) do
    if PropKey(Props[I].Name) = Key then
      Exit(Props[I].Inherit);
  Result := False; // unknown props: not inherited (CSS default for unknown)
end;

class function TGpStyle.InitialValue(const AName: string): string;
var
  I: Integer;
  Props: TArray<TGpStylePropInfo>;
  Key: string;
begin
  Key := PropKey(AName);
  if IsCustomProperty(Key) then
    Exit(''); // custom property initial = guaranteed-invalid
  Props := StagedProperties;
  for I := 0 to High(Props) do
    if PropKey(Props[I].Name) = Key then
      Exit(Props[I].Initial);
  Result := ''; // unknown prop: no known initial
end;

// ---------- TGpComputedStyle ----------

class function TGpComputedStyle.Create(const AItems: TGpStyledPropertyList): TGpComputedStyle;
begin
  Result.FItems := AItems;
end;

function TGpComputedStyle.Count: Integer;
begin
  Result := Length(FItems);
end;

function TGpComputedStyle.HasProperty(const AName: string): Boolean;
var
  I: Integer;
  Key: string;
begin
  Key := PropKey(AName);
  for I := 0 to High(FItems) do
    if PropKey(FItems[I].Name) = Key then
      Exit(True);
  Result := False;
end;

function TGpComputedStyle.GetPropertyValue(const AName: string): string;
var
  I: Integer;
  Key: string;
begin
  Key := PropKey(AName);
  for I := 0 to High(FItems) do
    if PropKey(FItems[I].Name) = Key then
      Exit(FItems[I].Value);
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
  Lower: string;
  P: Integer;
begin
  Result := 0;
  Lower := AsciiLower(S);
  P := AStart;
  while P <= Length(S) do
  begin
    P := Pos('var(', Lower, P);
    if P = 0 then
      Exit;
    // token boundary: preceding char must not be an ident char
    if (P <= 1) or not (((S[P - 1] >= 'a') and (S[P - 1] <= 'z')) or
      ((S[P - 1] >= 'A') and (S[P - 1] <= 'Z')) or ((S[P - 1] >= '0') and (S[P - 1] <= '9')) or
      (S[P - 1] = '-') or (S[P - 1] = '_')) then
      Exit(P);
    Inc(P, 4);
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
  Key: string;
begin
  Key := PropKey(Name);
  Result := False;
  for K := 0 to High(Items) do
    if PropKey(Items[K].Name) = Key then
      Exit(True);
end;

function CssItemGet(const CS: TGpCssComputedStyle; const Name: string; out Value: string): Boolean;
begin
  Result := CS.HasProperty(Name);
  if Result then
    Value := CS.GetPropertyValue(Name)
  else
    Value := '';
end;

// split top-level whitespace (not inside parens/strings)
function SplitTopLevelSpace(const S: string): TArray<string>;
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
    if (Depth = 0) and (Ch <= ' ') then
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
// (originals first; expanded appended; CssItemGet returns first match).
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
  Result := Default(TGpMediaContext);
  Result.MediaType := 'screen';
  Result.Width := 1024;
  Result.Height := 768;
  Result.Orientation := 'landscape';
  Result.ColorScheme := 'light';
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
    P := AElement.Parent;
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

  procedure AddItem(const AName, AValue: string);
  begin
    SetLength(Items, Length(Items) + 1);
    Items[High(Items)].Name := AName;
    Items[High(Items)].Value := AValue;
  end;

  function IsCascadeKeyword(const V: string): Boolean;
  begin
    var L := AsciiLower(Trim(V));
    Result := (L = 'inherit') or (L = 'initial') or (L = 'unset') or (L = 'revert') or (L = 'revert-layer');
  end;

  // @property registration lookup by exact (case-sensitive) name (32.e)
  function FindReg(const AName: string): Integer;
  var
    RI: Integer;
  begin
    Result := -1;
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

begin
  Items := nil;
  Props := TGpStyle.StagedProperties;
  if AElement = nil then
    Exit(TGpComputedStyle.Create(nil));

  if APseudo <> '' then
    Base := TGpCss.GetComputedStyleCtxPseudo(AElement, ASheets, AMediaContext, APseudo)
  else
    Base := TGpCss.GetComputedStyleCtx(AElement, ASheets, AMediaContext);
  Base := ExpandShorthands(Base);

  // ---- custom properties first (inherited unless @property says otherwise;
  // inherit/initial/unset keywords; @property registration 32.e) ----
  Regs := TGpCss.RegisteredProperties(ASheets);
  // gather custom-property names from base + parent + registrations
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
        var Seen := False;
        for var SI := 0 to CustomCount - 1 do
          if CustomKeys[SI] = K then
            Seen := True;
        if not Seen then
        begin
          SetLength(CustomKeys, CustomCount + 1);
          CustomKeys[CustomCount] := K;
          Inc(CustomCount);
        end;
      end;
  for var RG := 0 to High(Regs) do
  begin
    var RK := Regs[RG].Name;
    var RSeen := False;
    for var SI2 := 0 to CustomCount - 1 do
      if CustomKeys[SI2] = RK then
        RSeen := True;
    if not RSeen then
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
    var Owned := Base.HasProperty(CKName);
    var OwnedVal: string;
    CssItemGet(Base, CKName, OwnedVal);
    var InheritedVal := '';
    if AHasParent then
      InheritedVal := AParentStyle.GetPropertyValue(CKName);
    var Keyword := AsciiLower(Trim(OwnedVal));
    var RegIdx := FindReg(CKName);
    var InheritedPresent := AHasParent and AParentStyle.HasProperty(CKName);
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
  for I := 0 to High(Props) do
  begin
    var PName := Props[I].Name;
    var PKey := PropKey(PName);
    var Declared: Boolean;
    var RawValue: string;
    Declared := CssItemGet(Base, PKey, RawValue);
    var Kw := AsciiLower(Trim(RawValue));
    var FinalValue: string;

    // var() resolution on declared value
    var ResolvedValue := RawValue;
    if Declared then
      ResolvedValue := TGpStyle.ResolveValue(RawValue, CustomResolved, 0);

    if Declared and (AsciiLower(Trim(ResolvedValue)) = 'inherit') or Declared and (Kw = 'inherit') then
    begin
      if AHasParent and AParentStyle.HasProperty(PKey) then
        FinalValue := AParentStyle.GetPropertyValue(PKey)
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared and ((AsciiLower(Trim(ResolvedValue)) = 'initial') or (Kw = 'initial')) then
      FinalValue := Props[I].Initial
    else if Declared and (Kw = 'revert') then
    begin
      // 32.b: literal `revert` is resolved by the Gp.Css cascade (origin
      // rollback); reaching here with a raw `revert` means it came from a
      // caller-built base — fall back as `unset` (next-best behavior).
      if Props[I].Inherit and AHasParent and AParentStyle.HasProperty(PKey) then
        FinalValue := AParentStyle.GetPropertyValue(PKey)
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared and ((AsciiLower(Trim(ResolvedValue)) = 'unset') or (Kw = 'unset') or
      (AsciiLower(Trim(ResolvedValue)) = 'revert')) then
    begin
      // final clause: a var()-produced `revert` is invalid per spec
      // (revert cannot be produced by var()) -> unset behavior (32.b)
      if Props[I].Inherit and AHasParent and AParentStyle.HasProperty(PKey) then
        FinalValue := AParentStyle.GetPropertyValue(PKey)
      else
        FinalValue := Props[I].Initial;
    end
    else if Declared then
      FinalValue := ResolvedValue
    else if Props[I].Inherit and AHasParent and AParentStyle.HasProperty(PKey) then
      FinalValue := AParentStyle.GetPropertyValue(PKey)
    else
      FinalValue := Props[I].Initial;

    // invalid var() -> treat as unset
    if Declared and (Trim(ResolvedValue) = '') and (Trim(RawValue) <> '') and not IsCascadeKeyword(RawValue) then
    begin
      if Props[I].Inherit and AHasParent and AParentStyle.HasProperty(PKey) then
        FinalValue := AParentStyle.GetPropertyValue(PKey)
      else
        FinalValue := Props[I].Initial;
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
    var Known := False;
    for var KI := 0 to High(Props) do
      if PropKey(Props[KI].Name) = UKey then
        Known := True;
    if not Known then
      AddItem(UName, TGpStyle.ResolveValue(Base.Items[UI].Value, CustomResolved, 0));
  end;

  Result := TGpComputedStyle.Create(Items);
end;

end.

