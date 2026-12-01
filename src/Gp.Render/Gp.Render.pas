{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Render;

// Gp.Render - staged display-list scaffolding (Delphi-native; no Gecko).
// Walks a laid-out TGpBox tree and emits a flat list of draw items.
// Phase 5 MVP scaffolding. No paint, no raster, no GPU; rect-only staged.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Layout;

type
  TGpRenderItemKind = (gpRenderBoxRect, gpRenderBackground); // staged; no paint

  TGpRenderItem = record
    Kind: TGpRenderItemKind;
    BoxKind: TGpBoxKind;
    Rect: TGpLayoutRect;
    // element tag (lowercase) when a box has an element; '' otherwise
    Tag: string;
    // background color for gpRenderBackground; '' otherwise
    Color: string;
    class function CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag: string): TGpRenderItem; static;
    class function CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string): TGpRenderItem; static;
  end;

  TGpDisplayList = record
  private
    FItems: TArray<TGpRenderItem>;
  public
    function Count: Integer; inline;
    function Item(Index: Integer): TGpRenderItem; inline;
    function Items: TArray<TGpRenderItem>; inline;
  end;

  TGpRender = record
  public
    // flatten box tree (pre-order) into display list; skip gpBoxNone; no paint
    class function BuildDisplayList(const ABox: TGpBox): TGpDisplayList; static;
    class function CollectRects(const ABox: TGpBox): TArray<TGpLayoutRect>; static;
  end;

implementation

function AsciiLowerLocal(const S: string): string;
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

class function TGpRenderItem.CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBoxRect;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := '';
end;

class function TGpRenderItem.CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag, AColor: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBackground;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AColor;
end;

function TGpDisplayList.Count: Integer;
begin
  Result := Length(FItems);
end;

function TGpDisplayList.Item(Index: Integer): TGpRenderItem;
begin
  Result := FItems[Index];
end;

function TGpDisplayList.Items: TArray<TGpRenderItem>;
begin
  Result := FItems;
end;

procedure AppendItem(var AList: TArray<TGpRenderItem>; const AItem: TGpRenderItem);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AItem;
end;

procedure CollectBox(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>);
var
  I: Integer;
  Tag, Bg: string;
begin
  if ABox.Kind = gpBoxNone then Exit;
  if ABox.Element <> nil then Tag := AsciiLowerLocal(ABox.Element.TagName) else Tag := '';
  AppendItem(AOut, TGpRenderItem.CreateBoxRect(ABox.Kind, ABox.Rect, Tag));
  // background-color: emit gpRenderBackground when set (not transparent/empty); staged, no paint order beyond
  if (ABox.Style.HasProperty('background-color')) then
  begin
    Bg := Trim(ABox.Style.GetPropertyValue('background-color'));
    if (Bg <> '') and (AsciiLowerLocal(Bg) <> 'transparent') then
      AppendItem(AOut, TGpRenderItem.CreateBackground(ABox.Kind, ABox.Rect, Tag, Bg));
  end;
  for I := 0 to ABox.ChildCount - 1 do
    CollectBox(ABox.Child(I), AOut);
end;

class function TGpRender.BuildDisplayList(const ABox: TGpBox): TGpDisplayList;
begin
  Result.FItems := nil;
  CollectBox(ABox, Result.FItems);
end;

class function TGpRender.CollectRects(const ABox: TGpBox): TArray<TGpLayoutRect>;
var
  L: TGpDisplayList;
  I: Integer;
  N: Integer;
begin
  L := BuildDisplayList(ABox);
  SetLength(Result, L.Count);
  N := 0;
  for I := 0 to L.Count - 1 do
    if L.Item(I).Kind = gpRenderBoxRect then
    begin
      Result[N] := L.Item(I).Rect;
      Inc(N);
    end;
  SetLength(Result, N);
end;

end.
