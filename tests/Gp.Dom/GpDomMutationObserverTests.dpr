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
  // record sinks shared by callbacks
  GLog: TArray<TGpMutationRecord>;
  GCount: Integer;
  GOrder: string;
  GListCalls: Integer;
  GListBatch: TGpMutationRecords;
  GRemovedNames: string;
  GHookCount: Integer;
  GHookTarget: TGpNode;
  GHookKind: TGpMutationType;
  GLoop: TGpEventLoop;

procedure LogCb(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);
begin
  Inc(GCount);
  SetLength(GLog, Length(GLog) + 1);
  GLog[High(GLog)] := ARecord;
  GOrder := GOrder + 'C';
end;

procedure ListCb(const ARecords: TGpMutationRecords; AObserver: TGpMutationObserver);
var
  R: TGpMutationRecord;
  N: TGpNode;
begin
  Inc(GListCalls);
  GListBatch := ARecords;
  GRemovedNames := '';
  for R in ARecords do
    for N in R.RemovedNodes do
      GRemovedNames := GRemovedNames + N.Name + ',';
end;

procedure HookCb(ATarget: TGpNode; AKind: TGpMutationType);
begin
  Inc(GHookCount);
  GHookTarget := ATarget;
  GHookKind := AKind;
end;

procedure ClearLog;
begin GLog := nil; GCount := 0; GOrder := ''; end;

function LastRec: TGpMutationRecord;
begin Result := GLog[High(GLog)]; end;

procedure Pump;
begin
  GLoop.RunUntilIdle;
end;

procedure ClearDirtyTree(ANode: TGpNode);
var
  C: TGpNode;
begin
  ANode.ClearDirty;
  for C in ANode.ChildNodes do
    ClearDirtyTree(C);
end;

