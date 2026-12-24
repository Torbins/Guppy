{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomProcessingInstructionTests;

// PLAN 23: processing-instruction nodes (Dom kind + factory, tree-builder
// insertion) and doctype public/system identifiers preserved from the
// tokenizer through TGpHtmlNode into TGpDocumentType.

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

function FindKind(const Root: TGpNode; const AKind: TGpNodeKind): TGpNode;
begin
  Result := nil;
  if Root = nil then Exit;
  if Root.Kind = AKind then Exit(Root);
  for var C in Root.ChildNodes do
  begin
    Result := FindKind(C, AKind);
    if Result <> nil then Exit;
  end;
end;

var
  Doc: TGpDocument;
  Pi: TGpProcessingInstruction;
  Node: TGpNode;
  Clone: TGpNode;
  Dt: TGpDocumentType;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- CreateProcessingInstruction ----
  Doc := TGpDocument.Create;
  try
    Pi := Doc.CreateProcessingInstruction('foo', 'bar');
    Check(Pi <> nil, 'CreateProcessingInstruction');
    Check(Pi.Kind = gpNodeProcessingInstruction, 'PI kind');
    Check(Pi.Target = 'foo', 'PI target');
    Check(Pi.Data = 'bar', 'PI data');
    Check(Pi.TextContent = 'bar', 'PI textContent is data');
    Check(Pi.OwnerDocument = Doc, 'PI ownerDocument');
    Doc.AppendChild(Pi);
    Check(Pi.OuterHTML = '<?foo bar?>', 'PI serialization');

    Pi.Data := 'baz';
    Check(Pi.TextContent = 'baz', 'PI data setter');

    Clone := Pi.Clone(True);
    try
      Check(Clone is TGpProcessingInstruction, 'PI clone type');
      Check(Clone.Kind = gpNodeProcessingInstruction, 'PI clone kind');
      Check(TGpProcessingInstruction(Clone).Target = 'foo', 'PI clone target');
      Check(Clone.Data = 'baz', 'PI clone data');
      Check(Clone.IsEqualNode(Pi), 'PI clone equal');
    finally
      Clone.Free;
    end;

    var Empty := Doc.CreateProcessingInstruction('only', '');
    Doc.AppendChild(Empty);
    Check(Empty.OuterHTML = '<?only ?>', 'PI empty data serialization');
  finally
    Doc.Free;
  end;

  // ---- parsed PI in body ----
  Doc := TGpDocument.Parse('<body><?foo bar?>x');
  try
    Node := FindKind(Doc, gpNodeProcessingInstruction);
    Check(Node <> nil, 'parsed PI exists');
    Check(TGpProcessingInstruction(Node).Target = 'foo', 'parsed PI target');
    Check(Node.Data = 'bar', 'parsed PI data');
    Check(Node.Parent = Doc.QuerySelector('body'), 'parsed PI parent is body');
    Check(Doc.QuerySelector('body').TextContent = 'barx', 'body textContent includes PI data');
  finally
    Doc.Free;
  end;

  // ---- "xml" target becomes a bogus comment, not a PI ----
  Doc := TGpDocument.Parse('<body><?xml version="1.0"?>');
  try
    Check(FindKind(Doc, gpNodeProcessingInstruction) = nil, 'xml target: no PI node');
    var Body := Doc.QuerySelector('body');
    Check((Body.ChildCount = 1) and (Body.FirstChild.Kind = gpNodeComment) and
      (Body.FirstChild.Data = '?xml version="1.0"?'), 'xml target bogus comment');
  finally
    Doc.Free;
  end;

  // ---- doctype identifiers survive parsing ----
  Doc := TGpDocument.Parse('<!DOCTYPE html PUBLIC "-//X//EN" "sys"><p>x');
  try
    Node := FindKind(Doc, gpNodeDocumentType);
    Check(Node <> nil, 'doctype node exists');
    Dt := TGpDocumentType(Node);
    Check(Dt.Name = 'html', 'doctype name');
    Check(Dt.HasPublicId and (Dt.PublicId = '-//X//EN'), 'doctype public id');
    Check(Dt.HasSystemId and (Dt.SystemId = 'sys'), 'doctype system id');
    // WHATWG fragment serialization writes only the name.
    Check(Dt.OuterHTML = '<!DOCTYPE html>', 'doctype serialization name only');
    Clone := Dt.Clone(True);
    try
      Check(TGpDocumentType(Clone).PublicId = '-//X//EN', 'doctype clone public id');
      Check(TGpDocumentType(Clone).HasSystemId, 'doctype clone system flag');
    finally
      Clone.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!DOCTYPE potato PUBLIC "go">x');
  try
    Dt := TGpDocumentType(FindKind(Doc, gpNodeDocumentType));
    Check(Dt <> nil, 'public-only doctype exists');
    Check(Dt.HasPublicId and (Dt.PublicId = 'go'), 'public-only public id');
    Check(not Dt.HasSystemId and (Dt.SystemId = ''), 'public-only system absent');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!DOCTYPE html><p>x');
  try
    Dt := TGpDocumentType(FindKind(Doc, gpNodeDocumentType));
    Check(Dt <> nil, 'plain doctype exists');
    Check(not Dt.HasPublicId and not Dt.HasSystemId, 'plain doctype no ids');
  finally
    Doc.Free;
  end;

  Writeln('GpDomProcessingInstructionTests PASS');
end.
