{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomMutationTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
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
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function PosOf(N: TGpNode; C: TGpNode): Integer;
var I: Integer;
begin
  for I := 0 to N.ChildCount - 1 do if N.Child[I] = C then Exit(I);
  Result := -1;
end;

var
  Doc: TGpDocument;
  Body, A, B, C, X, Moved, Old: TGpElement;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><span id="a">A</span><span id="b">B</span><span id="c">C</span></body>');
  try
    Body := Doc.QuerySelector('body');
    A := Doc.GetElementById('a'); B := Doc.GetElementById('b'); C := Doc.GetElementById('c');
    Check(Body.ChildCount = 3, 'initial 3');

    // ---- AppendChild / Append ----
    X := Doc.CreateElement('em'); X.TextContent := 'X';
    Body.Append(X);
    Check(Body.ChildCount = 4, 'Append adds');
    Check(Body.LastChild = X, 'append last');
    Check(X.Parent = Body, 'append parent');

    // re-parent existing node (AppendChild moves)
    Body.AppendChild(A); // move A to end
    Check(Body.FirstChild = B, 'move to end removes from front');
    Check(Body.LastChild = A, 'move to end');
    Check(Body.ChildCount = 4, 'move count stable');

    // ---- Prepend ----
    Body.Prepend(B); // move B to front
    Check(Body.FirstChild = B, 'prepend moves to front');

    // ---- InsertBefore ----
    Moved := Doc.CreateElement('i'); Moved.TextContent := 'm';
    Body.InsertBefore(Moved, C); // insert before C
    Check(Moved.Parent = Body, 'insertbefore parent');
    Check(Body.Child[PosOf(Body, Moved) + 1] = C, 'insertbefore order');
    // insert before nil -> append
    Body.InsertBefore(Doc.CreateElement('u'), nil);
    // moving a node before a sibling reorders
    Body.InsertBefore(C, B); // C before B
    Check(Body.FirstChild = C, 'insertbefore reorder first');

    // ---- ReplaceChild ----
    Old := B;
    var NewB := Doc.CreateElement('strong'); NewB.TextContent := 'B!';
    Body.ReplaceChild(NewB, Old); // returns old
    Check(Old.Parent = nil, 'replaced old detached');
    Check(NewB.Parent = Body, 'replacement parent');
    Check(Doc.QuerySelector('strong') = NewB, 'replacement queryable');

    // ---- RemoveChild / Remove ----
    Check(Body.RemoveChild(NewB) = NewB, 'RemoveChild returns');
    Check(NewB.Parent = nil, 'removed parent nil');
    X.Remove(); // detach
    Check(X.Parent = nil, 'Remove detaches');

    // ---- ReplaceWith ----
    var Target := Doc.CreateElement('section'); Target.TextContent := 'S';
    A.ReplaceWith(Target);
    Check(A.Parent = nil, 'replacewith old detached');
    Check(Doc.QuerySelector('section') = Target, 'replacewith new');

    // ---- textContent setter ----
    C.TextContent := 'hello <world>';
    Check(C.ChildCount = 1, 'textContent single child');
    Check(C.FirstChild.Kind = gpNodeText, 'textContent text node');
    Check(C.TextContent = 'hello <world>', 'textContent value');
    C.TextContent := '';
    Check(C.ChildCount = 0, 'textContent empty clears');
    // text node sets data
    var Tn := Doc.CreateTextNode('x');
    Tn.TextContent := 'y';
    Check(Tn.TextContent = 'y', 'text node data set');

    // ---- innerHTML get/set ----
    C.InnerHTML := '<b>bold</b> and <i>it</i>';
    Check(C.ChildCount = 3, 'innerHTML children'); // <b>, text, <i>
    Check(C.InnerHTML = '<b>bold</b> and <i>it</i>', 'innerHTML roundtrip');
    Check(C.QuerySelector('b') <> nil, 'innerHTML query');
    Check(C.TextContent = 'bold and it', 'innerHTML text');

    // innerHTML escaping
    C.InnerHTML := '<span title="a&quot;b">x &amp; y &lt; z</span>';
    Check(C.InnerHTML = '<span title="a&quot;b">x &amp; y &lt; z</span>', 'innerHTML escaping');

    // ---- outerHTML ----
    C.InnerHTML := '<b>x</b>';
    Check(C.OuterHTML = '<span id="c"><b>x</b></span>', 'outerHTML');

    // void elements
    Body.InnerHTML := '<p>a<br>b<img src="x"></p>';
    Check(Body.InnerHTML = '<p>a<br>b<img src="x"></p>', 'void elements');

    // ---- insertAdjacentHTML ----
    Body.InnerHTML := '<div id="t">mid</div>';
    var T := Doc.GetElementById('t');
    T.InsertAdjacentHTML('beforebegin', '<span id="bb">bb</span>');
    T.InsertAdjacentHTML('afterbegin', '<i id="ab">ab</i>');
    T.InsertAdjacentHTML('beforeend', '<i id="be">be</i>');
    T.InsertAdjacentHTML('afterend', '<span id="ae">ae</span>');
    Check(Doc.GetElementById('bb') <> nil, 'beforebegin');
    Check(T.FirstChild.Name = 'i', 'afterbegin'); // <i id=ab> first
    Check(T.LastChild.Name = 'i', 'beforeend');   // <i id=be> last
    Check(Doc.GetElementById('ae') <> nil, 'afterend');
    Check(T.TextContent = 'abmidbe', 'insertAdjacentHTML text');

    // ---- for-in snapshot policy ----
    Body.InnerHTML := '<span>1</span><span>2</span><span>3</span>';
    var Seen := 0;
    for var Ch in Body do
    begin
      Inc(Seen);
      // mutate during iteration; enumerator snapshots children array
      Body.AppendChild(Doc.CreateElement('span'));
    end;
    Check(Seen = 3, 'for-in snapshot during mutation');

    // detached nodes are caller-owned (Gp.Dom: detaching never frees)
    Old.Free; NewB.Free; X.Free; A.Free; Tn.Free;
  finally
    Doc.Free;
  end;

  Writeln('GpDomMutationTests PASS');
end.


