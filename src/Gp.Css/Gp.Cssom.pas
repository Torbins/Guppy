{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Cssom;

// Gp.Cssom — CSSOM/view surface over the Gp.Css parser classes (PLAN
// W4): CSSRuleList live views, CSSPseudoElement, MediaQueryList(+Event)
// and the CSS namespace. The rule/sheet/declaration objects themselves
// are the Gp.Css parser classes (TGpCssRule/TGpCssStyleSheet/
// TGpCSSStyleDeclaration in Gp.Dom); see webidl/MAPPING.md "CSSOM and
// fonts (PLAN W4)" for the interface-by-interface mapping and limits.
// Reference (algorithms only, no linkage): firefox/dom/webidl CSS*.webidl.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Css, Gp.Dom, Gp.Events;

type
  // CSSRuleList (W4): a live, non-owning view over a TGpCssRuleList
  // (a sheet's rules or a grouping/style rule's nested rules). The
  // caller owns the view object; the rules are owned by their sheet.
  TGpCssomRuleList = class
  private
    FRules: TGpCssRuleList; // non-owning
    function GetLength: Integer;
  public
    constructor Create(const ARules: TGpCssRuleList);
    // Live view over ASheet's top-level rules (new object per call).
    class function WrapSheet(const ASheet: TGpCssStyleSheet): TGpCssomRuleList; static;
    // Live view over ARule's nested rules (style/at grouping rules).
    class function WrapRule(const ARule: TGpCssRule): TGpCssomRuleList; static;
    property Length: Integer read GetLength;
    function Item(AIndex: Integer): TGpCssRule; // nil out of range
    property Items[AIndex: Integer]: TGpCssRule read Item; default;
  end;

  // CSSPseudoElement (W4): an element's named pseudo-element handle
  // (from Element.pseudo() in the spec; there is no Delphi Element
  // method because Gp.Dom cannot reference this unit — use
  // TGpCssom.PseudoElement). Type/Element are non-owning.
  TGpCSSPseudoElement = class
  private
    FElement: TGpElement; // non-owning
    FPseudoType: string;  // e.g. '::before' (normalized by the factory)
  public
    constructor Create(const AElement: TGpElement; const AType: string);
    property PseudoType: string read FPseudoType; // CSSPseudoElement.type
    property Element: TGpElement read FElement;
  end;

  // MediaQueryListEventInit dictionary (W4).
  TGpMediaQueryListEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    Media: string;
    Matches: Boolean;
    class function Default: TGpMediaQueryListEventInit; static;
  end;

  // MediaQueryListEvent (W4).
  TGpMediaQueryListEvent = class(TGpEvent)
  private
    FMedia: string;
    FMatches: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpMediaQueryListEventInit); overload;
    constructor Create(const AType, AMedia: string; AMatches: Boolean); overload;
    property Media: string read FMedia;
    property Matches: Boolean read FMatches;
  end;

  // MediaQueryList (W4), named TGpCssMediaQueryList to avoid clashing
  // with the TGpMediaQueryList snapshot record in Gp.Css (MatchMedia).
  // Matches are evaluated against a TGpMediaContext at creation and on
  // UpdateMatches (which dispatches a 'change' MediaQueryListEvent when
  // the result flips); there is no live viewport source yet (52).
  TGpCssMediaQueryList = class(TGpEventTarget)
  private
    FMedia: string;
    FMatches: Boolean;
    FOnChange: TGpEventHandler;
    procedure SetOnChange(const AValue: TGpEventHandler);
  public
    constructor Create(const AMedia: string; const AContext: TGpMediaContext); reintroduce; overload;
    constructor Create(const AMedia: string; AMatches: Boolean); reintroduce; overload;
    property Media: string read FMedia;
    property Matches: Boolean read FMatches;
    property OnChange: TGpEventHandler read FOnChange write SetOnChange;
    procedure AddListener(const AListener: TGpEventListener);
    procedure RemoveListener(const AListener: TGpEventListener);
    // Re-evaluate against a new context; dispatches 'change' on a flip
    // and returns the new Matches value.
    function UpdateMatches(const AContext: TGpMediaContext): Boolean;
  end;

  // The CSS namespace (W4): supports/escape/registerProperty are real;
  // `highlights` is nil until W13 and the Typed OM numeric factories
  // return caller-owned TGpCSSUnitValue objects (W5, 64.h; all return
  // TObject so the interface stays free of the Gp.CssTypedOM cycle).
  // A class (not a record) because records cannot overload methods.
  TGpCssGlobal = class(TObject) // CSS namespace; TGpCSS would clash with TGpCss
  public
    class function Supports(const ACondition: string): Boolean; static;
    class function SupportsPropertyValue(const AProperty, AValue: string): Boolean; static;
    class function Escape(const AIdent: string): string; static;
    class function RegisterProperty(const ADefinition: TGpPropertyDefinition): Boolean; static;
    class function Highlights: TObject; static;
    // Typed OM numeric factories (W5): caller-owned TGpCSSUnitValue.
    class function Number(const AValue: Double): TObject; static;
    class function Percent(const AValue: Double): TObject; static;
    class function Cap(const AValue: Double): TObject; static;
    class function Ch(const AValue: Double): TObject; static;
    class function Em(const AValue: Double): TObject; static;
    class function Ex(const AValue: Double): TObject; static;
    class function Ic(const AValue: Double): TObject; static;
    class function Lh(const AValue: Double): TObject; static;
    class function Rcap(const AValue: Double): TObject; static;
    class function Rch(const AValue: Double): TObject; static;
    class function Rem(const AValue: Double): TObject; static;
    class function Rex(const AValue: Double): TObject; static;
    class function Ric(const AValue: Double): TObject; static;
    class function Rlh(const AValue: Double): TObject; static;
    class function Vw(const AValue: Double): TObject; static;
    class function Vh(const AValue: Double): TObject; static;
    class function Vi(const AValue: Double): TObject; static;
    class function Vb(const AValue: Double): TObject; static;
    class function Vmin(const AValue: Double): TObject; static;
    class function Vmax(const AValue: Double): TObject; static;
    class function Svw(const AValue: Double): TObject; static;
    class function Svh(const AValue: Double): TObject; static;
    class function Svi(const AValue: Double): TObject; static;
    class function Svb(const AValue: Double): TObject; static;
    class function Svmin(const AValue: Double): TObject; static;
    class function Svmax(const AValue: Double): TObject; static;
    class function Lvw(const AValue: Double): TObject; static;
    class function Lvh(const AValue: Double): TObject; static;
    class function Lvi(const AValue: Double): TObject; static;
    class function Lvb(const AValue: Double): TObject; static;
    class function Lvmin(const AValue: Double): TObject; static;
    class function Lvmax(const AValue: Double): TObject; static;
    class function Dvw(const AValue: Double): TObject; static;
    class function Dvh(const AValue: Double): TObject; static;
    class function Dvi(const AValue: Double): TObject; static;
    class function Dvb(const AValue: Double): TObject; static;
    class function Dvmin(const AValue: Double): TObject; static;
    class function Dvmax(const AValue: Double): TObject; static;
    class function Cqw(const AValue: Double): TObject; static;
    class function Cqh(const AValue: Double): TObject; static;
    class function Cqi(const AValue: Double): TObject; static;
    class function Cqb(const AValue: Double): TObject; static;
    class function Cqmin(const AValue: Double): TObject; static;
    class function Cqmax(const AValue: Double): TObject; static;
    class function Cm(const AValue: Double): TObject; static;
    class function Mm(const AValue: Double): TObject; static;
    class function Q(const AValue: Double): TObject; static;
    class function &In(const AValue: Double): TObject; static;
    class function Pt(const AValue: Double): TObject; static;
    class function Pc(const AValue: Double): TObject; static;
    class function Px(const AValue: Double): TObject; static;
    class function Deg(const AValue: Double): TObject; static;
    class function Grad(const AValue: Double): TObject; static;
    class function Rad(const AValue: Double): TObject; static;
    class function Turn(const AValue: Double): TObject; static;
    class function S(const AValue: Double): TObject; static;
    class function Ms(const AValue: Double): TObject; static;
    class function Hz(const AValue: Double): TObject; static;
    class function KHz(const AValue: Double): TObject; static;
    class function Dpi(const AValue: Double): TObject; static;
    class function Dpcm(const AValue: Double): TObject; static;
    class function Dppx(const AValue: Double): TObject; static;
    class function Fr(const AValue: Double): TObject; static;
  end;

  // W4 conversion helpers (the Gp.Dom/Gp.Css classes cannot reference
  // this unit, so the CSSOM-shaped accessors live here).
  TGpCssom = record
  public
    // Live CSSRuleList view over a sheet's rules (caller owns the view).
    class function SheetRules(const ASheet: TGpCssStyleSheet): TGpCssomRuleList; static;
    // Live CSSRuleList view over a grouping rule's nested rules.
    class function RuleRules(const ARule: TGpCssRule): TGpCssomRuleList; static;
    // Element.pseudo(AType) equivalent: '::before' | ':before' | 'before'
    // all normalize to the same handle type string as given (trimmed,
    // lowercased, leading ':' preserved as passed after normalization
    // to '::name' form when a bare name is given). Caller owns it;
    // AElement is non-owning.
    class function PseudoElement(const AElement: TGpElement; const AType: string): TGpCSSPseudoElement; static;
    // Document.fonts as the typed font set (document-owned, W4).
    class function DocumentFonts(const ADocument: TGpDocument): TGpCssFontFaceSet; static;
  end;

