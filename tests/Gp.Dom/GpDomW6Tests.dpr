{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW6Tests;

// PLAN W6: Geometry, viewport, observers behavior. Exercises
// DOMRect/DOMRectList, DOMPoint/DOMPointReadOnly, DOMMatrix/DOMMatrixReadOnly,
// DOMQuad, plus Screen/ScreenOrientation/VisualViewport/ResizeObserver/
// IntersectionObserver/BarProp presence, and Element.getBoundingClientRect/
// getClientRects (staged zero/nil until step 52 layout).

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

procedure TestDOMRect;
var
  R: TGpDOMRect;
  RRO: TGpDOMRectReadOnly;
  RectF: TGpRectF;
  Init: TGpDOMRectInit;
begin
  R := TGpDOMRect.Create;
  Check((R.X = 0) and (R.Y = 0) and (R.Width = 0) and (R.Height = 0), 'DOMRect default');
  Check((R.Top = 0) and (R.Right = 0) and (R.Bottom = 0) and (R.Left = 0), 'DOMRect default computed');
  R.Free;

  R := TGpDOMRect.Create(10, 20, 100, 200);
  Check((R.X = 10) and (R.Y = 20) and (R.Width = 100) and (R.Height = 200), 'DOMRect ctor values');
  Check((R.Top = 20) and (R.Right = 110) and (R.Bottom = 220) and (R.Left = 10), 'DOMRect computed');
  R.X := 50;
  Check((R.X = 50) and (R.Left = 50), 'DOMRect write x');
  R.Width := 200;
  Check((R.Width = 200) and (R.Right = 250), 'DOMRect write width');
  R.Free;

  RectF := TGpRectF.Create(1.5, 2.5, 3.5, 4.5);
  R := TGpDOMRect.Create(RectF);
  Check((R.X = 1.5) and (R.Y = 2.5) and (R.Width = 3.5) and (R.Height = 4.5), 'DOMRect from TGpRectF');
  R.Free;

  Init := TGpDOMRectInit.Default;
  Init.X := 7; Init.Y := 8; Init.Width := 9; Init.Height := 10;
  RRO := TGpDOMRectReadOnly.FromRect(Init);
  try
    Check((RRO.X = 7) and (RRO.Y = 8) and (RRO.Width = 9) and (RRO.Height = 10), 'DOMRectReadOnly.FromRect');
    Check((RRO.Top = 8) and (RRO.Right = 16) and (RRO.Bottom = 18) and (RRO.Left = 7), 'DOMRectReadOnly computed');
  finally
    RRO.Free;
  end;

  R := TGpDOMRect.Create(1, 2, 3, 4);
  Check(R.ToJSON() = '{"x":1,"y":2,"width":3,"height":4}', 'DOMRect toJSON');
  R.Free;

  Writeln('  DOMRect OK');
end;

procedure TestDOMRectList;
var
  List: TGpDOMRectList;
  R1, R2: TGpDOMRectReadOnly;
begin
  List := TGpDOMRectList.Create([]);
  try
    Check(List.Length = 0, 'DOMRectList empty length');
    Check(List.Item(0) = nil, 'DOMRectList empty item');
  finally
    List.Free;
  end;

  R1 := TGpDOMRectReadOnly.Create(1, 2, 3, 4);
  R2 := TGpDOMRectReadOnly.Create(5, 6, 7, 8);
  List := TGpDOMRectList.Create([R1, R2]);
  try
    Check(List.Length = 2, 'DOMRectList length 2');
    Check(List.Item(0) = R1, 'DOMRectList item 0');
    Check(List.Item(1) = R2, 'DOMRectList item 1');
    Check(List.Item(2) = nil, 'DOMRectList item OOR nil');
    Check(List[0] = R1, 'DOMRectList default prop');
    Check((List[0].X = 1) and (List[0].Y = 2), 'DOMRectList item props');
  finally
    List.Free; // frees R1, R2 too (owned)
  end;

  Writeln('  DOMRectList OK');
end;

procedure TestDOMPoint;
var
  P: TGpDOMPoint;
  PRO: TGpDOMPointReadOnly;
  Init: TGpDOMPointInit;
begin
  P := TGpDOMPoint.Create;
  Check((P.X = 0) and (P.Y = 0) and (P.Z = 0) and (P.W = 1), 'DOMPoint default');
  P.Free;

  P := TGpDOMPoint.Create(10, 20, 30, 40);
  Check((P.X = 10) and (P.Y = 20) and (P.Z = 30) and (P.W = 40), 'DOMPoint ctor values');
  P.X := 100;
  Check(P.X = 100, 'DOMPoint write x');
  P.Free;

  Init := TGpDOMPointInit.Default;
  Init.X := 1; Init.Y := 2; Init.Z := 3; Init.W := 4;
  PRO := TGpDOMPointReadOnly.FromPoint(Init);
  try
    Check((PRO.X = 1) and (PRO.Y = 2) and (PRO.Z = 3) and (PRO.W = 4), 'DOMPointReadOnly.FromPoint');
  finally
    PRO.Free;
  end;

  P := TGpDOMPoint.Create(1, 2, 3, 4);
  Check(P.ToJSON() = '{"x":1,"y":2,"z":3,"w":4}', 'DOMPoint toJSON');
  P.Free;

  Writeln('  DOMPoint OK');
end;

procedure TestDOMMatrix;
var
  M: TGpDOMMatrix;
  MRO: TGpDOMMatrixReadOnly;
begin
  M := TGpDOMMatrix.Create;
  Check((M.A = 1) and (M.B = 0) and (M.C = 0) and (M.D = 1) and (M.E = 0) and (M.F = 0), 'DOMMatrix identity');
  Check(M.IsIdentity and M.Is2D, 'DOMMatrix flags');
  M.Free;

  M := TGpDOMMatrix.Create;
  M.M11 := 2; M.M12 := 3; M.M21 := 4; M.M22 := 5; M.M41 := 100; M.M42 := 200;
  Check((M.A = 2) and (M.B = 4) and (M.C = 3) and (M.D = 5), 'DOMMatrix aliases');
  Check((M.E = 100) and (M.F = 200), 'DOMMatrix e-f');
  M.Free;

  M := TGpDOMMatrix.Create;
  M.TranslateSelf(10, 20);
  Check((M.E = 10) and (M.F = 20), 'DOMMatrix translateSelf');
  M.Free;

  M := TGpDOMMatrix.Create;
  M.ScaleSelf(2, 3);
  Check((M.M11 = 2) and (M.M22 = 3), 'DOMMatrix scaleSelf');
  M.Free;

  M := TGpDOMMatrix.Create;
  Check(M.ToJSON() <> '', 'DOMMatrix toJSON non-empty');
  M.Free;

  // ReadOnly matrix still works
  MRO := TGpDOMMatrixReadOnly.Create;
  Check(MRO.IsIdentity, 'DOMMatrixReadOnly identity');
  MRO.Free;

  Writeln('  DOMMatrix OK');
end;

procedure TestDOMQuad;
var
  Q: TGpDOMQuad;
  B: TGpDOMRectReadOnly;
  R: TGpDOMRectReadOnly;
begin
  R := TGpDOMRectReadOnly.Create(10, 20, 100, 200);
  Q := TGpDOMQuad.Create(R);
  try
    Check((Q.P1.X = 10) and (Q.P1.Y = 20), 'DOMQuad P1');
    Check((Q.P2.X = 110) and (Q.P2.Y = 20), 'DOMQuad P2');
    Check((Q.P3.X = 110) and (Q.P3.Y = 220), 'DOMQuad P3');
    Check((Q.P4.X = 10) and (Q.P4.Y = 220), 'DOMQuad P4');
  finally
    Q.Free;
    R.Free;
  end;

  Q := TGpDOMQuad.FromRect(TGpDOMRectInit.Default);
  try
    Check((Q.P1.X = 0) and (Q.P1.Y = 0), 'DOMQuad.FromRect');
  finally
    Q.Free;
  end;

  Q := TGpDOMQuad.Create(TGpDOMPointInit.Default, TGpDOMPointInit.Default,
    TGpDOMPointInit.Default, TGpDOMPointInit.Default);
  B := Q.GetBounds();
  try
    Check((B.X = 0) and (B.Y = 0) and (B.Width = 0) and (B.Height = 0), 'DOMQuad GetBounds empty');
  finally
    B.Free;
    Q.Free;
  end;

  Writeln('  DOMQuad OK');
end;

procedure TestElementGeometry;
var
  Doc: TGpDocument;
  El: TGpElement;
  Rects: TGpDOMRectList;
  Rect: TGpDOMRect;
begin
  Doc := TGpDocument.Parse('<body><div id=d>x</div></body>');
  try
    El := Doc.GetElementById('d');

    Rects := El.GetClientRects();
    try
      Check(Rects <> nil, 'getClientRects non-nil');
      Check(Rects.Length = 0, 'getClientRects empty (staged)');
    finally
      Rects.Free;
    end;

    Rect := El.GetBoundingClientRect();
    try
      Check(Rect <> nil, 'getBoundingClientRect non-nil');
      Check((Rect.X = 0) and (Rect.Y = 0) and (Rect.Width = 0) and (Rect.Height = 0),
        'getBoundingClientRect zero (staged)');
    finally
      Rect.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('  Element geometry OK');
end;

procedure TestViewportTypes;
var
  Bar: TGpBarProp;
  Screen: TGpScreen;
  VV: TGpVisualViewport;
  RO: TGpResizeObserver;
  IO: TGpIntersectionObserver;
  Entry: TGpIntersectionObserverEntry;
  Rect, Rect2, Rect3: TGpDOMRectReadOnly;
  El: TGpElement;
  Doc: TGpDocument;
begin
  Doc := TGpDocument.Parse('<body><div id=d>x</div></body>');
  try
    El := Doc.GetElementById('d');

    Bar := TGpBarProp.Create;
    try
      Check(Bar.Visible = True, 'BarProp visible default');
    finally
      Bar.Free;
    end;
    Bar := TGpBarProp.Create(False);
    try
      Check(not Bar.Visible, 'BarProp visible False');
    finally
      Bar.Free;
    end;

    Screen := TGpScreen.Create;
    try
      Check(Screen.Width > 0, 'Screen width');
      Check(Screen.Height > 0, 'Screen height');
      Check(Screen.Orientation <> nil, 'Screen orientation');
      Check(Screen.Orientation.Type_ = 'landscape-primary', 'ScreenOrientation type');
    finally
      Screen.Free;
    end;

    VV := TGpVisualViewport.Create;
    try
      Check(VV.Width = 1024, 'VisualViewport width');
      Check(VV.Height = 768, 'VisualViewport height');
      Check(VV.Scale = 1, 'VisualViewport scale');
    finally
      VV.Free;
    end;

    RO := TGpResizeObserver.Create(nil);
    try
      RO.Observe(El);
      RO.Unobserve(El);
      RO.Disconnect;
    finally
      RO.Free;
    end;

    IO := TGpIntersectionObserver.Create;
    try
      Check(IO.Root = nil, 'IO root nil');
      Check(IO.RootMargin = '', 'IO rootMargin empty');
      Check(Length(IO.Thresholds) = 0, 'IO thresholds empty');
      Rect := TGpDOMRectReadOnly.Create(0, 0, 100, 100);
      Rect2 := TGpDOMRectReadOnly.Create(0, 0, 100, 100);
      Rect3 := TGpDOMRectReadOnly.Create(0, 0, 100, 100);
      Entry := TGpIntersectionObserverEntry.Create(0, Rect, Rect2, Rect3, True, 1.0, El);
      try
        Check(Entry.IsIntersecting, 'Entry isIntersecting');
        Check(Entry.IntersectionRatio = 1.0, 'Entry ratio');
      finally
        Entry.Free;
      end;
      Check(Length(IO.TakeRecords()) = 0, 'IO takeRecords empty');
    finally
      IO.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('  Viewport types OK');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Writeln('--- W6: Geometry ---');
  TestDOMRect;
  TestDOMRectList;
  TestDOMPoint;
  TestDOMMatrix;
  TestDOMQuad;
  Writeln('--- W6: Element geometry ---');
  TestElementGeometry;
  Writeln('--- W6: Viewport types ---');
  TestViewportTypes;
  Writeln('GpDomW6Tests PASS');
end.