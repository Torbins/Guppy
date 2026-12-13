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
  System.SysUtils, Gp.Types, Gp.Layout, Gp.Style, Gp.Dom;

type
  TGpRenderItemKind = (gpRenderBoxRect, gpRenderBackground, gpRenderBorder,
    gpRenderClip,      // 37.g: clip rect of an overflow-clipping box (painters may ignore staged)
    gpRenderSvgShape); // 37.j: SVG shape with Rect=bounds, Points=paint points

  TGpRenderItem = record
    Kind: TGpRenderItemKind;
    BoxKind: TGpBoxKind;
    Rect: TGpLayoutRect;
    // element tag (lowercase) when a box has an element; '' otherwise
    Tag: string;
    // background color for gpRenderBackground; fill for gpRenderSvgShape
    // ('grad:<c1>:<c2>' encodes a resolved two-stop linear gradient, 37.j);
    // '' otherwise
    Color: string;
    // stroke color for gpRenderSvgShape; '' otherwise
    StrokeColor: string;
    // transformed paint points for gpRenderSvgShape line/path shapes
    Points: TArray<TGpPointF>;
    class function CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag: string): TGpRenderItem; static;
    class function CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string): TGpRenderItem; static;
    class function CreateBorder(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string): TGpRenderItem; static;
    class function CreateClip(const ARect: TGpLayoutRect): TGpRenderItem; static;
    class function CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
      const APoints: TArray<TGpPointF>): TGpRenderItem; static;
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
  Result.StrokeColor := '';
  Result.Points := nil;
end;

class function TGpRenderItem.CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag, AColor: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBackground;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AColor;
  Result.StrokeColor := '';
  Result.Points := nil;
end;

class function TGpRenderItem.CreateBorder(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag, AColor: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBorder;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AColor;
  Result.StrokeColor := '';
  Result.Points := nil;
end;

class function TGpRenderItem.CreateClip(const ARect: TGpLayoutRect): TGpRenderItem;
begin
  Result.Kind := gpRenderClip;
  Result.BoxKind := gpBoxBlock;
  Result.Rect := ARect;
  Result.Tag := '';
  Result.Color := '';
  Result.StrokeColor := '';
  Result.Points := nil;
end;

class function TGpRenderItem.CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
  const APoints: TArray<TGpPointF>): TGpRenderItem;
begin
  Result.Kind := gpRenderSvgShape;
  Result.BoxKind := gpBoxSvgShape;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AFill;
  Result.StrokeColor := AStroke;
  Result.Points := APoints;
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

// border px width (staged; 'thin'/'medium'/'thick'->0 like Gp.Layout; no % intrinsic)
function BorderSideWidth(const S: TGpComputedStyle; const Side: string): Double;
var
  V, L: string;
  N: Double;
  Code: Integer;
begin
  Result := 0;
  if AsciiLowerLocal(Trim(S.GetPropertyValue('border-' + Side + '-style'))) = 'none' then Exit;
  V := Trim(S.GetPropertyValue('border-' + Side + '-width'));
  L := V;
  if (L = '') or (L = 'auto') or (L = 'none') or (L = 'medium') or (L = 'thin') or (L = 'thick') then Exit;
  if (Length(L) >= 2) and (Copy(AsciiLowerLocal(L), Length(L) - 1, 2) = 'px') then L := Trim(Copy(L, 1, Length(L) - 2));
  Val(L, N, Code);
  if Code = 0 then Result := N;
end;

function AnyBorder(const S: TGpComputedStyle): Boolean;
begin
  Result := (BorderSideWidth(S, 'left') > 0) or (BorderSideWidth(S, 'right') > 0) or
            (BorderSideWidth(S, 'top') > 0) or (BorderSideWidth(S, 'bottom') > 0);
end;

procedure AppendItem(var AList: TArray<TGpRenderItem>; const AItem: TGpRenderItem);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AItem;
end;

