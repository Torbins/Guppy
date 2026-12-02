{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Layout;

// Gp.Layout - staged styled-tree + block layout (Delphi-native; no Gecko).
// Phase 5 MVP scaffolding. Styled tree: element + TGpComputedStyle + children.
// No box geometry yet; no paint; no origin... see docs/PROGRESS.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Math, System.SyncObjs, Gp.Dom, Gp.Css, Gp.Style;

type
  TGpStyledTree = record
  private
    FElement: TGpElement;
    FStyle: TGpComputedStyle;
    FChildren: TArray<TGpStyledTree>;
  public
    class function Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext): TGpStyledTree; static;
    class function BuildDefault(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpStyledTree; static;
    property Element: TGpElement read FElement;
    property Style: TGpComputedStyle read FStyle;
    property Children: TArray<TGpStyledTree> read FChildren;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpStyledTree; inline;
  end;

  TGpBoxKind = (gpBoxBlock, gpBoxInline, gpBoxAnonymousBlock, gpBoxAnonymousInline, gpBoxNone);

  TGpLayoutRect = record
    Left, Top, Width, Height: Double;
    class function Create(const ALeft, ATop, AWidth, AHeight: Double): TGpLayoutRect; static; inline;
  end;

  // staged box tree scaffolding; no geometry/layout/paint yet
  TGpBox = record
  private
    FKind: TGpBoxKind;
    FElement: TGpElement;
    FStyle: TGpComputedStyle;
    FChildren: TArray<TGpBox>;
    FRect: TGpLayoutRect;
  public
    class function BuildFrom(const ATree: TGpStyledTree): TGpBox; static;
    property Kind: TGpBoxKind read FKind;
    property Element: TGpElement read FElement;
    property Style: TGpComputedStyle read FStyle;
    property Children: TArray<TGpBox> read FChildren;
    property Rect: TGpLayoutRect read FRect;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpBox; inline;
  end;

  // staged normal-flow block layout (px); no inline/float/position/scroll
  TGpLayout = record
  public
    class function LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double): TGpLayoutRect; static;
    // minimal UA stylesheet; prepend before author sheets (author wins); staged subset.
    // Shared instance owned by Gp.Layout (created once, freed at unit finalization):
    // callers must not Free or modify it.
    class function UAStyleSheet: TGpCssStyleSheet; static;
    // sheets with the shared UA sheet prepended (UA entry is not caller-owned)
    class function WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>; static;
  end;

implementation

var
  GUAStyleSheet: TGpCssStyleSheet = nil; // see TGpLayout.UAStyleSheet

function DefaultMediaCtx: TGpMediaContext; inline;
begin
  Result := Default(TGpMediaContext);
  Result.MediaType := 'screen';
  Result.Width := 1024;
  Result.Height := 768;
  Result.Orientation := 'landscape';
  Result.ColorScheme := 'light';
end;

class function TGpStyledTree.Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext): TGpStyledTree;
var
  N: TGpNode;
  I: Integer;
  ChildEl: TGpElement;
begin
  Result.FElement := AElement;
  Result.FChildren := nil;
  if AElement = nil then
  begin
    Result.FStyle := TGpComputedStyle.Create(nil);
    Exit;
  end;
  Result.FStyle := TGpStyle.ComputedStyleCtx(AElement, ASheets, AMediaContext);
  for I := 0 to AElement.ChildCount - 1 do
  begin
    N := AElement.Child[I];
    if N.Kind <> gpNodeElement then
      Continue;
    ChildEl := TGpElement(N);
    SetLength(Result.FChildren, Length(Result.FChildren) + 1);
    Result.FChildren[High(Result.FChildren)] := TGpStyledTree.Build(ChildEl, ASheets, AMediaContext);
  end;
end;

