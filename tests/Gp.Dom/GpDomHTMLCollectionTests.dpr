{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomHTMLCollectionTests;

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
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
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

var
  Doc: TGpDocument;
  Root, Span1, Span2, Nested, Extra, Klass: TGpElement;
  Nodes: TGpChildNodes;
  Children: TGpHTMLCollection;
  Coll: TGpHTMLCollection;
  Removed: TGpNode;
  Seen: Integer;
  E: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Create;
  try
    Root := Doc.CreateElement('div');
    Doc.AppendChild(Root);

    // ---------- live childNodes NodeList ----------
    Nodes := Root.ChildNodes;
    Children := Root.Children; // live HTMLCollection; node-owned
    Check(Nodes.Length = 0, 'childNodes empty');
    Check(Children.Length = 0, 'children empty');

    Root.AppendChild(Doc.CreateTextNode('hello'));
    Check(Nodes.Length = 1, 'childNodes text added');
    Check(Nodes[0].Kind = gpNodeText, 'childNodes text kind');
    Check(Nodes[0].Data = 'hello', 'childNodes text data');
    Check(Children.Length = 0, 'children ignores text');
    Check(Root.ChildCount = 1, 'ChildCount text');

    Span1 := Doc.CreateElement('span');
    Span1.SetAttribute('class', 'k');
    Root.AppendChild(Span1);
    Check(Nodes.Length = 2, 'childNodes element added');
    Check(Nodes[1] = Span1, 'childNodes order');
    Check(Nodes.Item(1) = Span1, 'childNodes Item');
    Check(Children.Length = 1, 'children element added');
    Check(Children[0] = Span1, 'children first element');

    Extra := Doc.CreateElement('b');
    Root.InsertBefore(Extra, Span1); // inserts before Span1
    Check(Nodes.Length = 3, 'childNodes insert');
    Check(Children.Length = 2, 'children insert');
    Check(Children[0] = Extra, 'children insertion order');
    Check(Children[1] = Span1, 'children shifted');

    Removed := Root.RemoveChild(Root.FirstChild); // removes text node
    Removed.Free;
    Check(Nodes.Length = 2, 'childNodes removal');
    Check(Children.Length = 2, 'children removal irrelevant');

    Nested := Doc.CreateElement('i');
    Removed := Root.ReplaceChild(Nested, Root.FirstChild); // replaces first element
    Removed.Free;
    Check(Nodes.Length = 2, 'childNodes replace');
    Check(Children.Length = 2, 'children replace');
    Check(Children[0] = Nested, 'children replacement order');

    // for-in over childNodes iterates a snapshot
    Seen := 0;
    for E in Nodes do Inc(Seen);
    Check(Seen = 2, 'childNodes for-in');

    // snapshot iteration while mutating: collection reads are live between accesses
    Check(Nodes.Length = 2, 'childNodes live re-read');

    Root.Clear;
    Check(Nodes.Length = 0, 'childNodes Clear');
    Check(Children.Length = 0, 'children Clear');

    // ---------- live GetElementsByTagName ----------
    Span1 := Doc.CreateElement('span');
    Root.AppendChild(Span1);

    Nested := Doc.CreateElement('p');
    Root.AppendChild(Nested);
    Span2 := Doc.CreateElement('span');
    Nested.AppendChild(Span2);
    Root.AppendChild(Doc.CreateElement('b'));

    Coll := Root.GetElementsByTagName('span');
    try
      Check(Coll.Length = 2, 'GetElementsByTagName initial');
      Check(Coll[0] = Span1, 'GetElementsByTagName order 1');
      Check(Coll[1] = Span2, 'GetElementsByTagName order 2');

      Extra := Doc.CreateElement('span'); // Extra reused for a span
      Root.AppendChild(Extra);
      Check(Coll.Length = 3, 'GetElementsByTagName add invalidation');

      Removed := Span1.Remove;
      Removed.Free;
      Check(Coll.Length = 2, 'GetElementsByTagName remove invalidation');

      // matching is case-insensitive; created collections filter current tree
    finally
      Coll.Free;
    end;

    Coll := Root.GetElementsByTagName('SPAN');
    try
      Check(Coll.Length = 2, 'GetElementsByTagName case');
    finally
      Coll.Free;
    end;

    // root itself is excluded
    Span1 := Doc.CreateElement('span');
    Span1.AppendChild(Doc.CreateElement('span'));
    Coll := Span1.GetElementsByTagName('span');
    try
      Check(Coll.Length = 1, 'GetElementsByTagName root excluded');
    finally
      Coll.Free;
    end;
    Span1.Free; // detached; owns its own detached child

    Root.Clear;

    // ---------- live GetElementsByClassName ----------
    Klass := Doc.CreateElement('p');
    Klass.SetAttribute('class', 'other');
    Root.AppendChild(Klass);
    Root.SetAttribute('class', 'k'); // root excluded

    Coll := Root.GetElementsByClassName('k');
    try
      Check(Coll.Length = 0, 'GetElementsByClassName root excluded + no match');
      Klass.AddClass('k');
      Check(Coll.Length = 1, 'GetElementsByClassName attribute invalidation add');
      Check(Coll[0] = Klass, 'GetElementsByClassName item');
      Klass.RemoveClass('k');
      Check(Coll.Length = 0, 'GetElementsByClassName attribute invalidation remove');
      Klass.AddClass('k');
      Check(Coll.Length = 1, 'GetElementsByClassName re-add');
      Removed := Klass.Remove;
      Removed.Free;
      Check(Coll.Length = 0, 'GetElementsByClassName child removal');
    finally
      Coll.Free;
    end;

    // ---------- document-level getElementsBy* + children ----------
    Root.Clear;
    Root.RemoveAttribute('class');
    Nested := Doc.CreateElement('span');
    Nested.SetAttribute('class', 'k');
    Root.AppendChild(Nested);

    Coll := Doc.GetElementsByTagName('span');
    try
      Check(Coll.Length = 1, 'document GetElementsByTagName');
      Nested.Remove.Free;
      Check(Coll.Length = 0, 'document GetElementsByTagName invalidation');
    finally
      Coll.Free;
    end;

    Nested := Doc.CreateElement('span');
    Nested.SetAttribute('class', 'k');
    Root.AppendChild(Nested);

    Coll := Doc.GetElementsByClassName('k');
    try
      Check(Coll.Length = 1, 'document GetElementsByClassName');
      Nested.RemoveClass('k');
      Check(Coll.Length = 0, 'document GetElementsByClassName invalidation');
    finally
      Coll.Free;
    end;

    // Doc.Children lists direct element children only
    Check(Doc.Children.Length >= 1, 'document children');
  finally
    Doc.Free;
  end;

  // ---- 25.b audit: multi-token class names + tag-name case rules ----
  Doc := TGpDocument.Parse('<body><div id=a class="x y"></div><div id=b class="x"></div><span id=c class="y x"></span></body>');
  try
    Coll := Doc.GetElementsByClassName('x y');
    try
      Check(Coll.Length = 2, 'GetElementsByClassName two tokens');
    finally Coll.Free; end;
    Coll := Doc.GetElementsByClassName('  y   x ');
    try
      Check(Coll.Length = 2, 'GetElementsByClassName tokens whitespace-trimmed');
    finally Coll.Free; end;
    Coll := Doc.GetElementsByClassName('');
    try
      Check(Coll.Length = 0, 'GetElementsByClassName empty');
    finally Coll.Free; end;
    Coll := Doc.GetElementsByClassName('x z');
    try
      Check(Coll.Length = 0, 'GetElementsByClassName missing token');
    finally Coll.Free; end;
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><DIV id=a></DIV><svg><rect id=r></rect><foreignObject id=f></foreignObject></svg></body>');
  try
    Coll := Doc.GetElementsByTagName('DIV');
    try Check(Coll.Length = 1, 'GetElementsByTagName HTML name case-insensitive'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('div');
    try Check(Coll.Length = 1, 'GetElementsByTagName HTML lowercase'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('RECT');
    try Check(Coll.Length = 0, 'GetElementsByTagName foreign name exact'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('rect');
    try Check(Coll.Length = 1, 'GetElementsByTagName foreign lowercase'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('foreignObject');
    try Check(Coll.Length = 1, 'GetElementsByTagName foreignObject exact'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('foreignobject');
    try Check(Coll.Length = 0, 'GetElementsByTagName foreignObject case matters'); finally Coll.Free; end;
    Coll := Doc.GetElementsByTagName('*');
    try Check(Coll.Length >= 5, 'GetElementsByTagName *'); finally Coll.Free; end;
  finally Doc.Free; end;

  Writeln('GpDomHTMLCollectionTests PASS');
end.
