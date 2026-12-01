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
  System.SysUtils, System.Classes, Gp.Dom, Gp.Css, Gp.Style;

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

  // staged box tree scaffolding; no geometry/layout/paint yet
  TGpBox = record
  private
    FKind: TGpBoxKind;
    FElement: TGpElement;
    FStyle: TGpComputedStyle;
    FChildren: TArray<TGpBox>;
  public
    class function BuildFrom(const ATree: TGpStyledTree): TGpBox; static;
    property Kind: TGpBoxKind read FKind;
    property Element: TGpElement read FElement;
    property Style: TGpComputedStyle read FStyle;
    property Children: TArray<TGpBox> read FChildren;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpBox; inline;
  end;

implementation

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

end.