class function TGpStyledTree.BuildDefault(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpStyledTree;
begin
  Result := TGpStyledTree.Build(AElement, ASheets, DefaultMediaCtx);
end;

function TGpStyledTree.ChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TGpStyledTree.Child(Index: Integer): TGpStyledTree;
begin
  Result := FChildren[Index];
end;

function BoxKindForDisplay(const Display: string): TGpBoxKind;
var
  D: string;
begin
  D := Trim(Display);
  if (D = '') or (D = 'inline') then
    Result := gpBoxInline
  else if (D = 'none') then
    Result := gpBoxNone
  else
    Result := gpBoxBlock; // block/inline-block/list-item/... -> block scaffolding
end;

class function TGpBox.BuildFrom(const ATree: TGpStyledTree): TGpBox;
var
  I: Integer;
  ChildBox: TGpBox;
begin
  Result.FElement := ATree.Element;
  Result.FStyle := ATree.Style;
  Result.FChildren := nil;
  Result.FKind := BoxKindForDisplay(ATree.Style.GetPropertyValue('display'));
  if Result.FKind = gpBoxNone then
    Exit; // display:none -> no box, no children
  for I := 0 to ATree.ChildCount - 1 do
  begin
    ChildBox := TGpBox.BuildFrom(ATree.Child(I));
    if ChildBox.FKind = gpBoxNone then
      Continue; // prune display:none subtree
    SetLength(Result.FChildren, Length(Result.FChildren) + 1);
    Result.FChildren[High(Result.FChildren)] := ChildBox;
  end;
end;

function TGpBox.ChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TGpBox.Child(Index: Integer): TGpBox;
begin
  Result := FChildren[Index];
end;

class function TGpLayoutRect.Create(const ALeft, ATop, AWidth, AHeight: Double): TGpLayoutRect;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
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

function PxVal(const S: TGpComputedStyle; const Name: string; const Default: Double): Double;
var
  V, L: string;
  N: Double;
  Code: Integer;
begin
  Result := Default;
  if not S.HasProperty(Name) then
    Exit;
  V := Trim(S.GetPropertyValue(Name));
  L := V;
  if (L = '') or (L = 'auto') or (L = 'none') or (L = 'medium') or (L = 'thin') or (L = 'thick') then
    Exit;
  // strip trailing 'px'
  if (Length(L) >= 2) and (Copy(LowerCase(L), Length(L) - 1, 2) = 'px') then
    L := Trim(Copy(L, 1, Length(L) - 2));
  Val(L, N, Code);
  if Code = 0 then
    Result := N;
end;

// width value: px (or bare number) or staged percentage of containing width; 'auto'/empty/none/medium/thin/thick -> Default
function WidthPx(const S: TGpComputedStyle; const Name: string; const Base, Default: Double): Double;
var
  V, NumStr: string;
  N: Double;
  Code: Integer;
begin
  Result := Default;
  V := Trim(S.GetPropertyValue(Name));
  if (V = '') or (V = 'auto') or (V = 'none') or (V = 'medium') or (V = 'thin') or (V = 'thick') then Exit;
  // staged percentage: NN% -> NN% of Base
  if (Length(V) >= 2) and (V[Length(V)] = '%') then
  begin
    NumStr := Trim(Copy(V, 1, Length(V) - 1));
    Val(NumStr, N, Code);
    if Code = 0 then Result := N * Base / 100;
    Exit;
  end;
  // strip trailing 'px'
  if (Length(V) >= 2) and (Copy(AsciiLower(V), Length(V) - 1, 2) = 'px') then V := Trim(Copy(V, 1, Length(V) - 2));
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function BorderWidthPx(const S: TGpComputedStyle; const Side: string): Double;
begin
  // border occupies space only when border-<side>-style <> none
  Result := 0;
  if AsciiLower(Trim(S.GetPropertyValue('border-' + Side + '-style'))) = 'none' then
    Exit;
  Result := PxVal(S, 'border-' + Side + '-width', 0);
end;

// next block sibling after FromIndex: its margin-top + True; False if none
function TryNextBlockMarginTop(const ABox: TGpBox; const FromIndex: Integer; out AMarginTop: Double): Boolean;
var
  J: Integer;
begin
  AMarginTop := 0;
  for J := FromIndex + 1 to ABox.ChildCount - 1 do
    if ABox.FChildren[J].FKind = gpBoxBlock then
    begin
      AMarginTop := PxVal(ABox.FChildren[J].FStyle, 'margin-top', 0);
      Exit(True);
    end;
  Result := False;
end;

class function TGpLayout.LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double): TGpLayoutRect;
var
  S: TGpComputedStyle;
  ML, MR, MT, MB: Double;
  PL, PR, PT, PB: Double;
  BL, BR, BT, BB: Double;
  ContentX, ContentY, ContentW, ContentH: Double;
  OuterW, CurY, H: Double;
  I: Integer;
  ChildR: TGpLayoutRect;
  WidthDecl: Boolean;
  HeightDecl: Double;
  ChildBottom, MBi, NextMT: Double;
  HasNextBlock: Boolean;
  MinW, MaxW, MinH, MaxH: Double;
  BorderBox: Boolean;
  MLAuto, MRAuto: Boolean;
  Remaining: Double;
  Relative: Boolean;
  OffX, OffY, BaseLeft, BaseTop, RW: Double;
  RUnshifted: TGpLayoutRect;
