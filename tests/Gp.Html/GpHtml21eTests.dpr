{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml21eTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function Find(const ASource: string; AKind: TGpHtmlTokenKind): TGpHtmlToken;
var
  T: TGpHtmlToken;
begin
  Result := Default(TGpHtmlToken);
  Result.Kind := gpHtmlEOF;
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if T.Kind = AKind then
      Exit(T);
end;

function FirstNonDoctype(const ASource: string): TGpHtmlToken;
var
  T: TGpHtmlToken;
begin
  Result := Default(TGpHtmlToken);
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if (T.Kind <> gpHtmlDoctype) and (T.Kind <> gpHtmlEOF) then
      Exit(T);
end;

function TokenCount(const ASource: string; AKind: TGpHtmlTokenKind): Integer;
var
  T: TGpHtmlToken;
begin
  Result := 0;
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if T.Kind = AKind then
      Inc(Result);
end;

var
  D: TGpHtmlToken;
  A: TGpHtmlToken;
  Toks: TArray<TGpHtmlToken>;
  AttrCount: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;

  // lowercase doctype name
  D := Find('<!DOCTYPE HTML>', gpHtmlDoctype);
  Check(D.Name = 'html', 'doctype name lowercased');
  Check(not D.ForceQuirks, 'doctype not quirks');
  D := Find('<!doctype HtMl>', gpHtmlDoctype);
  Check(D.Name = 'html', 'doctype ci name');
  D := Find('<!DoCtYpE html>', gpHtmlDoctype);
  Check(D.Name = 'html', 'doctype keyword case-insensitive');

  // PUBLIC ids + SYSTEM id
  D := Find('<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">', gpHtmlDoctype);
  Check(D.Name = 'html', 'doctype public name');
  Check(D.PublicId = '-//W3C//DTD HTML 4.01//EN', 'public id');
  Check(D.SystemId = 'http://www.w3.org/TR/html4/strict.dtd', 'system id');
  D := Find('<!DOCTYPE html SYSTEM "about:legacy-compat">', gpHtmlDoctype);
  Check(D.SystemId = 'about:legacy-compat', 'system only');
  Check(D.PublicId = '', 'no public');
  D := Find('<!DOCTYPE html PUBLIC ''pub'' ''sys''>', gpHtmlDoctype);
  Check((D.PublicId = 'pub') and (D.SystemId = 'sys'), 'single-quoted ids');

  // force-quirks
  D := Find('<!DOCTYPE>', gpHtmlDoctype);
  Check(D.ForceQuirks and (D.Name = ''), 'no name quirks');
  D := Find('<!DOCTYPE html PUBLIC>', gpHtmlDoctype);
  Check(D.ForceQuirks, 'public no id quirks');
  D := Find('<!DOCTYPE html SYSTEM>', gpHtmlDoctype);
  Check(D.ForceQuirks, 'system no id quirks');

  // malformed markup declaration -> bogus comment, not doctype
  Check(TokenCount('<!DOC>', gpHtmlDoctype) = 0, '<!DOC> not doctype');
  Check(TokenCount('<!DOC>', gpHtmlComment) = 1, '<!DOC> bogus comment');
  Check(TokenCount('<!foo>', gpHtmlComment) = 1, '<!foo> bogus comment');
  Check(TokenCount('<!DOC>', gpHtmlDoctype) = 0, 'no doctype from <!DOC>');

  // </> produces no token
  Toks := TGpHtmlTokenizer.Tokenize('a</>b');
  AttrCount := 0;
  var TextOut := '';
  for var T in Toks do
  begin
    if T.Kind = gpHtmlEndTag then
      Inc(AttrCount);
    if T.Kind = gpHtmlText then
      TextOut := TextOut + T.Data;
  end;
  Check(AttrCount = 0, '</> no end tag');
  Check(TextOut = 'ab', '</> no token, text preserved');

  // duplicate attributes: first wins
  A := FirstNonDoctype('<a x="1" x="2">');
  Check(A.Kind = gpHtmlStartTag, 'start tag');
  AttrCount := 0;
  for var i := 0 to High(A.Attributes) do
    if A.Attributes[i].Name = 'x' then
      Inc(AttrCount);
  Check(AttrCount = 1, 'dup attr single');
  Check((Length(A.Attributes) >= 1) and (A.Attributes[0].Value = '1'), 'first attr wins');
  // case-insensitive duplicate name
  A := FirstNonDoctype('<a x="1" X="2">');
  Check(Length(A.Attributes) = 1, 'dup attr case-insensitive single');
  Check(A.Attributes[0].Value = '1', 'first wins case-insensitive');

  Writeln('PASS');
end.