implementation

uses
  Gp.CssTypedOM; // TGpCSSUnitValue for the CSS namespace factories
                 // (implementation-only: Gp.CssTypedOM uses this unit)

// TGpCssomRuleList

constructor TGpCssomRuleList.Create(const ARules: TGpCssRuleList);
begin
  inherited Create;
  FRules := ARules;
end;

class function TGpCssomRuleList.WrapSheet(const ASheet: TGpCssStyleSheet): TGpCssomRuleList;
begin
  if ASheet = nil then
    Result := TGpCssomRuleList.Create(nil)
  else
    Result := TGpCssomRuleList.Create(ASheet.Rules);
end;

class function TGpCssomRuleList.WrapRule(const ARule: TGpCssRule): TGpCssomRuleList;
begin
  Result := TGpCssomRuleList.Create(nil);
  if ARule = nil then
    Exit;
  if ARule.Kind = gpCssRuleStyle then
    Result.FRules := TGpCssStyleRule(ARule).NestedRules
  else
    Result.FRules := TGpCssAtRule(ARule).NestedRules;
end;

function TGpCssomRuleList.GetLength: Integer;
begin
  if FRules = nil then
    Result := 0
  else
    Result := FRules.Count;
end;

function TGpCssomRuleList.Item(AIndex: Integer): TGpCssRule;
begin
  if (FRules <> nil) and (AIndex >= 0) and (AIndex < FRules.Count) then
    Result := FRules[AIndex]
  else
    Result := nil;
