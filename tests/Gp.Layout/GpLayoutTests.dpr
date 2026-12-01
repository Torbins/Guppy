{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLayoutTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Tree: TGpStyledTree;

begin
  Doc := TGpDocument.Parse('<body><p class="x">hi<span>s</span></p><div>d</div></body>');
  Sheet := TGpCss.ParseStyleSheet('p { color: red; } p.x { font-weight: bold; } span { color: blue; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    Tree := TGpStyledTree.BuildDefault(Doc.QuerySelector('body'), Sheets);
    // root
    Check(Tree.Element <> nil, 'root element');
    Check(Tree.Element.TagName = 'body', 'root tag');
    Check(Tree.ChildCount = 2, 'root children'); // <p> + <div>, text excluded
    // <p class=x> styled
    Check(Tree.Child(0).Element.TagName = 'p', 'child p');
    Check(Tree.Child(0).Style.GetPropertyValue('color') = 'red', 'p color');
    Check(Tree.Child(0).Style.GetPropertyValue('font-weight') = 'bold', 'p.x font-weight');
    // nested <span>
    Check(Tree.Child(0).ChildCount = 1, 'p child count'); // span; text excluded
    Check(Tree.Child(0).Child(0).Element.TagName = 'span', 'nested span');
    Check(Tree.Child(0).Child(0).Style.GetPropertyValue('color') = 'blue', 'span color');
    // inherited color into span? span own color=blue wins; <div> inherits nothing set
    Check(Tree.Child(1).Element.TagName = 'div', 'child div');
    // leaf has no element children
    Check(Tree.Child(1).ChildCount = 0, 'leaf empty');
  finally
    Sheet.Free;
    Doc.Free;
  end;

  // ---- TGpBox: box tree from styled tree; display mapping; display:none pruning ----
  Sheet := TGpCss.ParseStyleSheet('p { display: block; } span { display: inline; } .hide { display: none; } div { display: block; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<body><p>hi<span>s</span></p><span class="hide">gone</span><div>d</div></body>');
  try
    var Box := TGpBox.BuildFrom(TGpStyledTree.BuildDefault(Doc.QuerySelector('body'), Sheets));
    Check(Box.ChildCount = 2, 'box children (display:none pruned)');
    Check(Box.Child(0).Kind = gpBoxBlock, 'p block');
    Check(Box.Child(0).ChildCount = 1, 'span child');
    Check(Box.Child(0).Child(0).Kind = gpBoxInline, 'span inline');
    Check(Box.Child(1).Kind = gpBoxBlock, 'div block');
    Check(Box.Child(1).ChildCount = 0, 'leaf empty');
  finally
    Sheet.Free;
    Doc.Free;
  end;

  Writeln('GpLayoutTests PASS');
end.
