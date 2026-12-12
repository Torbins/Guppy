{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomMutationObserverTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  // record sink shared by callbacks
  GLog: TArray<TGpMutationRecord>;
  GCount: Integer;

procedure LogCb(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);
begin
  Inc(GCount);
  SetLength(GLog, Length(GLog) + 1);
  GLog[High(GLog)] := ARecord;
end;

procedure ClearLog;
begin GLog := nil; GCount := 0; end;

function LastRec: TGpMutationRecord;
begin Result := GLog[High(GLog)]; end;

var
  Doc: TGpDocument;
  Obs: TGpMutationObserver;
  Init: TGpMutationObserverInit;
  Body, A, B, C, X, Txt: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><span id="a">A</span><span id="b">B</span><span id="c">C</span></body>');
  try
    Body := Doc.QuerySelector('body');
    A := Doc.GetElementById('a'); B := Doc.GetElementById('b'); C := Doc.GetElementById('c');
    Obs := TGpMutationObserver.Create(LogCb);
    try
      // ---- childList insertion ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);

      ClearLog;
      X := Doc.CreateElement('em');
      Body.AppendChild(X);
      Check(GCount = 1, 'append -> 1 record');
      Check(LastRec.MutationType = gpMutationChildList, 'append type childList');
      Check(LastRec.Target = Body, 'append target parent');
      Check(Length(LastRec.AddedNodes) = 1, 'append added 1');
      Check(LastRec.AddedNodes[0] = X, 'append added node');
      Check(Length(LastRec.RemovedNodes) = 0, 'append removed 0');
      Check(LastRec.PreviousSibling = C, 'append prev sibling');
      Check(LastRec.NextSibling = nil, 'append next nil');

      // ---- childList removal ----
      ClearLog;
      Body.RemoveChild(X);
      Check(GCount = 1, 'remove -> 1 record');
      Check(Length(LastRec.RemovedNodes) = 1, 'remove removed 1');
      Check(LastRec.RemovedNodes[0] = X, 'remove removed node');
      Check(LastRec.PreviousSibling = C, 'remove prev sibling');
      Check(LastRec.NextSibling = nil, 'remove next nil');

      // ---- re-parenting: removal on old parent + insertion on new parent ----
      ClearLog;
      Body.AppendChild(A); // move A to end
      Check(GCount = 2, 're-parent -> 2 records');
      Check(LastRec.Target = Body, 're-parent target');
      Check(Length(GLog[0].RemovedNodes) = 1, 're-parent removal record');
      Check(GLog[0].RemovedNodes[0] = A, 're-parent removed node');
      Check(GLog[1].AddedNodes[0] = A, 're-parent added node');

      // ---- ReplaceChild: removal + insertion ----
      ClearLog;
      Body.ReplaceChild(Doc.CreateElement('i'), B);
      Check(GCount = 2, 'replace -> 2 records');
      Check(GLog[0].RemovedNodes[0] = B, 'replace removed');
      Check(GLog[1].AddedNodes[0].Name = 'i', 'replace added');

      // ---- noise on non-matching nodes is filtered ----
      ClearLog;
      TGpElement(A).SetAttribute('id', 'a2'); // attributes not observed
      Check(GCount = 0, 'unobserved mutation type filtered');

      // ---- subtree=false: child mutations inside a child element are NOT seen ----
      ClearLog;
      // add a text child inside A; Body-level observation on Body, subtree=false
      A.AppendChild(Doc.CreateTextNode('x'));
      Check(GCount = 0, 'non-subtree ignores descendants');

      // ---- subtree=true ----
      Obs.Disconnect;
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Init.Subtree := True;
      Obs.Observe(Body, Init);
      ClearLog;
      A.AppendChild(Doc.CreateTextNode('y'));
      Check(GCount = 1, 'subtree sees descendants');
      Check(LastRec.Target = A, 'subtree target descendant');

      // ---- re-observe same target replaces options ----
      Obs.Observe(Body, TGpMutationObserverInit.Default); // observe nothing
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Check(GCount = 0, 're-observe replaces options');

      // ---- Disconnect ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);
      Obs.Disconnect;
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Check(GCount = 0, 'disconnect stops');

      // ---- attributes + oldValue + filter ----
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Init.AttributeOldValue := True;
      Init.Subtree := True;
      SetLength(Init.AttributeFilter, 1);
      Init.AttributeFilter[0] := 'class';
      Obs.Observe(Body, Init);
      ClearLog;
      TGpElement(A).SetAttribute('class', 'hello');
      Check(GCount = 1, 'attribute record');
      Check(LastRec.MutationType = gpMutationAttributes, 'attribute type');
      Check(LastRec.AttributeName = 'class', 'attribute name lowercase');
      Check(not LastRec.HasOldValue, 'no old value when newly added');
      TGpElement(A).SetAttribute('class', 'world');
      Check(GCount = 2, 'attribute change record');
      Check(LastRec.HasOldValue, 'old value present');
      Check(LastRec.OldValue = 'hello', 'old value value');
      // filtered-out attribute not reported
      ClearLog;
      TGpElement(A).SetAttribute('id', 'zz');
      Check(GCount = 0, 'attributeFilter excludes');
      // removal reported with old value
      TGpElement(A).RemoveAttribute('class');
      Check(GCount = 1, 'attribute removal record');
      Check(LastRec.OldValue = 'world', 'removal old value');
      Obs.Disconnect;

      // ---- characterData + oldValue ----
      Init := TGpMutationObserverInit.Default;
      Init.CharacterData := True;
      Init.CharacterDataOldValue := True;
      Txt := A.FirstChild; // text node inside A
      Obs.Observe(Txt, Init);
      ClearLog;
      Txt.Data := 'changed';
      Check(GCount = 1, 'characterData record');
      Check(LastRec.MutationType = gpMutationCharacterData, 'characterData type');
      Check(LastRec.Target = Txt, 'characterData target');
      Check(LastRec.HasOldValue, 'characterData old value present');
      ClearLog;
      Txt.TextContent := 'again';
      Check(GCount = 1, 'textContent triggers characterData');
      Obs.Disconnect;

      // ---- attribute-oldValue flag off strips OldValue ----
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Init.AttributeOldValue := False;
      Obs.Observe(A, Init);
      ClearLog;
      TGpElement(A).SetAttribute('data-x', '1');
      Check(GCount = 1, 'attribute without oldValue requested');
      Check(not LastRec.HasOldValue, 'oldValue stripped when not requested');
      Obs.Disconnect;

      // ---- observing a node that gets destroyed is safe ----
      C := Doc.CreateElement('section');
      Body.AppendChild(C);
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(C, Init);
      C.Remove;
      C.Free; // must not leave dangling observation
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Check(GCount = 0, 'freed observed target unregistered');

      // no pending records leak across checks
      Check(GCount = 0, 'quiet at end');

      // detached nodes are caller-owned (Gp.Dom: detaching never frees)
      X.Free; B.Free;
    finally
      Obs.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpDomMutationObserverTests PASS');
end.