end;

// TGpCSSPseudoElement

constructor TGpCSSPseudoElement.Create(const AElement: TGpElement; const AType: string);
begin
  inherited Create;
  FElement := AElement;
  FPseudoType := AType;
end;

// TGpMediaQueryListEventInit / TGpMediaQueryListEvent

class function TGpMediaQueryListEventInit.Default: TGpMediaQueryListEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.Media := '';
  Result.Matches := False;
end;

constructor TGpMediaQueryListEvent.Create(const AType: string;
  const AInit: TGpMediaQueryListEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FMedia := AInit.Media;
  FMatches := AInit.Matches;
end;

constructor TGpMediaQueryListEvent.Create(const AType, AMedia: string; AMatches: Boolean);
var
  Init: TGpMediaQueryListEventInit;
begin
  Init := TGpMediaQueryListEventInit.Default;
  Init.Media := AMedia;
  Init.Matches := AMatches;
  Create(AType, Init);
end;

// TGpCssMediaQueryList

constructor TGpCssMediaQueryList.Create(const AMedia: string; const AContext: TGpMediaContext);
begin
  inherited Create;
  FMedia := AMedia;
  FMatches := TGpCss.MatchMedia(AMedia, AContext).Matches;
end;

constructor TGpCssMediaQueryList.Create(const AMedia: string; AMatches: Boolean);
begin
  inherited Create;
  FMedia := AMedia;
  FMatches := AMatches;
end;

procedure TGpCssMediaQueryList.SetOnChange(const AValue: TGpEventHandler);
begin
  FOnChange := AValue;
  SetEventHandler('change', AValue);
end;

procedure TGpCssMediaQueryList.AddListener(const AListener: TGpEventListener);
begin
  if Assigned(AListener) then
    AddEventListener('change', AListener);
end;

procedure TGpCssMediaQueryList.RemoveListener(const AListener: TGpEventListener);
begin
  if Assigned(AListener) then
    RemoveEventListener('change', AListener);
end;

function TGpCssMediaQueryList.UpdateMatches(const AContext: TGpMediaContext): Boolean;
var
  NewMatches: Boolean;
  Ev: TGpMediaQueryListEvent;
begin
  NewMatches := TGpCss.MatchMedia(FMedia, AContext).Matches;
  Result := NewMatches;
  if NewMatches = FMatches then
    Exit;
  FMatches := NewMatches;
  Ev := TGpMediaQueryListEvent.Create('change', FMedia, FMatches);
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

// TGpCssGlobal namespace

class function TGpCssGlobal.Supports(const ACondition: string): Boolean;
begin
  Result := TGpCss.Supports(ACondition);
end;

class function TGpCssGlobal.SupportsPropertyValue(const AProperty, AValue: string): Boolean;
begin
  Result := TGpCss.SupportsPropertyValue(AProperty, AValue);
end;

class function TGpCssGlobal.Escape(const AIdent: string): string;
var
  I, Code: Integer;
  C: Char;

  procedure AppendEscapedCode(const ACode: Integer);
  begin
    Result := Result + '\' + LowerCase(IntToHex(ACode, 0)) + ' ';
  end;

begin
  Result := '';
  for I := 1 to Length(AIdent) do
  begin
    C := AIdent[I];
    Code := Ord(C);
    if Code = 0 then
      Result := Result + #$FFFD
    else if ((Code >= 1) and (Code <= 31)) or (Code = 127) then
      AppendEscapedCode(Code)
    else if (I = 1) and (C >= '0') and (C <= '9') then
      AppendEscapedCode(Code)
    else if (I = 2) and (C >= '0') and (C <= '9') and (Length(AIdent) >= 1) and (AIdent[1] = '-') then
      AppendEscapedCode(Code)
    else if (I = 1) and (C = '-') and (Length(AIdent) = 1) then
      Result := Result + '\-'
    else if (Code >= 128) or (C = '-') or (C = '_') or
      ((C >= '0') and (C <= '9')) or ((C >= 'a') and (C <= 'z')) or
      ((C >= 'A') and (C <= 'Z')) then
      Result := Result + C
    else
      Result := Result + '\' + C;
  end;
end;

class function TGpCssGlobal.RegisterProperty(const ADefinition: TGpPropertyDefinition): Boolean;
begin
  Result := TGpCss.TryRegisterProperty(ADefinition);
end;

class function TGpCssGlobal.Highlights: TObject;
begin
  Result := nil; // W13 owns HighlightRegistry
end;

// Typed OM numeric factories (W5, 64.h): each returns a caller-owned
// TGpCSSUnitValue with the factory's CSS unit ('' for number, '%' for
// percent). Gp.CssTypedOM cannot be in the interface uses (it uses
// this unit), so the dependency is implementation-only, like
// Gp.Dom's implementation uses of Gp.CssTypedOM.
function MakeUnitValue(const AValue: Double; const AUnit: string): TObject;
begin
  Result := TGpCSSUnitValue.Create(AValue, AUnit);
end;

class function TGpCssGlobal.Number(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, '');
end;

class function TGpCssGlobal.Percent(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, '%');
end;

class function TGpCssGlobal.Cap(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cap');
end;

class function TGpCssGlobal.Ch(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'ch');
end;

class function TGpCssGlobal.Em(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'em');
end;

class function TGpCssGlobal.Ex(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'ex');
end;

class function TGpCssGlobal.Ic(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'ic');
end;

class function TGpCssGlobal.Lh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lh');
end;

class function TGpCssGlobal.Rcap(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rcap');
end;

class function TGpCssGlobal.Rch(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rch');
end;

class function TGpCssGlobal.Rem(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rem');
end;

class function TGpCssGlobal.Rex(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rex');
end;

class function TGpCssGlobal.Ric(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'ric');
end;

class function TGpCssGlobal.Rlh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rlh');
end;

class function TGpCssGlobal.Vw(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vw');
end;

class function TGpCssGlobal.Vh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vh');
end;

class function TGpCssGlobal.Vi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vi');
end;

class function TGpCssGlobal.Vb(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vb');
end;

class function TGpCssGlobal.Vmin(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vmin');
end;

class function TGpCssGlobal.Vmax(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'vmax');
end;

class function TGpCssGlobal.Svw(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svw');
end;

class function TGpCssGlobal.Svh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svh');
end;

class function TGpCssGlobal.Svi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svi');
end;

class function TGpCssGlobal.Svb(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svb');
end;

class function TGpCssGlobal.Svmin(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svmin');
end;

class function TGpCssGlobal.Svmax(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'svmax');
end;

class function TGpCssGlobal.Lvw(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvw');
end;

class function TGpCssGlobal.Lvh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvh');
end;

class function TGpCssGlobal.Lvi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvi');
end;

class function TGpCssGlobal.Lvb(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvb');
end;

class function TGpCssGlobal.Lvmin(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvmin');
end;

class function TGpCssGlobal.Lvmax(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'lvmax');
end;

class function TGpCssGlobal.Dvw(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvw');
end;

class function TGpCssGlobal.Dvh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvh');
end;

class function TGpCssGlobal.Dvi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvi');
end;

class function TGpCssGlobal.Dvb(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvb');
end;

class function TGpCssGlobal.Dvmin(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvmin');
end;

class function TGpCssGlobal.Dvmax(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dvmax');
end;

class function TGpCssGlobal.Cqw(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqw');
end;

class function TGpCssGlobal.Cqh(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqh');
end;

class function TGpCssGlobal.Cqi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqi');
end;

class function TGpCssGlobal.Cqb(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqb');
end;

class function TGpCssGlobal.Cqmin(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqmin');
end;

class function TGpCssGlobal.Cqmax(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cqmax');
end;

class function TGpCssGlobal.Cm(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'cm');
end;

class function TGpCssGlobal.Mm(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'mm');
end;

class function TGpCssGlobal.Q(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'q');
end;

class function TGpCssGlobal.&In(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'in');
end;

class function TGpCssGlobal.Pt(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'pt');
end;

class function TGpCssGlobal.Pc(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'pc');
end;

class function TGpCssGlobal.Px(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'px');
end;

class function TGpCssGlobal.Deg(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'deg');
end;

class function TGpCssGlobal.Grad(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'grad');
end;

class function TGpCssGlobal.Rad(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'rad');
end;

class function TGpCssGlobal.Turn(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'turn');
end;

class function TGpCssGlobal.S(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 's');
end;

class function TGpCssGlobal.Ms(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'ms');
end;

class function TGpCssGlobal.Hz(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'hz');
end;

class function TGpCssGlobal.KHz(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'khz');
end;

class function TGpCssGlobal.Dpi(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dpi');
end;

class function TGpCssGlobal.Dpcm(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dpcm');
end;

class function TGpCssGlobal.Dppx(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'dppx');
end;

class function TGpCssGlobal.Fr(const AValue: Double): TObject;
begin
  Result := MakeUnitValue(AValue, 'fr');
end;


// TGpCssom helpers

class function TGpCssom.SheetRules(const ASheet: TGpCssStyleSheet): TGpCssomRuleList;
begin
  Result := TGpCssomRuleList.WrapSheet(ASheet);
end;

class function TGpCssom.RuleRules(const ARule: TGpCssRule): TGpCssomRuleList;
begin
  Result := TGpCssomRuleList.WrapRule(ARule);
end;

class function TGpCssom.PseudoElement(const AElement: TGpElement;
  const AType: string): TGpCSSPseudoElement;
var
  T: string;
begin
  T := LowerCase(Trim(AType));
  if T <> '' then
  begin
    if T[1] <> ':' then
      T := '::' + T
    else if (Length(T) >= 2) and (T[2] <> ':') then
      T := ':' + T;
  end;
  Result := TGpCSSPseudoElement.Create(AElement, T);
end;

class function TGpCssom.DocumentFonts(const ADocument: TGpDocument): TGpCssFontFaceSet;
begin
  if ADocument = nil then
    Result := nil
  else
    Result := TGpCssFontFaceSet(ADocument.Fonts);
end;

end.