var
  Doc: TGpDocument;
  Obs, ObsList, ObsDef: TGpMutationObserver;
  Init: TGpMutationObserverInit;
  Body, A, B, C, X, Txt, Tmp, Tmp2, Div1: TGpNode;
  Recs: TGpMutationRecords;
  HookId: Integer;
  SerialBefore: UInt64;
  I: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><span id="a">A</span><span id="b">B</span><span id="c">C</span></body>');
  GLoop := TGpEventLoop.Create;
  try
    Body := Doc.QuerySelector('body');
    A := Doc.GetElementById('a'); B := Doc.GetElementById('b'); C := Doc.GetElementById('c');
    Obs := TGpMutationObserver.Create(LogCb, GLoop);
    ObsList := TGpMutationObserver.Create(ListCb, GLoop);
    try
      // ---- childList insertion: queued, delivered only on microtask pump ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);

      ClearLog;
      X := Doc.CreateElement('em');
      Body.AppendChild(X);
      Check(GCount = 0, 'append not delivered synchronously');
      Check(Obs.PendingRecordCount = 1, 'append queued 1 record');
      Pump;
      Check(Obs.PendingRecordCount = 0, 'queue drained after pump');
      Check(GCount = 1, 'append -> 1 record');
      Check(LastRec.MutationType = gpMutationChildList, 'append type childList');
      Check(LastRec.Target = Body, 'append target parent');
      Check(Length(LastRec.AddedNodes) = 1, 'append added 1');
      Check(LastRec.AddedNodes[0] = X, 'append added node');
      Check(Length(LastRec.RemovedNodes) = 0, 'append removed 0');
      Check(LastRec.PreviousSibling = C, 'append prev sibling');
      Check(LastRec.NextSibling = nil, 'append next nil');

      // ---- list callback: one batched call for several mutations ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      ObsList.Observe(Body, Init);
      GListCalls := 0;
      Tmp := Doc.CreateElement('u');
      Body.AppendChild(Tmp);
      Tmp2 := Doc.CreateElement('u');
      Body.AppendChild(Tmp2);
      Check(GListCalls = 0, 'list callback not synchronous');
      Check(ObsList.PendingRecordCount = 2, 'list observer queued 2');
      Pump;
      Check(GListCalls = 1, 'list callback batched into 1 call');
      Check(Length(GListBatch) = 2, 'list batch has 2 records');
      ObsList.Disconnect;
      Body.RemoveChild(Tmp);
      Tmp.Free; // detached, caller-owned
      Pump;
      ClearLog;

      // ---- childList removal ----
      Body.RemoveChild(X);
      Check(GCount = 0, 'remove not delivered synchronously');
      Pump;
      Check(GCount = 1, 'remove -> 1 record');
      Check(Length(LastRec.RemovedNodes) = 1, 'remove removed 1');
      Check(LastRec.RemovedNodes[0] = X, 'remove removed node');
      Check(LastRec.PreviousSibling = C, 'remove prev sibling');
      Check(LastRec.NextSibling = Tmp2, 'remove next sibling');

      // ---- microtask delivery runs before the next macrotask ----
      ClearLog;
      GLoop.PostTask(procedure begin GOrder := GOrder + 'M'; end);
      Body.AppendChild(Doc.CreateElement('w'));
      Pump;
      Check(GOrder = 'CM', 'microtask delivered before macrotask');

      // ---- re-parenting: removal on old parent + insertion on new parent ----
      ClearLog;
      Body.AppendChild(A); // move A to end
      Pump;
      Check(GCount = 2, 're-parent -> 2 records');
      Check(LastRec.Target = Body, 're-parent target');
      Check(Length(GLog[0].RemovedNodes) = 1, 're-parent removal record');
      Check(GLog[0].RemovedNodes[0] = A, 're-parent removed node');
      Check(GLog[1].AddedNodes[0] = A, 're-parent added node');

      // ---- ReplaceChild: removal + insertion ----
      ClearLog;
      Body.ReplaceChild(Doc.CreateElement('i'), B);
      Pump;
      Check(GCount = 2, 'replace -> 2 records');
      Check(GLog[0].RemovedNodes[0] = B, 'replace removed');
      Check(GLog[1].AddedNodes[0].Name = 'i', 'replace added');

      // ---- noise on non-matching nodes is filtered ----
      ClearLog;
      TGpElement(A).SetAttribute('id', 'a2'); // attributes not observed
      Pump;
      Check(GCount = 0, 'unobserved mutation type filtered');

      // ---- subtree=false: child mutations inside a child element are NOT seen ----
      ClearLog;
      A.AppendChild(Doc.CreateTextNode('x'));
      Pump;
      Check(GCount = 0, 'non-subtree ignores descendants');

      // ---- subtree=true ----
      Obs.Disconnect;
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Init.Subtree := True;
      Obs.Observe(Body, Init);
      ClearLog;
      A.AppendChild(Doc.CreateTextNode('y'));
      Pump;
      Check(GCount = 1, 'subtree sees descendants');
      Check(LastRec.Target = A, 'subtree target descendant');

      // ---- re-observe same target replaces options ----
      Obs.Observe(Body, TGpMutationObserverInit.Default); // observe nothing
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Pump;
      Check(GCount = 0, 're-observe replaces options');

      // ---- takeRecords: returns pending, clears queue, no delivery ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);
      ClearLog;
      Tmp := Doc.CreateElement('q');
      Body.AppendChild(Tmp);
      Check(Obs.PendingRecordCount = 1, 'takeRecords setup queued');
      Recs := Obs.TakeRecords;
      Check(Length(Recs) = 1, 'takeRecords returns 1');
      Check(Recs[0].AddedNodes[0] = Tmp, 'takeRecords added node');
      Check(Obs.PendingRecordCount = 0, 'takeRecords clears queue');
      Pump;
      Check(GCount = 0, 'takeRecords suppresses delivery');
      Recs := nil;

      // ---- disconnect clears pending records ----
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Check(Obs.PendingRecordCount = 1, 'disconnect setup queued');
      Obs.Disconnect;
      Check(Obs.PendingRecordCount = 0, 'disconnect clears queue');
      Pump;
      Check(GCount = 0, 'disconnect suppresses delivery');

      // ---- Disconnect stops further observation ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);
      Obs.Disconnect;
      ClearLog;
      Body.AppendChild(Doc.CreateElement('p'));
      Pump;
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
      Pump;
      Check(GCount = 1, 'attribute record');
      Check(LastRec.MutationType = gpMutationAttributes, 'attribute type');
      Check(LastRec.AttributeName = 'class', 'attribute name lowercase');
      Check(not LastRec.HasOldValue, 'no old value when newly added');
      TGpElement(A).SetAttribute('class', 'world');
      Pump;
      Check(GCount = 2, 'attribute change record');
      Check(LastRec.HasOldValue, 'old value present');
      Check(LastRec.OldValue = 'hello', 'old value value');
      // filtered-out attribute not reported
      ClearLog;
      TGpElement(A).SetAttribute('id', 'zz');
      Pump;
      Check(GCount = 0, 'attributeFilter excludes');
      // removal reported with old value
      TGpElement(A).RemoveAttribute('class');
      Pump;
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
      Pump;
      Check(GCount = 1, 'characterData record');
      Check(LastRec.MutationType = gpMutationCharacterData, 'characterData type');
      Check(LastRec.Target = Txt, 'characterData target');
      Check(LastRec.HasOldValue, 'characterData old value present');
      ClearLog;
      Txt.TextContent := 'again';
      Pump;
      Check(GCount = 1, 'textContent triggers characterData');
      Obs.Disconnect;

      // ---- attribute-oldValue flag off strips OldValue ----
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Init.AttributeOldValue := False;
      Obs.Observe(A, Init);
      ClearLog;
      TGpElement(A).SetAttribute('data-x', '1');
      Pump;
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
      Pump;
      Check(GCount = 0, 'freed observed target unregistered');

      // ---- 27.b: node freed before delivery is scrubbed (no use-after-free) ----
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      Obs.Observe(Body, Init);
      ClearLog;
      Tmp := Doc.CreateElement('tmp');
      Body.AppendChild(Tmp);
      Body.RemoveChild(Tmp);
      Tmp.Free;
      Check(Obs.PendingRecordCount = 0, 'freed node records scrubbed');
      Pump;
      Check(GCount = 0, 'scrubbed records not delivered');

      // ---- 27.b: record about a destroyed target is dropped ----
      Tmp := Doc.CreateElement('section');
      Body.AppendChild(Tmp);
      Pump;
      Obs.Disconnect;
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Obs.Observe(Tmp, Init);
      TGpElement(Tmp).SetAttribute('x', '1');
      Check(Obs.PendingRecordCount = 1, 'target-destroy setup queued');
      Body.RemoveChild(Tmp);
      Tmp.Free;
      Check(Obs.PendingRecordCount = 0, 'destroyed-target record dropped');
      ClearLog;
      Pump;
      Check(GCount = 0, 'destroyed-target record not delivered');

      // ---- 27.b: Clear emits one record with all removed children ----
      Div1 := Doc.CreateElement('div');
      Body.AppendChild(Div1);
      Div1.AppendChild(Doc.CreateElement('span'));
      Div1.AppendChild(Doc.CreateElement('em'));
      Div1.AppendChild(Doc.CreateElement('b'));
      Obs.Disconnect;
      ObsList.Disconnect;
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      ObsList.Observe(Div1, Init);
      GListCalls := 0;
      GRemovedNames := '';
      Div1.Clear;
      Check(Div1.ChildCount = 0, 'clear empties');
      Check(ObsList.PendingRecordCount = 1, 'clear queued 1 record');
      Pump;
      Check(GListCalls = 1, 'clear delivered via list callback');
      Check(GRemovedNames = 'span,em,b,', 'clear removed names in order');
      // removed nodes were freed after delivery (leak check covers double-free)

      // ---- 27.b: Clear + takeRecords transfers ownership to caller ----
      Div1.AppendChild(Doc.CreateElement('i'));
      Div1.AppendChild(Doc.CreateElement('u'));
      Pump; // deliver the insertion records first
      Div1.Clear;
      Recs := ObsList.TakeRecords;
      Check(Length(Recs) = 1, 'clear takeRecords 1 record');
      Check(Length(Recs[0].RemovedNodes) = 2, 'clear takeRecords 2 removed');
      Check(Recs[0].RemovedNodes[0].Name = 'i', 'clear takeRecords alive node');
      for I := 0 to Length(Recs[0].RemovedNodes) - 1 do
        Recs[0].RemovedNodes[I].Free; // caller-owned after takeRecords
      Recs := nil;
      GListCalls := 0;
      Pump;
      Check(GListCalls = 0, 'clear takeRecords suppresses delivery');
      ObsList.Disconnect;

      // ---- 27.a: observer freed before its microtask runs is safe ----
      ObsDef := TGpMutationObserver.Create(LogCb, GLoop);
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      ObsDef.Observe(Body, Init);
      ClearLog;
      Body.AppendChild(Doc.CreateElement('w'));
      ObsDef.Free;
      Pump;
      Check(GCount = 0, 'freed observer microtask is a no-op');

      // ---- 27.a: default event loop delivery ----
      ObsDef := TGpMutationObserver.Create(ListCb);
      Check(ObsDef.EventLoop = nil, 'default loop is implicit');
      Init := TGpMutationObserverInit.Default;
      Init.ChildList := True;
      ObsDef.Observe(Body, Init);
      GListCalls := 0;
      Body.AppendChild(Doc.CreateElement('w'));
      Check(GListCalls = 0, 'default loop not yet pumped');
      GpDefaultEventLoop.RunUntilIdle;
      Check(GListCalls = 1, 'default loop delivers');
      ObsDef.Free;

      // ---- 27.c: dirty bits + synchronous invalidation hook + serial ----
      GHookCount := 0;
      GHookTarget := nil;
      HookId := GpRegisterDomInvalidationHook(HookCb);
      try
        ClearDirtyTree(Doc);
        Check(not A.StyleDirty and not Body.LayoutDirty, 'dirty cleared');
        SerialBefore := GpDomMutationSerial;
        TGpElement(A).SetAttribute('data-dirty', '1');
        Check(A.StyleDirty and A.LayoutDirty, 'attribute dirties element');
        Check(Body.StyleDirty and Body.LayoutDirty, 'attribute dirties ancestors');
        Check(Doc.StyleDirty, 'attribute dirties document');
        Check(GHookCount = 1, 'hook fired synchronously');
        Check(GHookTarget = A, 'hook target');
        Check(GHookKind = gpMutationAttributes, 'hook kind attributes');
        Check(GpDomMutationSerial > SerialBefore, 'mutation serial bumped');

        ClearDirtyTree(Doc);
        ClearLog;
        Txt.Data := 'zz';
        Check(Txt.LayoutDirty and A.LayoutDirty, 'characterData dirties ancestors');
        Check(GHookCount = 2, 'hook fired for characterData');
        Check(GHookKind = gpMutationCharacterData, 'hook kind characterData');

        ClearDirtyTree(Doc);
        Body.AppendChild(Doc.CreateElement('p'));
        Check(Body.StyleDirty and Body.LayoutDirty, 'childList dirties parent');
        Check(GHookKind = gpMutationChildList, 'hook kind childList');
      finally
        GpUnregisterDomInvalidationHook(HookId);
      end;

      // no pending records leak across checks
      Pump;
      Check(GCount = 0, 'quiet at end');

      // detached nodes are caller-owned (Gp.Dom: detaching never frees)
      X.Free; B.Free;
    finally
      Obs.Free;
      ObsList.Free;
    end;
  finally
    GLoop.Free;
    Doc.Free;
  end;

  Writeln('GpDomMutationObserverTests PASS');
end.