begin
  S := ABox.FStyle;
  ML := PxVal(S, 'margin-left', 0); MR := PxVal(S, 'margin-right', 0);
  MT := PxVal(S, 'margin-top', 0); MB := PxVal(S, 'margin-bottom', 0);
  PL := PxVal(S, 'padding-left', 0); PR := PxVal(S, 'padding-right', 0);
  PT := PxVal(S, 'padding-top', 0); PB := PxVal(S, 'padding-bottom', 0);
  BL := BorderWidthPx(S, 'left'); BR := BorderWidthPx(S, 'right');
  BT := BorderWidthPx(S, 'top'); BB := BorderWidthPx(S, 'bottom');

  // box-sizing: border-box -> declared width/height include padding+border (staged; min/max still on content; no %)
  BorderBox := AsciiLower(Trim(S.GetPropertyValue('box-sizing'))) = 'border-box';

  // width: declared px or fill containing width minus horizontal edges
  WidthDecl := S.HasProperty('width') and (Trim(S.GetPropertyValue('width')) <> 'auto') and (Trim(S.GetPropertyValue('width')) <> '');
  if WidthDecl then
  begin
    ContentW := WidthPx(S, 'width', AContainingWidth, 0); // px or staged % of containing width
    if BorderBox then
      ContentW := ContentW - PL - PR - BL - BR; // border-box: width = content + padding + border
  end
  else
    ContentW := AContainingWidth - ML - MR - BL - BR - PL - PR;
  if ContentW < 0 then
    ContentW := 0;
  // min/max-width clamp (staged px; CSS2.1 order: max then min, min wins; 'none'/'auto'=no bound; no % intrinsic)
  MaxW := PxVal(S, 'max-width', -1);
  if (MaxW >= 0) and (ContentW > MaxW) then ContentW := MaxW;
  MinW := PxVal(S, 'min-width', 0);
  if ContentW < MinW then ContentW := MinW;

  // horizontal auto margins (CSS2.1 §10.3.3; staged: only when width declared; no overconstrain adjust; no % )
  if WidthDecl then
  begin
    MLAuto := AsciiLower(Trim(S.GetPropertyValue('margin-left'))) = 'auto';
    MRAuto := AsciiLower(Trim(S.GetPropertyValue('margin-right'))) = 'auto';
    if MLAuto or MRAuto then
    begin
      Remaining := AContainingWidth - (ML + MR + BL + BR + PL + PR + ContentW);
      if Remaining < 0 then Remaining := 0; // auto margins -> 0 when overconstrained
      if MLAuto and MRAuto then
      begin
        ML := Remaining / 2; MR := Remaining / 2; // center
      end
      else if MLAuto then ML := Remaining // push to right
      else MR := Remaining;                // push left; margin-right auto absorbs (no positioning effect)
    end;
  end;
  OuterW := ContentW + ML + MR + BL + BR + PL + PR;

  ContentX := AX + ML + BL + PL;
  ContentY := AY + MT + BT + PT;
  CurY := ContentY;

  // normal-flow block children stacked vertically (staged: only block children laid out)
  // adjacent-sibling vertical margin collapsing (CSS2.1 §8.3.1, staged):
  //   collapsed gap = max(0, largest positive) + min(0, smallest negative) between prevBottom and nextTop margins;
  //   positive-only -> max; both-negative -> most negative (not sum); mixed -> positive + negative;
  //   only between adjacent block siblings; no collapsing with parent/first/last-child; no clearance.
  for I := 0 to ABox.ChildCount - 1 do
  begin
    if ABox.FChildren[I].FKind <> gpBoxBlock then
      Continue;
    ChildR := TGpLayout.LayoutBlock(ABox.FChildren[I], ContentW, ContentX, CurY);
    ChildBottom := ChildR.Top + ChildR.Height;
    MBi := PxVal(ABox.FChildren[I].FStyle, 'margin-bottom', 0);
    HasNextBlock := TryNextBlockMarginTop(ABox, I, NextMT);
    if HasNextBlock then
      // space = collapsed - NextMT; child itself adds NextMT inside LayoutBlock
      CurY := ChildBottom + (Max(0, Max(MBi, NextMT)) + Min(0, Min(MBi, NextMT))) - NextMT
    else
      CurY := ChildBottom + MBi;
  end;

  // height: declared px or content
  HeightDecl := PxVal(S, 'height', -1);
  if HeightDecl >= 0 then
  begin
    ContentH := HeightDecl;
    if BorderBox then
      ContentH := ContentH - PT - PB - BT - BB; // border-box: height = content + padding + border
  end
  else
    ContentH := CurY - ContentY;
  if ContentH < 0 then
    ContentH := 0;
  // min/max-height clamp (staged px; CSS2.1 order: max then min, min wins; 'none'/'auto'=no bound; no % intrinsic)
  MaxH := PxVal(S, 'max-height', -1);
  if (MaxH >= 0) and (ContentH > MaxH) then ContentH := MaxH;
  MinH := PxVal(S, 'min-height', 0);
  if ContentH < MinH then ContentH := MinH;

  H := ContentH + PT + PB + BT + BB;
  // rect width historically = content + padding (no border); for border-box add border to reach CSS border-box total
  BaseLeft := AX + ML + BL; BaseTop := AY + MT + BT;
  if BorderBox then RW := ContentW + PL + PR + BL + BR else RW := ContentW + PL + PR;
  RUnshifted := TGpLayoutRect.Create(BaseLeft, BaseTop, RW, H);

  // position:relative (CSS, staged px): shift own rect only; flow/siblings use unshifted; no subtree shift; no %
  Relative := AsciiLower(Trim(S.GetPropertyValue('position'))) = 'relative';
  if Relative then
  begin
    OffX := PxVal(S, 'left', 0);                                   // left wins over right
    if AsciiLower(Trim(S.GetPropertyValue('left'))) = 'auto' then OffX := -PxVal(S, 'right', 0);
    OffY := PxVal(S, 'top', 0);                                    // top wins over bottom
    if AsciiLower(Trim(S.GetPropertyValue('top'))) = 'auto' then OffY := -PxVal(S, 'bottom', 0);
    ABox.FRect := TGpLayoutRect.Create(BaseLeft + OffX, BaseTop + OffY, RW, H);
  end
  else
    ABox.FRect := RUnshifted;
  Result := RUnshifted; // flow uses unshifted normal-flow position
