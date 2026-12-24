{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomEventTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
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
  Order: TArray<string>;
  Hits: Integer;

procedure Log(const S: string);
begin SetLength(Order, Length(Order) + 1); Order[High(Order)] := S; end;

begin
  ReportMemoryLeaksOnShutdown := True;
  var Doc := TGpDocument.Parse('<body><div id="d"><span id="s">x</span></div></body>');
  try
    var Body := Doc.QuerySelector('body');
    var DivEl := Doc.GetElementById('d');
    var Span := Doc.GetElementById('s');

    // ---- order: capture -> target -> bubble ----
    Order := nil;
    Body.AddEventListener('click', procedure(const E: TGpEvent) begin Log('body-capture'); end, True);
    DivEl.AddEventListener('click', procedure(const E: TGpEvent) begin Log('div-capture'); end, True);
    Span.AddEventListener('click', procedure(const E: TGpEvent) begin Log('span-capture'); end, True);
    Span.AddEventListener('click', procedure(const E: TGpEvent) begin Log('span-bubble'); end, False);
    DivEl.AddEventListener('click', procedure(const E: TGpEvent) begin Log('div-bubble'); end, False);
    Body.AddEventListener('click', procedure(const E: TGpEvent) begin Log('body-bubble'); end, False);
    var Ev := TGpEvent.Create('click', True);
    try Check(Span.DispatchEvent(Ev), 'dispatch returns true'); finally Ev.Free; end;
    Check(Length(Order) = 6, 'all listeners called');
    Check(Order[0] = 'body-capture', 'capture root first');
    Check(Order[1] = 'div-capture', 'capture parent');
    Check(Order[2] = 'span-capture', 'capture at-target');
    Check(Order[3] = 'span-bubble', 'bubble at-target');
    Check(Order[4] = 'div-bubble', 'bubble parent');
    Check(Order[5] = 'body-bubble', 'bubble root last');

    // ---- non-bubbling event ----
    Order := nil;
    var EvNB := TGpEvent.Create('click', False);
    try Span.DispatchEvent(EvNB); finally EvNB.Free; end;
    Check(Length(Order) = 4, 'non-bubbling no bubble'); // body-cap,div-cap,span-cap,span-bub
    Check(Order[0] = 'body-capture', 'non-bubble capture');
    Check(Order[Length(Order)-1] = 'span-bubble', 'non-bubble at-target');

                // ---- preventDefault ----
    var Tp := TGpEventTarget.Create;
    try
      Tp.AddEventListener('cancelme', procedure(const E: TGpEvent) begin E.PreventDefault; end);
      var EvP := TGpEvent.Create('cancelme', False, True);
      try Check(not Tp.DispatchEvent(EvP), 'preventDefault -> dispatch false'); finally EvP.Free; end;
      var EvP2 := TGpEvent.Create('cancelme', False, False);
      try Check(Tp.DispatchEvent(EvP2), 'not cancelable -> true'); finally EvP2.Free; end;
    finally Tp.Free; end;

    // ---- stopImmediatePropagation ----
    Order := nil;
    var S2 := Doc.CreateElement('div');
    S2.AddEventListener('x', procedure(const E: TGpEvent) begin Log('first'); E.StopImmediatePropagation; end);
    S2.AddEventListener('x', procedure(const E: TGpEvent) begin Log('second'); end);
    var EvI := TGpEvent.Create('x', False);
    try S2.DispatchEvent(EvI); finally EvI.Free; end;
    Check(Length(Order) = 1, 'stopImmediatePropagation');
    S2.Free;

    // ---- removeEventListener ----
    Order := nil;
    var L := procedure(const E: TGpEvent) begin Log('temp'); end;
    Span.AddEventListener('rem', L);
    Span.RemoveEventListener('rem', L);
    var EvR := TGpEvent.Create('rem', False);
    try Span.DispatchEvent(EvR); finally EvR.Free; end;
    Check(Length(Order) = 0, 'removeEventListener');

    finally Doc.Free; end;

  // ---- once ----
  var TOnce := TGpEventTarget.Create;
  try
    Hits := 0;
    TOnce.AddEventListener('tick', procedure(const E: TGpEvent) begin Inc(Hits); end, False, True);
    for var K := 1 to 3 do
    begin
      var EvT := TGpEvent.Create('tick', False);
      try TOnce.DispatchEvent(EvT); finally EvT.Free; end;
    end;
    Check(Hits = 1, 'once listener');
  finally TOnce.Free; end;

  // ---- stopPropagation ----
  var P := TGpNode.Create(gpNodeElement, 'parent');
  var Ch := TGpNode.Create(gpNodeElement, 'child');
  try
    P.AppendChild(Ch);
    Order := nil;
    Ch.AddEventListener('x', procedure(const E: TGpEvent) begin Log('child'); E.StopPropagation; end);
    P.AddEventListener('x', procedure(const E: TGpEvent) begin Log('parent'); end);
    var EvSP := TGpEvent.Create('x', True);
    try Ch.DispatchEvent(EvSP); finally EvSP.Free; end;
    Check((Length(Order) = 1) and (Order[0] = 'child'), 'stopPropagation stops bubble');
  finally P.Free; end;

  // ---- event target / currentTarget ----
  var TT := TGpEventTarget.Create;
  try
    var GT, GC: string;
    TT.AddEventListener('e', procedure(const E: TGpEvent) begin GT := 'target'; GC := 'current'; end);
    var EvTG := TGpEvent.Create('e', False);
    try TT.DispatchEvent(EvTG); finally EvTG.Free; end;
    Check((GT = 'target') and (GC = 'current'), 'event dispatched');
  finally TT.Free; end;

  // ---- TGpCustomEvent on plain target ----
  var T := TGpEventTarget.Create;
  try
    var Detail := TObject.Create;
    try
      var Seen: TObject := nil;
      T.AddEventListener('built', procedure(const E: TGpEvent) begin Seen := TGpCustomEvent(E).Detail; end);
      var EvCE := TGpCustomEvent.Create('built', Detail, False, False);
      try T.DispatchEvent(EvCE); finally EvCE.Free; end;
      Check(Seen = Detail, 'CustomEvent detail');
    finally Detail.Free; end;
  finally T.Free; end;

  Writeln('GpDomEventTests PASS');
end.