function StackGroupAndZ(const ABox: TGpBox; out AZ: Integer): Integer;
// 37.f staged stacking: negative z (positioned) < normal flow <
// positioned auto/zero < positive z. z-index on non-positioned boxes
// is ignored except flex/grid items (staged: treated by position only,
// plus flex/grid parents make children z-ordered — approximated by
// always honoring z for children of flex/grid containers via AZ sign).
var
  P, ZV: string;
  Code: Integer;
  N: Double;
  IsPositioned: Boolean;
begin
  P := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('position')));
  IsPositioned := (P = 'relative') or (P = 'absolute') or (P = 'fixed') or (P = 'sticky');
  ZV := Trim(ABox.Style.GetPropertyValue('z-index'));
  AZ := 0;
  if (ZV = '') or SameText(ZV, 'auto') then
  begin
    if IsPositioned then
      Result := 2
    else
      Result := 1;
    Exit;
  end;
  Val(ZV, N, Code);
  if Code <> 0 then
  begin
    if IsPositioned then
      Result := 2
    else
      Result := 1;
    Exit;
  end;
  AZ := Trunc(N);
  if (not IsPositioned) and ((ABox.ParentBox = nil) or
    ((ABox.ParentBox.Kind <> gpBoxFlex) and (ABox.ParentBox.Kind <> gpBoxGrid))) then
  begin
    Result := 1;
    AZ := 0;
    Exit;
  end;
  if AZ < 0 then
    Result := 0
  else if AZ > 0 then
    Result := 3
  else
    Result := 2;
end;

function OverflowClips(const ABox: TGpBox): Boolean;
var
  V: string;
begin
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
  if Result then
    Exit;
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow-x')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
  if Result then
    Exit;
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow-y')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
end;

function PaddingRectOf(const ABox: TGpBox): TGpLayoutRect;
var
  BL, BR, BT, BB, PW: Double;
  R: TGpLayoutRect;
begin
  R := ABox.Rect;
  BL := BorderSideWidth(ABox.Style, 'left');
  BR := BorderSideWidth(ABox.Style, 'right');
  BT := BorderSideWidth(ABox.Style, 'top');
  BB := BorderSideWidth(ABox.Style, 'bottom');
  PW := R.Width;
  if AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('box-sizing'))) = 'border-box' then
    PW := PW - BL - BR;
  if PW < 0 then
    PW := 0;
  Result := TGpLayoutRect.Create(R.Left + BL, R.Top + BT, PW, R.Height - BT - BB);
end;

function SvgPaintValue(const ABox: TGpBox; const AProp: string): string;
// style property wins over the presentation attribute (37.j staged)
begin
  Result := Trim(ABox.Style.GetPropertyValue(AProp));
  if Result <> '' then
    Exit;
  if ABox.Element <> nil then
    ABox.Element.GetAttribute(AProp, Result);
  Result := Trim(Result);
end;

function ResolveGradientFill(const ABox: TGpBox; const AFill: string): string;
// url(#id) -> 'grad:<first-stop>:<last-stop>' (37.j staged protocol
// between Gp.Render and the software painter)
var
  Doc: TGpDocument;
  GradEl, El: TGpElement;
  Id, Prefix: string;
  Stops: TArray<string>;
  I: Integer;
  StopColor: string;
begin
  Result := AFill;
  Prefix := 'url(#';
  if Copy(AsciiLowerLocal(AFill), 1, Length(Prefix)) <> Prefix then
    Exit;
  if (ABox.Element = nil) or (ABox.Element.OwnerDocument = nil) then
    Exit;
  Id := Trim(Copy(AFill, Length(Prefix) + 1, MaxInt));
  if (Length(Id) > 0) and (Id[Length(Id)] = ')') then
    Id := Trim(Copy(Id, 1, Length(Id) - 1));
  Doc := ABox.Element.OwnerDocument;
  GradEl := Doc.GetElementById(Id);
  if GradEl = nil then
    Exit;
  Stops := nil;
  for I := 0 to GradEl.ChildCount - 1 do
  begin
    if GradEl.Child[I].Kind <> gpNodeElement then
      Continue;
    El := TGpElement(GradEl.Child[I]);
    if not SameText(El.LocalName, 'stop') then
      Continue;
    StopColor := Trim(El.GetAttributeOrDefault('stop-color', ''));
    if StopColor = '' then
      StopColor := Trim(El.GetAttributeOrDefault('style', ''));
    SetLength(Stops, Length(Stops) + 1);
    Stops[High(Stops)] := StopColor;
  end;
  if Length(Stops) >= 2 then
    Result := 'grad:' + Stops[0] + ':' + Stops[High(Stops)]
  else if Length(Stops) = 1 then
    Result := 'grad:' + Stops[0] + ':' + Stops[0];