end;

class function TGpLayout.UAStyleSheet: TGpCssStyleSheet;
const
  UA_CSS =
    'html,body{display:block;margin:0;padding:0}' +
    'div,p,section,article,header,footer,main,aside,nav,h1,h2,h3,h4,h5,h6,ul,ol,li,dl,dt,dd,blockquote,pre,figure,figcaption,address,hr,form,fieldset,table{display:block}' +
    'body{margin:8px}' +
    'h1{display:block;font-size:2em;font-weight:bold;margin-top:0.67em;margin-bottom:0.67em}' +
    'h2{display:block;font-size:1.5em;font-weight:bold;margin-top:0.83em;margin-bottom:0.83em}' +
    'h3{display:block;font-size:1.17em;font-weight:bold;margin-top:1em;margin-bottom:1em}' +
    'h4{display:block;font-weight:bold;margin-top:1.33em;margin-bottom:1.33em}' +
    'h5{display:block;font-size:0.83em;font-weight:bold;margin-top:1.67em;margin-bottom:1.67em}' +
    'h6{display:block;font-size:0.67em;font-weight:bold;margin-top:2.33em;margin-bottom:2.33em}' +
    'p{margin-top:1em;margin-bottom:1em}' +
    'ul,ol{margin-top:1em;margin-bottom:1em;padding-left:40px}' +
    'blockquote{margin-top:1em;margin-bottom:1em;margin-left:40px;margin-right:40px}' +
    'pre{font-family:monospace;white-space:pre}' +
    'a{display:inline;text-decoration-line:underline}' +
    'span,em,strong,i,b,a,code{display:inline}';
var
  Sheet: TGpCssStyleSheet;
begin
  Result := GUAStyleSheet;
  if Result <> nil then
    Exit;
  Sheet := TGpCss.ParseStyleSheet(UA_CSS);
  // lock-free lazy init: losing racer frees its copy
  if TInterlocked.CompareExchange<TGpCssStyleSheet>(GUAStyleSheet, Sheet, nil) <> nil then
    Sheet.Free;
  Result := GUAStyleSheet;
end;

class function TGpLayout.WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>;
var
  I: Integer;
begin
  SetLength(Result, Length(ASheets) + 1);
  Result[0] := TGpLayout.UAStyleSheet; // UA origin staged: first; author sheets win
  for I := 0 to High(ASheets) do
    Result[I + 1] := ASheets[I];
end;

initialization

finalization
  FreeAndNil(GUAStyleSheet);

end.