end;

function IsSvgShapeTag(const ATag: string): Boolean;
begin
  Result := (ATag = 'rect') or (ATag = 'circle') or (ATag = 'ellipse') or (ATag = 'line') or
    (ATag = 'polyline') or (ATag = 'polygon') or (ATag = 'path');
end;

procedure CollectBox(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>);
var
  I, J: Integer;
  Tag, Bg, Fill, Stroke: string;
  Order: TArray<TGpBox>;
  GroupA, GroupB, ZA, ZB: Integer;
  TmpBox: TGpBox;
begin
  if ABox.Kind = gpBoxNone then Exit;
  // 36.b: inline text and markers have no paint item yet (text items are
  // 39.b, driven by glyph runs from 38); skip their rects for now.
  if (ABox.Kind = gpBoxInlineText) or (ABox.Kind = gpBoxMarker) then Exit;
  if ABox.Element <> nil then
  begin
    Tag := AsciiLowerLocal(ABox.Element.LocalName);
    if Tag = '' then
      Tag := AsciiLowerLocal(ABox.Element.TagName);
  end
  else
    Tag := '';
  if (ABox.Kind = gpBoxSvgShape) and IsSvgShapeTag(Tag) then
  begin
    Fill := SvgPaintValue(ABox, 'fill');
    if Fill = '' then
      Fill := 'black';
    Fill := ResolveGradientFill(ABox, Fill);
    Stroke := SvgPaintValue(ABox, 'stroke');
    AppendItem(AOut, TGpRenderItem.CreateSvgShape(ABox.Rect, Tag, Fill, Stroke, ABox.SvgPoints));
    Exit; // shapes have no painted children (staged)
  end;
  AppendItem(AOut, TGpRenderItem.CreateBoxRect(ABox.Kind, ABox.Rect, Tag));
  // background-color: emit gpRenderBackground when set (not transparent/empty); staged, no paint order beyond
  if (ABox.Style.HasProperty('background-color')) then
  begin
    Bg := Trim(ABox.Style.GetPropertyValue('background-color'));
    if (Bg <> '') and (AsciiLowerLocal(Bg) <> 'transparent') then
      AppendItem(AOut, TGpRenderItem.CreateBackground(ABox.Kind, ABox.Rect, Tag, Bg));
  end;
  // border: emit gpRenderBorder when any side has style<>none + width>0; staged, no per-side detail; no paint
  if AnyBorder(ABox.Style) then
    AppendItem(AOut, TGpRenderItem.CreateBorder(ABox.Kind, ABox.Rect, Tag, Trim(ABox.Style.GetPropertyValue('border-left-color'))));
  // 37.g: overflow clipping recorded before descendants (staged: both axes)
  if OverflowClips(ABox) then
    AppendItem(AOut, TGpRenderItem.CreateClip(PaddingRectOf(ABox)));
  // 37.f stacking order among children (stable): neg-z, normal, auto/0, pos-z
  SetLength(Order, ABox.ChildCount);
  for I := 0 to ABox.ChildCount - 1 do
    Order[I] := ABox.Child(I);
  for I := 1 to High(Order) do
    for J := High(Order) downto I do
    begin
      GroupA := StackGroupAndZ(Order[J - 1], ZA);
      GroupB := StackGroupAndZ(Order[J], ZB);
      if (GroupB < GroupA) or ((GroupB = GroupA) and (ZB < ZA)) then
      begin
        TmpBox := Order[J - 1];
        Order[J - 1] := Order[J];
        Order[J] := TmpBox;
      end;
    end;
  for I := 0 to High(Order) do
    CollectBox(Order[I], AOut);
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


