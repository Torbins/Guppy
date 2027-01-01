{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Css;

// Gp.Css РІР‚вЂќ Delphi-native CSS syntax + minimal CSSOM + selector matching.
// Reference (algorithms only, no linkage): firefox/layout/style, firefox/servo.
// CSS Syntax Level 3 tokenization/parsing; Selectors Level 4 subset matching.
// getComputedStyle here is a *staging* cascade subset, not full CSS computed
// values: no inheritance, no initial/unset/inherit, no var(),
// no property normalization, no at-rule context matching.
// Origins (32.a): UA/user/author sheets via TGpCssStyleSheet.Origin with
// !important reversal; `revert` rolls back to the previous origin (32.b);
// `all` expands to the supported-property list (32.c, minus
// direction/unicode-bidi and custom properties).
// @layer ordering (CSS Cascade 5) is staged: ordered named/anonymous/nested
// layers + statement ordering + `revert-layer` (layers are per-origin).
// Unsupported = not supported; invalid selectors never match (no exception).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, Gp.Dom, Gp.Events,
  Gp.Base, Gp.Task; // TGpEventTarget/TGpEvent (CSSOM events, W4), TGpPromise (replace/load)

type
  TGpCssTokenKind = (gpCssEof, gpCssIdent, gpCssFunction, gpCssAtKeyword, gpCssHash,        // Value = name; Flag = 'id' or 'unrestricted'
    gpCssString, gpCssBadString, gpCssUrl, gpCssBadUrl, gpCssNumber,      // Number set; Repr = source representation
    gpCssPercentage,  // Number set; Repr = source representation
    gpCssDimension,   // Number set; UnitName set; Repr = source representation
    gpCssWhitespace, gpCssCdo, gpCssCdc, gpCssColon, gpCssSemicolon, gpCssComma, gpCssOpenSquare, gpCssCloseSquare, gpCssOpenParen, gpCssCloseParen, gpCssOpenBrace, gpCssCloseBrace, gpCssDelim, gpCssUnicodeRange);

  TGpCssToken = record
    Kind: TGpCssTokenKind;
    Value: string;
    Number: Double;
    UnitName: string;
    Repr: string;
    Flag: string;
    RangeStart: Integer; // unicode-range tokens only (30.a)
    RangeEnd: Integer;
    StartPos: Integer;  // 1-based inclusive in preprocessed source
    EndPos: Integer;    // 1-based exclusive
  end;

  TGpCssTokenList = TArray<TGpCssToken>;

  // CSS Syntax Level 3 tokenizer. Input is preprocessed (CR/CRLF/FF -> LF, NUL -> U+FFFD).
  TGpCssTokenizer = class
  private
    FSrc: string;
    FPos: Integer; // next char, 1-based
  public
    constructor Create(const ASource: string);
    function Next: TGpCssToken;
    function TokenizeAll: TGpCssTokenList;
    property Source: string read FSrc;
  end;

  TGpCssDeclaration = record
    Name: string;      // original casing; matching lowercases non-custom names
    Value: string;     // serialized token value, trimmed
    Important: Boolean;
  end;

  TGpCssDeclarationList = TArray<TGpCssDeclaration>;

  TGpCssRuleKind = (gpCssRuleStyle, gpCssRuleAt);

  TGpCssStyleSheet = class; // fwd (CSSOM parent links, W4)

  TGpCssNamespace = record
    Prefix: string; // '' = default namespace
    Url: string;
  end;

  TGpCssRule = class
  private
    FKind: TGpCssRuleKind;
    FParentRule: TGpCssRule; // non-owning (W4 CSSOM); nil at top level
    FParentSheet: TGpCssStyleSheet; // non-owning (W4 CSSOM)
    // Resolved imports keep their own bindings when rules move to the parent sheet.
    FImported: Boolean;
    FImportNamespaces: TArray<TGpCssNamespace>;
    FImportBaseUrl: string;
    function SelectorNamespaces: TArray<TGpCssNamespace>;
    function GetCssText: string;
    procedure SetCssText(const AValue: string);
  protected
    // CSSRule.type constant for this rule (W4); 0 = no legacy constant.
    function CssomTypeWord: Word; virtual;
    // Copy a freshly parsed rule's payload into Self (same class only);
    // backs the CssText setter.
    procedure CopyFromParsed(const AParsed: TGpCssRule); virtual;
  public
    constructor Create(const AKind: TGpCssRuleKind);
    property Kind: TGpCssRuleKind read FKind;
    property ImportBaseUrl: string read FImportBaseUrl;
    // CSSOM (W4): CSSRule.type / cssText / parentRule / parentStyleSheet.
    // The cssText setter accepts a same-kind replacement only (staged:
    // a rule cannot change its class in place).
    property RuleType: Word read CssomTypeWord;
    property CssText: string read GetCssText write SetCssText;
    property ParentRule: TGpCssRule read FParentRule;
    property ParentStyleSheet: TGpCssStyleSheet read FParentSheet;
    procedure SetParentRule(const AParent: TGpCssRule); // internal, non-owning
    procedure SetParentSheet(const ASheet: TGpCssStyleSheet); // internal, non-owning
  end;

  TGpCssRuleList = TObjectList<TGpCssRule>;

  TGpCssSpecificity = record
    A, B, C: Integer; // id; class+attr+pseudo-class; type+pseudo-element
    class operator Equal(const L, R: TGpCssSpecificity): Boolean;
    class operator NotEqual(const L, R: TGpCssSpecificity): Boolean;
    class operator LessThan(const L, R: TGpCssSpecificity): Boolean;
    class operator LessThanOrEqual(const L, R: TGpCssSpecificity): Boolean;
    class operator GreaterThan(const L, R: TGpCssSpecificity): Boolean;
    class operator GreaterThanOrEqual(const L, R: TGpCssSpecificity): Boolean;
    class function Create(const AA, AB, AC: Integer): TGpCssSpecificity; static;
    function Compare(const Other: TGpCssSpecificity): Integer;
  end;

  TGpCssCombinator = (
    gpCssCombNone,             // first compound in complex selector
    gpCssCombDescendant,       // A B
    gpCssCombChild,            // A > B
    gpCssCombNextSibling,      // A + B
    gpCssCombSubsequentSibling // A ~ B
  );

  TGpCssSimpleSelectorKind = (
    gpCssSimpleUniversal,    // *
    gpCssSimpleType,         // tag
    gpCssSimpleId,           // #id
    gpCssSimpleClass,        // .class
    gpCssSimpleAttr,         // [attr...]
    gpCssSimplePseudoClass,  // :name(...)
    gpCssSimplePseudoElement // ::name / legacy :before etc.
  );

  TGpCssAttrOp = (
    gpCssAttrExists,
    gpCssAttrEquals,       // =
    gpCssAttrIncludes,     // ~=
    gpCssAttrDashMatch,    // |=
    gpCssAttrPrefix,       // ^=
    gpCssAttrSuffix,       // $=
    gpCssAttrSubstring     // *=
  );

  TGpCssNamespaceConstraint = record
    Restricted: Boolean;
    URI: string;
  end;

  TGpCssSimpleSelector = record
    Kind: TGpCssSimpleSelectorKind;
    Name: string;             // type/id/class name, pseudo name, pseudo-element name
    AttrOp: TGpCssAttrOp;
    AttrName: string;
    AttrValue: string;
    AttrCaseInsensitive: Boolean; // [attr=value i]
    Namespace: TGpCssNamespaceConstraint; // type, universal, or attribute name
    NthA, NthB: Integer;      // :nth-*(An+B)
    NthOf: string;            // :nth-child(An+B of S) selector list (31.c); '' = no `of S`
    Arg: string;              // raw argument for :not/:is/:where/:has etc.
  end;

  TGpCssCompoundSelector = record
    Combinator: TGpCssCombinator; // relation to previous compound
    Simples: TArray<TGpCssSimpleSelector>;
    ImplicitNamespace: TGpCssNamespaceConstraint;
  end;

  TGpCssComplexSelector = record
    Compounds: TArray<TGpCssCompoundSelector>;
    RawText: string;
    Namespaces: TArray<TGpCssNamespace>;
  end;

  TGpCssSelectorList = TArray<TGpCssComplexSelector>;

  // Per-element match snapshot for selector invalidation (31.d).
  // Elements/Matched are parallel arrays (pre-order subtree snapshot).
  TGpCssInvalidationSnapshot = record
    Elements: TArray<TGpElement>;
    Matched: TArray<Boolean>;
  end;

  TGpCssStyleRule = class(TGpCssRule)
  private
    FSelectorText: string;
    FSelectors: TGpCssSelectorList;
    FDeclarations: TGpCssDeclarationList;
    FInvalidSelector: Boolean;
    FNestedRules: TGpCssRuleList; // nested style/at rules from CSS Nesting (30.c), owned
    FStyleDecl: TGpCSSStyleDeclaration; // lazily created, owned by the rule (29.d)
    FStyleMap: TObject; // lazily created, owned TGpStylePropertyMap (W5, 64.h)
    FStyleMapValues: TArray<TObject>; // owned TGpCSSStyleValue objects parsed into FStyleMap (borrowed by the map)
    procedure UpdateSelectors;
    procedure FreeStyleMapValues;
    function GetStyle: TGpCSSStyleDeclaration;
    procedure SetSelectorText(const AValue: string);
    function GetKeyText: string;
    procedure SetKeyText(const AValue: string);
    function GetStyleMap: TObject;
  protected
    function CssomTypeWord: Word; override;
    procedure CopyFromParsed(const AParsed: TGpCssRule); override;
  public
    constructor Create(const ASelectorText: string; const ADeclarations: TGpCssDeclarationList);
    destructor Destroy; override;
    property SelectorText: string read FSelectorText write SetSelectorText;
    property Selectors: TGpCssSelectorList read FSelectors;
    property Declarations: TGpCssDeclarationList read FDeclarations;
    property InvalidSelector: Boolean read FInvalidSelector;
    // Nested rules inside this rule's block (CSS Nesting, 30.c).
    property NestedRules: TGpCssRuleList read FNestedRules;
    // CSSOM style object bound to this rule's declarations (29.c/d).
    property Style: TGpCSSStyleDeclaration read GetStyle;
    // CSSOM grouping surface (W4): nested rules are the cssRules of a
    // style rule (CSS Nesting); insert/delete operate on NestedRules.
    property CssRules: TGpCssRuleList read FNestedRules;
    function InsertRule(const ARuleText: string; AIndex: Integer = -1): Integer;
    procedure DeleteRule(AIndex: Integer);
    // CSSKeyframeRule.keyText (W4): keyframe blocks are style rules
    // whose selector text is the key text (from / 50% / to).
    property KeyText: string read GetKeyText write SetKeyText;
    // CSSStyleRule.styleMap (W5): rule-owned TGpStylePropertyMap
    // populated from Declarations on first read; mutations through it
    // do not write back to Declarations (staged).
    property StyleMap: TObject read GetStyleMap;
  end;

  // CSSStyleDeclaration bound to a style rule's declaration list (29.d):
  // reads/writes go through TGpCssStyleRule.Declarations.
  TGpCssRuleStyleDeclaration = class(TGpCSSStyleDeclaration)
  private
    FRule: TGpCssStyleRule; // non-owning
  protected
    function ReadText: string; override;
    procedure WriteText(const AText: string); override;
    function GetParentRule: TObject; override; // W4: CSSStyleDeclaration.parentRule
  public
    constructor Create(ARule: TGpCssStyleRule);
  end;

  TGpCssAtRule = class; // fwd (at-rule-bound style declaration, W4)

  // CSSStyleDeclaration bound to an at-rule's descriptor declaration
  // list (@font-face/@page/@property/... blocks; W4): reads/writes go
  // through TGpCssAtRule.Declarations.
  TGpCssAtRuleStyleDeclaration = class(TGpCSSStyleDeclaration)
  private
    FRule: TGpCssAtRule; // non-owning
  protected
    function ReadText: string; override;
    procedure WriteText(const AText: string); override;
    function GetParentRule: TObject; override; // W4
  public
    constructor Create(ARule: TGpCssAtRule);
  end;

  TGpMediaList = class; // fwd (W4 CSSOM)

  // One @container condition (W4 CSSOM): name + query text.
  TGpCssContainerCondition = record
    Name: string;
    Query: string;
  end;

  TGpCssAtRule = class(TGpCssRule)
  private
    FName: string;       // lowercased keyword after '@'
    FPrelude: string;    // serialized prelude, trimmed
    FRawBlock: string;   // serialized inner block
    FHasBlock: Boolean;
    FDeclarations: TGpCssDeclarationList; // best-effort declaration list of block
    FNestedRules: TGpCssRuleList;         // best-effort nested rule list of block
    FLinkedSheet: TGpCssStyleSheet;       // non-owning (@import target, W4)
    FNamespace: TGpCssNamespace;
    FValidNamespacePrelude: Boolean;
    FStyleDecl: TGpCssAtRuleStyleDeclaration; // lazily created, owned (W4)
    FMediaList: TGpMediaList;             // lazily created, owned (W4)
    FQueryList: TGpMediaList;             // lazily created, owned (W4)
    procedure SetPreludeTokens(const ATokens: TGpCssTokenList);
    function GetStyle: TGpCSSStyleDeclaration;
    function GetMedia: TGpMediaList;
    function GetQuery: TGpMediaList;
    function GetCssomName: string;
    function GetHref: string;
    function GetLayerName: string;
    function GetSupportsText: string;
    function GetConditionText: string;
    procedure SetConditionText(const AValue: string);
    function GetSelectorText: string;
    procedure SetSelectorText(const AValue: string);
    function GetFontFamily: string;
    procedure SetFontFamily(const AValue: string);
    function GetValueText: string;
    procedure SetValueText(const AValue: string);
    function GetBasePalette: string;
    function GetOverrideColors: string;
    function GetContainerName: string;
    function GetContainerQuery: string;
    function GetNamespaceURI: string;
    function GetPrefix: string;
    function GetSyntax: string;
    function GetInherits: Boolean;
    function GetInitialValue: string;
    function GetNavigation: string;
    function GetLength: Integer;
    function GetConditions: TArray<TGpCssContainerCondition>;
    function GetNameList: TArray<string>;
    function GetScopeStart: string;
    function GetScopeEnd: string;
    function GetTypes: TArray<string>;
  protected
    function CssomTypeWord: Word; override;
    procedure CopyFromParsed(const AParsed: TGpCssRule); override;
  public
    constructor Create(const AName, APrelude: string);
    destructor Destroy; override;
    property Name: string read FName;
    property Prelude: string read FPrelude;
    property RawBlock: string read FRawBlock;
    property HasBlock: Boolean read FHasBlock;
    property Declarations: TGpCssDeclarationList read FDeclarations;
    property NestedRules: TGpCssRuleList read FNestedRules;
    // Descriptor lookup for @font-face/@property/@page blocks (30.b):
    // case-insensitive name match over Declarations, '' when absent.
    function DescriptorValue(const AName: string): string;
    // @keyframes animation name (first prelude ident/string), else ''.
    function AnimationName: string;
    // @property registered name (prelude custom-property name), else ''.
    function PropertyRuleName: string;
    // ---- CSSOM surface (W4) ----
    // The WebIDL `name` of the specific rule type this at-rule stands
    // for (layer name, keyframes name, @property name, ...); `Name`
    // above stays the at-keyword for every at-rule.
    property CssomName: string read GetCssomName;
    // CSSGroupingRule: cssRules + insertRule/deleteRule over NestedRules.
    property CssRules: TGpCssRuleList read FNestedRules;
    function InsertRule(const ARuleText: string; AIndex: Integer = -1): Integer;
    procedure DeleteRule(AIndex: Integer); overload;
    // CSSConditionRule.conditionText (media/supports/container prelude).
    property ConditionText: string read GetConditionText write SetConditionText;
    // CSSMediaRule.media / CSSImportRule.media: live MediaList over the
    // rule's media text (see TGpMediaList binding rules).
    property Media: TGpMediaList read GetMedia;
    // CSSImportRule.href/layerName/supportsText/styleSheet (W4).
    property Href: string read GetHref;
    property LayerName: string read GetLayerName;
    property SupportsText: string read GetSupportsText;
    property StyleSheet: TGpCssStyleSheet read FLinkedSheet;
    procedure SetLinkedSheet(const ASheet: TGpCssStyleSheet); // internal, non-owning
    // CSSKeyframesRule (W4): length/item/appendRule/deleteRule/findRule
    // over the keyframe blocks (nested style rules).
    property Length: Integer read GetLength;
    function Item(AIndex: Integer): TGpCssRule;
    procedure AppendRule(const ARuleText: string);
    procedure DeleteRule(const ASelect: string); overload;
    function FindRule(const ASelect: string): TGpCssRule;
    // Descriptor-block rules (font-face/page/margin/property/...):
    // bound style declaration over Declarations + descriptor reads.
    property Style: TGpCSSStyleDeclaration read GetStyle;
    // CSSPageRule.selectorText (the @page prelude).
    property SelectorText: string read GetSelectorText write SetSelectorText;
    // CSSFontFeatureValuesRule.fontFamily/valueText (prelude / raw block).
    property FontFamily: string read GetFontFamily write SetFontFamily;
    property ValueText: string read GetValueText write SetValueText;
    // CSSFontPaletteValuesRule descriptors.
    property BasePalette: string read GetBasePalette;
    property OverrideColors: string read GetOverrideColors;
    // CSSContainerRule (single-condition staged): name/query split of
    // the prelude; Conditions returns that one condition (or none).
    property ContainerName: string read GetContainerName;
    property ContainerQuery: string read GetContainerQuery;
    property Conditions: TArray<TGpCssContainerCondition> read GetConditions;
    // CSSNamespaceRule: @namespace prelude split into prefix + URI.
    property NamespaceURI: string read GetNamespaceURI;
    property Prefix: string read GetPrefix;
    // CSSPropertyRule descriptors (syntax unquoted, inherits, initial).
    property Syntax: string read GetSyntax;
    property Inherits: Boolean read GetInherits;
    property InitialValue: string read GetInitialValue;
    // CSSCustomMediaRule.query: MediaList over the prelude after the name.
    property Query: TGpMediaList read GetQuery;
    // CSSLayerStatementRule.nameList / CSSScopeRule.start/end.
    property NameList: TArray<string> read GetNameList;
    property Start: string read GetScopeStart;
    property &End: string read GetScopeEnd;
    // CSSViewTransitionRule descriptors.
    property Navigation: string read GetNavigation;
    property Types: TArray<string> read GetTypes;
  end;

  // Loads an @import target (already resolved absolute) as CSS text (30.b).
  TGpCssImportResult = record
    Ok: Boolean;
    Text: string;
  end;

  TGpCssImportLoadFunc = reference to function(const AUrl: string): TGpCssImportResult;

  // Cascade origin (32.a). Normal declarations sort UA < user < author;
  // !important declarations reverse (author < user < UA). The style
  // attribute is author origin (inline flag breaks same-origin ties).
  TGpCssOrigin = (gpCssOriginUA, gpCssOriginUser, gpCssOriginAuthor);

  // @property registration (32.e). Syntax is the descriptor text without
  // quotes ('*' = universal); InitialValue is '' when HasInitialValue is
  // False (possible only for the universal syntax).
  TGpCssRegisteredProperty = record
    Name: string; // case-sensitive custom property name
    Syntax: string;
    Inherits: Boolean;
    InitialValue: string;
    HasInitialValue: Boolean;
  end;

  TGpCssRegisteredPropertyList = TArray<TGpCssRegisteredProperty>;

  // Property registry (33.c): single source of truth for the staged
  // property subset — grammar kind for validation (33.b), inheritance
  // flag and initial value (consumed by Gp.Style), animatability, and
  // whether Gp.Layout currently consumes the property. `Staged` marks
  // the subset Gp.Style emits in computed style.
  TGpCssPropertyKind = (
    gpCssPropAny, gpCssPropKeyword, gpCssPropLength, gpCssPropLengthPct,
    gpCssPropLengthPctAuto, gpCssPropNumber, gpCssPropInteger,
    gpCssPropColor, gpCssPropTime, gpCssPropString, gpCssPropSvg);

  TGpCssPropertyInfo = record
    Name: string; // canonical lowercase name
    Kind: TGpCssPropertyKind;
    Keywords: TArray<string>; // enum values (lowercase) and/or extra allowed keywords
    IsInherited: Boolean;
    Initial: string;
    Animatable: Boolean;
    LayoutImplemented: Boolean;
    Staged: Boolean;
  end;

  TGpCssPropertyInfoList = TArray<TGpCssPropertyInfo>;

  // MediaList (W4 CSSOM), a comma-separated list of media queries.
  // Detached lists own their text; bound lists (ForSheet/ForAtRule)
  // read/write the owner's media text live: the sheet's media text,
  // a media/supports/container rule's prelude, an @import rule's media
  // part (layer/supports dropped on write, staged), or a
  // @custom-media query remainder. Owners are non-owning references.
  TGpMediaList = class
  private
    FItems: TArray<string>;
    FOwnerSheet: TGpCssStyleSheet; // non-owning; XOR FOwnerRule
    FOwnerRule: TGpCssAtRule;      // non-owning
    FQueryMode: Boolean;           // bound to a @custom-media query remainder
    function GetMediaText: string;
    procedure SetMediaText(const AValue: string);
    function GetLength: Integer;
    procedure RefreshFromOwner;
    procedure WriteBackToOwner;
  public
    constructor Create(const AText: string = '');
    destructor Destroy; override;
    class function ForSheet(const ASheet: TGpCssStyleSheet): TGpMediaList; static;
    class function ForAtRule(const ARule: TGpCssAtRule; const AAsQuery: Boolean = False): TGpMediaList; static;
    property MediaText: string read GetMediaText write SetMediaText;
    property Length: Integer read GetLength;
    function Item(AIndex: Integer): string; // '' out of range
    procedure AppendMedium(const AMedium: string); // no-op when already present
    procedure DeleteMedium(const AMedium: string); // no-op when absent
  end;

  // CSSStyleSheetInit dictionary (W4 CSSOM): media/disabled/baseURL.
  TGpCssStyleSheetInit = record
    Media: string;     // media list text ('' = empty list)
    Disabled: Boolean;
    BaseURL: string;   // becomes the sheet href
    class function Default: TGpCssStyleSheetInit; static;
  end;

  TGpCssStyleSheet = class
  private
    FRules: TGpCssRuleList;
    FSource: string;
    FNamespaces: TArray<TGpCssNamespace>; // @namespace declarations (30.b)
    FOrigin: TGpCssOrigin;
    FHref: string;                       // W4 CSSOM (StyleSheet.href)
    FTitle: string;                      // W4 CSSOM (StyleSheet.title)
    FDisabled: Boolean;                  // W4 CSSOM (StyleSheet.disabled)
    FMediaText: string;                  // W4 CSSOM backing for Media
    FMediaList: TGpMediaList;            // lazily created, owned (W4)
    FOwnerNode: TGpNode;                 // non-owning (W4)
    FParentSheet: TGpCssStyleSheet;      // non-owning (W4)
    FOwnerRule: TGpCssRule;              // non-owning (W4)
    function GetSheetType: string;
    function GetMedia: TGpMediaList;
  public
    constructor Create;
    destructor Destroy; override;
    class function Parse(const ASource: string): TGpCssStyleSheet; static;
    // CSSStyleSheet constructor with CSSStyleSheetInit (W4).
    class function CreateWithInit(const AInit: TGpCssStyleSheetInit): TGpCssStyleSheet; static;
    property Origin: TGpCssOrigin read FOrigin write FOrigin;
    property Rules: TGpCssRuleList read FRules;
    // CSSOM alias for Rules (29.d).
    property CssRules: TGpCssRuleList read FRules;
    property Source: string read FSource;
    // Namespace declarations in the stylesheet preamble.
    property Namespaces: TArray<TGpCssNamespace> read FNamespaces;
    // CSSOM mutation (29.d): parses ARuleText as one rule and inserts it
    // at AIndex (-1 = append); returns the index, or -1 when no rule
    // could be parsed (staged: spec throws SyntaxError).
    function InsertRule(const ARuleText: string; AIndex: Integer = -1): Integer;
    procedure DeleteRule(AIndex: Integer);
    // CSSOM: replace all rules by parsing AText (29.d).
    procedure ReplaceSync(const AText: string);
    // ---- CSSOM surface (W4): StyleSheet + CSSStyleSheet ----
    property SheetType: string read GetSheetType; // StyleSheet.type ('text/css')
    property Href: string read FHref write FHref; // '' when not applicable
    property OwnerNode: TGpNode read FOwnerNode;
    procedure SetOwnerNode(const ANode: TGpNode); // internal, non-owning
    property ParentStyleSheet: TGpCssStyleSheet read FParentSheet;
    procedure SetParentStyleSheet(const ASheet: TGpCssStyleSheet); // internal, non-owning
    property OwnerRule: TGpCssRule read FOwnerRule;
    procedure SetOwnerRule(const ARule: TGpCssRule); // internal, non-owning
    property Title: string read FTitle write FTitle;
    property Media: TGpMediaList read GetMedia;
    property Disabled: Boolean read FDisabled write FDisabled;
    // Promise form of ReplaceSync (W4): resolves with this sheet.
    function Replace(const AText: string): TGpPromise<TGpCssStyleSheet>;
    // WebKit aliases (W4): removeRule = deleteRule(0 by default);
    // addRule(selector, style[, index]) inserts "selector { style }".
    procedure RemoveRule(AIndex: Integer = 0);
    function AddRule(const ASelector: string = 'undefined';
      const AStyle: string = 'undefined'; AIndex: Integer = -1): Integer;
  end;

  TGpCssUnicodeRange = record
  private
    FRanges: TArray<TPair<Cardinal, Cardinal>>;
  public
    class function Parse(const ARange: string): TGpCssUnicodeRange; static;
    function MatchesText(const AText: string; ARequireAll: Boolean): Boolean;
  end;

  // FontFaceDescriptors dictionary (W4 CSSOM / CSS Font Loading):
  // descriptor defaults per spec.
  TGpCssFontFaceDescriptors = record
    Style: string;            // 'normal'
    Weight: string;           // 'normal'
    Width: string;            // '' = unset
    Stretch: string;          // 'normal'; alias of Width when set
    UnicodeRange: string;     // 'U+0-10FFFF'
    Variant: string;          // 'normal'
    FeatureSettings: string;  // 'normal'
    VariationSettings: string; // 'normal'
    Display: string;          // 'auto'
    AscentOverride: string;   // 'normal'
    DescentOverride: string;  // 'normal'
    LineGapOverride: string;  // 'normal'
    SizeAdjust: string;       // '100%'
    class function Default: TGpCssFontFaceDescriptors; static;
  end;

  // FontFace (W4 CSSOM), named TGpCssFontFace to avoid clashing with
  // the Gp.Text font-face metrics record of the same WebIDL name.
  // The viewport settles stylesheet faces after fetch and layout. Standalone
  // faces retain the W4 byte/data source behavior.
  TGpCssFontFace = class
  private
    FFamily, FStyle, FWeight, FWidth, FUnicodeRange: string;
    FVariant, FFeatureSettings, FVariationSettings, FDisplay: string;
    FAscentOverride, FDescentOverride, FLineGapOverride, FSizeAdjust: string;
    FSourceText: string;
    FSourceBytes: TBytes;
    FStatus: string; // unloaded | loading | loaded | error
    FLoadedPromise: TGpPromise<TGpCssFontFace>;
    FStylesheetFace: Boolean;
    function GetStretch: string;
    procedure SetStretch(const AValue: string);
    function GetLoaded: TGpPromise<TGpCssFontFace>;
    function GetHasSourceBytes: Boolean;
    procedure ApplyDescriptors(const ADescriptors: TGpCssFontFaceDescriptors);
  public
    constructor Create(const AFamily, ASource: string;
      const ADescriptors: TGpCssFontFaceDescriptors); overload;
    constructor Create(const AFamily: string; const ASourceBytes: TBytes;
      const ADescriptors: TGpCssFontFaceDescriptors); overload;
    destructor Destroy; override;
    // Build a face from an @font-face rule (W4).
    class function FromFontFaceRule(const ARule: TGpCssAtRule): TGpCssFontFace; static;
    property Family: string read FFamily write FFamily;
    property Style: string read FStyle write FStyle;
    property Weight: string read FWeight write FWeight;
    property Width: string read FWidth write FWidth;
    property Stretch: string read GetStretch write SetStretch; // alias of Width
    property UnicodeRange: string read FUnicodeRange write FUnicodeRange;
    property Variant: string read FVariant write FVariant;
    property FeatureSettings: string read FFeatureSettings write FFeatureSettings;
    property VariationSettings: string read FVariationSettings write FVariationSettings;
    property Display: string read FDisplay write FDisplay;
    property AscentOverride: string read FAscentOverride write FAscentOverride;
    property DescentOverride: string read FDescentOverride write FDescentOverride;
    property LineGapOverride: string read FLineGapOverride write FLineGapOverride;
    property SizeAdjust: string read FSizeAdjust write FSizeAdjust;
    property Status: string read FStatus;
    property Loaded: TGpPromise<TGpCssFontFace> read GetLoaded;
    property SourceText: string read FSourceText;
    property HasSourceBytes: Boolean read GetHasSourceBytes;
    function Load: TGpPromise<TGpCssFontFace>;
  end;

  TGpCssFontFaceSet = class; // fwd

  // FontFaceSetIteratorResult dictionary (W4): one next() step.
  TGpCssFontFaceSetIteratorResult = record
    Value: TGpCssFontFace; // non-owning; nil when Done
    Done: Boolean;
  end;

  TGpCssFontFaceSetForEachCallback = reference to procedure(
    const AValue, AKey: TGpCssFontFace; const ASet: TGpCssFontFaceSet);

  // FontFaceSetIterator (W4): staged snapshot iterator over the set's
  // faces at creation time (faces are non-owning references).
  TGpCssFontFaceSetIterator = class
  private
    FItems: TArray<TGpCssFontFace>;
    FIndex: Integer;
  public
    constructor Create(const AItems: TArray<TGpCssFontFace>);
    function Next: TGpCssFontFaceSetIteratorResult;
  end;

  // FontFaceSetLoadEventInit dictionary (W4).
  TGpFontFaceSetLoadEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    Fontfaces: TArray<TGpCssFontFace>;
    class function Default: TGpFontFaceSetLoadEventInit; static;
  end;

  // FontFaceSetLoadEvent (W4).
  TGpCssFontFaceSetLoadEvent = class(TGpEvent)
  private
    FFontfaces: TArray<TGpCssFontFace>;
  public
    constructor Create(const AType: string; const AInit: TGpFontFaceSetLoadEventInit); overload;
    property Fontfaces: TArray<TGpCssFontFace> read FFontfaces;
  end;

  // FontFaceSet (W4 CSSOM): a set of TGpCssFontFace (non-owning; the
  // caller owns the faces, except faces created by FromSheets which
  // the set owns). Matching uses stylesheet families and Unicode ranges.
  TGpCssFontFaceSet = class(TGpEventTarget)
  private
    FItems: TArray<TGpCssFontFace>;
    FOwnedFaces: TArray<TGpCssFontFace>; // faces created by FromSheets, freed here
    FStyleFaces: TArray<TGpCssFontFace>;
    FReadyPromises: TArray<TGpPromise<TObject>>;
    FOnLoading, FOnLoadingDone, FOnLoadingError: TGpEventHandler;
    function GetSize: Integer;
    function GetStatus: string;
    function GetReady: TGpPromise<TObject>;
    procedure SetOnLoading(const AValue: TGpEventHandler);
    procedure SetOnLoadingDone(const AValue: TGpEventHandler);
    procedure SetOnLoadingError(const AValue: TGpEventHandler);
    function MatchingFaces(const AFont, AText: string): TArray<TGpCssFontFace>;
    procedure FireLoadEvent(const AType: string; const AFaces: TArray<TGpCssFontFace>);
  public
    constructor Create; reintroduce;
    destructor Destroy; override;
    // Collect faces from @font-face rules in the given sheets (W4).
    // The set owns the faces it creates here (freed with the set);
    // faces passed to Add() stay caller-owned.
    class function FromSheets(const ASheets: TArray<TGpCssStyleSheet>): TGpCssFontFaceSet; static;
    procedure BeginStylesheetLoad(const ARules: TArray<TGpCssAtRule>);
    procedure NotifyStylesheetLoading;
    procedure SetStylesheetResult(AIndex: Integer; ALoaded: Boolean);
    procedure FinishStylesheetLoad;
    property Size: Integer read GetSize;
    property Status: string read GetStatus;
    property Ready: TGpPromise<TObject> read GetReady; // set-owned, one promise per loading cycle
    property OnLoading: TGpEventHandler read FOnLoading write SetOnLoading;
    property OnLoadingDone: TGpEventHandler read FOnLoadingDone write SetOnLoadingDone;
    property OnLoadingError: TGpEventHandler read FOnLoadingError write SetOnLoadingError;
    procedure Add(const AFont: TGpCssFontFace);
    function Has(const AFont: TGpCssFontFace): Boolean;
    function Delete(const AFont: TGpCssFontFace): Boolean;
    procedure Clear;
    function Entries: TGpCssFontFaceSetIterator;
    function Values: TGpCssFontFaceSetIterator;
    procedure ForEach(const ACallback: TGpCssFontFaceSetForEachCallback; const AThisArg: TObject = nil);
    function Load(const AFont: string; const AText: string = ' '): TGpPromise<TArray<TGpCssFontFace>>;
    function Check(const AFont: string; const AText: string = ' '): Boolean;
  end;

  // PropertyDefinition dictionary (W4 CSSOM namespace): a
  // CSS.registerProperty() definition.
  TGpPropertyDefinition = record
    Name: string;          // custom property name (--x)
    Syntax: string;        // default '*'
    Inherits: Boolean;
    InitialValue: string;  // '' unless HasInitialValue
    HasInitialValue: Boolean;
    class function Default: TGpPropertyDefinition; static;
  end;

  // CSS Syntax Level 3 parser with error recovery (garbage dropped, never raises).
  TGpCssParser = class
  private
    FToks: TGpCssTokenList;
    FPos: Integer;
  public
    constructor Create(const ATokens: TGpCssTokenList);
    function ParseRuleList(const ATopLevel: Boolean; const AStopAtCloseBrace: Boolean): TGpCssRuleList;
    class function ParseStyleSheetTokens(const ATokens: TGpCssTokenList): TGpCssRuleList; static;
    class function ParseDeclarationList(const ATokens: TGpCssTokenList): TGpCssDeclarationList; static;
  end;

  // ---- staged computed style ----

  TGpCssComputedStyle = record
  private
    FItems: TGpCssDeclarationList;
  public
    class function Create(const AItems: TGpCssDeclarationList): TGpCssComputedStyle; static;
    function Count: Integer; inline;
    function HasProperty(const AName: string): Boolean;
    function GetPropertyValue(const AName: string): string; // '' when absent
    function TryGetPropertyValue(const AName: string; out AValue: string): Boolean;
    property Items: TGpCssDeclarationList read FItems;
  end;

  TGpMediaContext = record
    MediaType: string; // screen/print/speech/all
    Width, Height: Double; // px
    Orientation: string;  // landscape/portrait
    ColorScheme: string;  // light/dark
    ReducedMotion: Boolean;
    HoverCapable: Boolean;
    FinePointer: Boolean;
    // 34.b additions; '' string fields derive from the legacy booleans
    // above (Pointer/AnyPointer from FinePointer, AnyHover from
    // HoverCapable) so older contexts keep working.
    ResolutionDpi: Double;   // 0 = unknown; DefaultMediaContext sets 96
    PrefersContrast: string; // no-preference/more/less/custom
    ForcedColors: string;    // none/active
    Pointer: string;         // fine/coarse/none (primary pointing device)
    AnyHover: string;        // hover/none
    AnyPointer: string;      // fine/coarse/none
  end;

  // Gp.Style supplies computed values without making the cascade depend
  // on the computed-value layer.
  TGpQueryStyleProvider = function(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
    const ACtx: TGpMediaContext; const AParent: TGpCssComputedStyle; const AHasParent: Boolean): TGpCssComputedStyle;

  // window.matchMedia hook (34.b, consumed by step 46 bindings):
  // Media is the normalized query text, Matches is its evaluation
  // against the context supplied to MatchMedia. Staged: a snapshot —
  // there is no environment-change source yet, so no change events;
  // re-call MatchMedia after the context changes.
  TGpMediaQueryList = record
    Media: string;
    Matches: Boolean;
  end;

  // One @keyframes frame (35.f): offset in 0..1 plus its declarations.
  TGpCssKeyframe = record
    Offset: Double;
    Declarations: TGpCssDeclarationList;
  end;

  TGpCssKeyframeList = TArray<TGpCssKeyframe>;

  TGpCss = record
  public
    // Reuse the flattened rules within one synchronous style/layout pass.
    class procedure WithPreparedCascade(const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const ARun: TProc); static;
    // tokenization
    class function Preprocess(const ASource: string): string; static;
    class function Tokenize(const ASource: string): TGpCssTokenList; static;
    class function SerializeTokens(const ATokens: TGpCssTokenList): string; static;
    class function SerializeToken(const T: TGpCssToken): string; static;
    class function EscapeIdentifier(const AIdent: string): string; static;

    // stylesheet parsing
    class function ParseStyleSheet(const ASource: string): TGpCssStyleSheet; static;
    class function ParseDeclarations(const ASource: string): TGpCssDeclarationList; static;
    // Serializes declarations as `name: value;` / `name: value !important;`
    // joined by a space (29.c); non-custom names are lowercased.
    class function SerializeDeclarations(const ADecls: TGpCssDeclarationList): string; static;

    // Resolves leading @import rules via ALoadFunc (30.b): cycle-safe,
    // honors import position validity, and wraps imported rules in
    // @layer/@supports/@media when the import carries conditions.
    // Returns True when any import was applied.
    class function ResolveImports(const ASheet: TGpCssStyleSheet; const ABaseUrl: string;
      const ALoadFunc: TGpCssImportLoadFunc): Boolean; static;

    // selectors
    class function ParseSelectorList(const ASource: string): TGpCssSelectorList; static;
    class function SelectorText(const Sel: TGpCssComplexSelector): string; static; inline;
    class function Specificity(const ASelectorText: string): TGpCssSpecificity; static; // first complex selector
    class function SpecificityOf(const Sel: TGpCssComplexSelector): TGpCssSpecificity; static;
    class function Matches(const AElement: TGpElement; const ASelectorText: string): Boolean; static;
    class function MatchesComplex(const AElement: TGpElement; const Sel: TGpCssComplexSelector): Boolean; static;
    class function MatchesList(const AElement: TGpElement; const Sels: TGpCssSelectorList): Boolean; static;
    // Scope-aware matching (31.c): AScope is the :scope element (nil =
    // matches nothing for :scope). The unscoped forms use the element
    // itself as scope (matches() semantics).
    class function MatchesScope(const AElement: TGpElement; const ASelectorText: string; const AScope: TGpElement): Boolean; static;
    class function MatchesComplexScope(const AElement: TGpElement; const Sel: TGpCssComplexSelector;
      const AScope: TGpElement; const AShadowHost: TGpElement = nil): Boolean; static;
    class function MatchesListScope(const AElement: TGpElement; const Sels: TGpCssSelectorList;
      const AScope: TGpElement; const AShadowHost: TGpElement = nil): Boolean; static;

    // Selector invalidation snapshot (31.d): match results for a subtree
    // at one point in time; see InvalidatedElements.
    class function SnapshotMatches(const ARoot: TGpElement; const Sels: TGpCssSelectorList): TGpCssInvalidationSnapshot; static;
    // Elements under ARoot whose any-selector match flipped since the
    // snapshot (new elements count when they match). Elements removed
    // from the tree are omitted (they no longer restyle).
    class function InvalidatedElements(const ASnapshot: TGpCssInvalidationSnapshot; const ARoot: TGpElement; const Sels: TGpCssSelectorList): TArray<TGpElement>; static;

    // '::before' / ':before' / 'Before' -> 'before' (31.b); '' -> ''.
    class function NormalizePseudoElementName(const APseudo: string): string; static;

    // Strict An+B microsyntax over the tokenizer (30.a); whitespace/sign
    // placement follows the spec grammar (signs must touch their digits
    // or the `n`, whitespace is allowed around the B sign).
    class function TryParseAnPlusB(const S: string; out A, B: Integer): Boolean; static;

    // `@supports` evaluation (34.a): answers from the property registry
    // (33.c) + value validation, not a fixed name list — an unimplemented
    // property or an invalid value for a known property returns False.
    // Values containing var() cannot be validated until computed-value
    // time, so a known property with a var() value reports True (staged).
    class function Supports(const ACondition: string): Boolean; static;
    class function SupportsPropertyValue(const AProperty, AValue: string): Boolean; static; // CSS.supports(property, value)
    class function IsSupportedProperty(const AName: string): Boolean; static;

    // Canonical staged environment (screen 1024x768 landscape light,
    // 96dpi, no-preference contrast, no forced colors, hover + fine
    // primary pointer). Single factory for the Gp.Css/Gp.Style/Gp.Layout
    // defaults (34.b).
    class function DefaultMediaContext: TGpMediaContext; static;
    // `@media` matching against a staged media context (34.b subset:
    // width/height/resolution/aspect-ratio incl. range syntax, discrete
    // orientation/color-scheme/prefers-*/forced-colors/hover/pointer/
    // any-hover/any-pointer; unknown features/values never match).
    class function MediaMatches(const AQuery: string; const AContext: TGpMediaContext): Boolean; static;
    // window.matchMedia hook for step 46 (34.b staged snapshot, see
    // TGpMediaQueryList).
    class function MatchMedia(const AQuery: string; const AContext: TGpMediaContext): TGpMediaQueryList; static;

    // Pseudo-element callers can include their originating element.
    class function ContainerMatches(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const APrelude: string; const AIncludeSelf: Boolean = False): Boolean; static;
    // The inline and block axes can use different containers. An axis with
    // no eligible container uses the viewport fallback for container units.
    class function ContainerSizeFor(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; out AWidth, AHeight: Double; const AIncludeSelf: Boolean = False;
      const AStyleProvider: TGpQueryStyleProvider = nil): Boolean; static;

    // @starting-style cascade (35.f, staged): only rules inside
    // @starting-style blocks (top-level or nested in a style rule)
    // contribute; the normal cascade excludes them.
    class function GetStartingStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const AStyleProvider: TGpQueryStyleProvider = nil): TGpCssComputedStyle; static;

    // Transitions/animations sampling (35.f, staged pure engine — no
    // render clock yet): easing progress for a CSS timing function at
    // raw progress P (linear/ease*/cubic-bezier()/steps()).
    class function EasingProgress(const ATimingFunction: string; const AProgress: Double): Double; static;
    // Interpolates two CSS values at eased progress (numbers, lengths
    // with equal units, percentages, colors). False when not
    // interpolable (callers flip discretely at 50%).
    class function TryInterpolateCssValues(const AFrom, ATo: string; const AProgress: Double; out AResult: string): Boolean; static;
    // Transition value at AElapsedMs (delay/duration clamp, easing,
    // discrete flip at 50% for non-interpolable values).
    class function TransitionValueAt(const AFrom, ATo: string; const AElapsedMs, ADurationMs, ADelayMs: Double;
      const ATimingFunction: string): string; static;
    // @keyframes frames for AName collected from all sheets (35.f).
    class function KeyframesFor(const ASheets: TArray<TGpCssStyleSheet>; const AName: string): TGpCssKeyframeList; static;
    // Animation value of AProperty at AElapsedMs: surrounding keyframes
    // for the property, per-segment easing, iteration count/direction
    // (normal/reverse/alternate/alternate-reverse) applied; '' when no
    // keyframe declares the property. Fill modes staged to clamp.
    class function AnimationValueAt(const ASheets: TArray<TGpCssStyleSheet>; const AName, AProperty: string;
      const AElapsedMs, ADurationMs: Double; const ATimingFunction: string = 'linear';
      const AIterationCount: Double = 1; const ADirection: string = 'normal'): string; static;

    // staged cascade (see unit header for limits)
    class function GetComputedStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpCssComputedStyle; static;
    class function GetComputedStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpCssComputedStyle; static;
    // Pseudo-element cascade (31.b): only rules for APseudo apply
    // ('::before', ':before' and 'before' are equivalent); inline style
    // never applies. GetComputedStyleCtx above is the APseudo='' form
    // (pseudo-element rules excluded).
    class function GetComputedStyleCtxPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const APseudo: string;
      const AStyleProvider: TGpQueryStyleProvider = nil): TGpCssComputedStyle; static;
    // Mode form (35.f): AStartingOnly selects @starting-style rules
    // instead of the normal cascade.
    class function GetComputedStyleCtxPseudoMode(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const APseudo: string; const AStartingOnly: Boolean;
      const AStyleProvider: TGpQueryStyleProvider = nil): TGpCssComputedStyle; static;
    // Shared UA-origin stylesheet (32.a): resources/ua.css embedded as
    // RCDATA; unit-owned singleton, freed at finalization — do not Free.
    class function UAStyleSheet: TGpCssStyleSheet; static;
    // @property registrations collected from all sheets, in sheet order;
    // later valid registrations replace earlier ones for the same name
    // (32.e staged simplification of the spec registration cascade).
    class function RegisteredProperties(const ASheets: TArray<TGpCssStyleSheet>): TGpCssRegisteredPropertyList; static;
    // Whether AValue parses against an @property syntax (32.e subset:
    // '*', '<length|number|integer|percentage|length-percentage|angle|time|
    // resolution|color|image|url|transform-list>', custom-idents, '|'
    // alternatives, single '+'/'#' multipliers).
    class function RegisteredValueValid(const ASyntax, AValue: string): Boolean; static;
    // CSS.registerProperty() backing store (W4): validates a
    // PropertyDefinition like an @property rule (name must be a
    // custom property, non-universal syntax requires a valid
    // initial-value) and, when accepted, merges it into
    // RegisteredProperties after the sheet registrations (later wins).
    class function TryRegisterProperty(const ADefinition: TGpPropertyDefinition): Boolean; static;
    // Property registry (33.c): all staged properties in canonical order.
    class function PropertyRegistry: TGpCssPropertyInfoList; static;
    class function FindProperty(const AName: string; out AInfo: TGpCssPropertyInfo): Boolean; static;
    // Value validation against a registry entry (33.b grammar subset);
    // css-wide keywords always validate.
    class function ValidatePropertyValue(const AInfo: TGpCssPropertyInfo; const AValue: string): Boolean; static;
    class function TryReadUrl(const AValue: string; out AUrl, ARemainder: string): Boolean; static;
  end;

// Bumped by every CSSOM mutation (insert/delete/replaceSync, rule
// style writes, selectorText writes); computed-style caches key on it
// alongside the DOM mutation serial (29.e invalidation).
function TGpCssMutationSerial: UInt64;

implementation

// UA stylesheet resource (32.a): resources/ua.res (RCDATA GUPPY_UA_CSS),
// rebuilt from resources/ua.css with brcc32 (see resources/ua.rc).
{$R '..\..\resources\ua.res'}

uses
  System.Math,
  System.StrUtils,
  Gp.Url, // @import resolution against the sheet base URL (30.b)
  Gp.Color, // precise color token classification for shorthands (33.a)
  Gp.Types, // TGpRgba (color parsing)
  Winapi.Windows, // RT_RCDATA for the UA sheet resource
  System.SyncObjs, // TInterlocked for the UA sheet lazy init
  Gp.CssTypedOM; // TGpStylePropertyMap for CSSStyleRule.styleMap
                 // (implementation-only: Gp.CssTypedOM uses this unit)

var
  GCssMutationSerial: UInt64 = 0;
  // CSS.registerProperty() registrations (W4): merged into
  // RegisteredProperties after sheet @property rules (later wins).
  GRegisteredGlobals: TGpCssRegisteredPropertyList = nil;

function TGpCssMutationSerial: UInt64;
begin
  Result := GCssMutationSerial;
end;

procedure BumpCssSerial;
begin
  Inc(GCssMutationSerial);
end;

procedure CollectNamespaces(ASheet: TGpCssStyleSheet); forward;
function ParseSelectors(const ASource: string; const ANamespaces: TArray<TGpCssNamespace>;
  AIgnoreSubjectDefault: Boolean = False; AForgiving: Boolean = False): TGpCssSelectorList; forward;
function SplitSelectorListTop(const S: string): TArray<string>; forward;

// W4 CSSOM helpers defined further down (declared here so the rule
// CSSOM methods near the rule classes can use them).
procedure ParseImportPrelude(const APrelude: string; out ATarget, ALayerName, ASupportsCond, AMedia: string;
  out ALayerPresent, ALayerAnonymous: Boolean); forward;
function ParseNamespacePrelude(const ATokens: TGpCssTokenList; out ANs: TGpCssNamespace): Boolean; forward;
function SupportsEval(const Cond: string; const ANamespaces: TArray<TGpCssNamespace>): Boolean; forward;
function SplitTopLevelChar(const S: string; const ACh: Char): TArray<string>; forward;
function UnquoteCssString(const S: string): string; forward;
procedure LinkRuleParents(const ARule: TGpCssRule; const AParentRule: TGpCssRule;
  const ASheet: TGpCssStyleSheet); forward;
procedure LinkSheetParents(const ASheet: TGpCssStyleSheet); forward;

// ---- UA stylesheet singleton (32.a) ----

var
  GUASheet: TGpCssStyleSheet = nil;
  GCssNumberFormat: TFormatSettings;

// Minimal fallback if the RCDATA resource is somehow absent (e.g. a
// build that dropped ua.res): the pre-32.a staged UA subset.
const
  GUAStyleSheetFallback =
    'html,body{display:block;margin:0;padding:0}' +
    'div,p,section,article,header,footer,main,aside,nav,h1,h2,h3,h4,h5,h6,ul,ol,li,dl,dt,dd,blockquote,pre,figure,figcaption,address,hr,form,fieldset{display:block}' +
    'table{display:table;box-sizing:border-box;border-spacing:2px}caption{display:table-caption}' +
    'thead{display:table-header-group}tfoot{display:table-footer-group}tbody{display:table-row-group}' +
    'tr{display:table-row}td,th{display:table-cell;padding:1px}col{display:table-column}colgroup{display:table-column-group}' +
    'body{margin:8px}' +
    'h1{display:block;font-size:2em;font-weight:bold;margin-top:0.67em;margin-bottom:0.67em}' +
    'h2{display:block;font-size:1.5em;font-weight:bold;margin-top:0.83em;margin-bottom:0.83em}' +
    'h3{display:block;font-size:1.17em;font-weight:bold;margin-top:1em;margin-bottom:1em}' +
    'h4{display:block;font-weight:bold;margin-top:1.33em;margin-bottom:1.33em}' +
    'h5{display:block;font-size:0.83em;font-weight:bold;margin-top:1.67em;margin-bottom:1.67em}' +
    'h6{display:block;font-size:0.67em;font-weight:bold;margin-top:2.33em;margin-bottom:2.33em}' +
    'p{margin-top:1em;margin-bottom:1em}' +
    'ul,ol{margin-top:1em;margin-bottom:1em;padding-left:40px}' +
    'blockquote{margin-top:1em;margin-bottom:1em;margin-left:40px;margin-right:40px}' +
    'pre{font-family:monospace;white-space:pre}' +
    'a{display:inline;text-decoration-line:underline}' +
    'span,em,strong,i,b,a,code{display:inline}';

function LoadUAResourceText: string;
var
  S: TResourceStream;
  Bytes: TBytes;
begin
  Result := '';
  try
    S := TResourceStream.Create(HInstance, 'GUPPY_UA_CSS', RT_RCDATA);
    try
      SetLength(Bytes, S.Size);
      if Length(Bytes) > 0 then
        S.ReadBuffer(Bytes[0], Length(Bytes));
      Result := TEncoding.UTF8.GetString(Bytes);
    finally
      S.Free;
    end;
  except
    Result := '';
  end;
end;

class function TGpCss.UAStyleSheet: TGpCssStyleSheet;
var
  Sheet: TGpCssStyleSheet;
  Text: string;
begin
  Result := GUASheet;
  if Result <> nil then
    Exit;
  Text := LoadUAResourceText;
  if Text = '' then
    Text := GUAStyleSheetFallback;
  Sheet := ParseStyleSheet(Text + ' slot{display:contents}');
  Sheet.Origin := gpCssOriginUA;
  if TInterlocked.CompareExchange<TGpCssStyleSheet>(GUASheet, Sheet, nil) <> nil then
    Sheet.Free;
  Result := GUASheet;
end;

// ---------- character classes ----------

function IsDigit(C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsHexDigit(C: Char): Boolean; inline;
begin
  Result := ((C >= '0') and (C <= '9')) or ((C >= 'a') and (C <= 'f')) or ((C >= 'A') and (C <= 'F'));
end;

function IsWs(C: Char): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13) or (C = #12);
end;

function IsNewline(C: Char): Boolean; inline;
begin
  Result := (C = #10) or (C = #13) or (C = #12);
end;

function IsNameStart(C: Char): Boolean; inline;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or (C = '_') or (C >= #$80);
end;

function IsNameChar(C: Char): Boolean; inline;
begin
  Result := IsNameStart(C) or IsDigit(C) or (C = '-');
end;

function IsNonPrintable(C: Char): Boolean; inline;
begin
  Result := (C <= #8) or (C = #11) or ((C >= #14) and (C <= #$1F)) or (C = #$7F);
end;

function AsciiLower(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

function AsciiEqCI(const A, B: string): Boolean; inline;
begin
  Result := AsciiLower(A) = AsciiLower(B);
end;

function HexVal(C: Char): Integer; inline;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else if (C >= 'A') and (C <= 'F') then
    Result := Ord(C) - Ord('A') + 10
  else
    Result := 0;
end;

procedure AppendCodePoint(var S: string; CP: Cardinal);
begin
  if (CP = 0) or (CP > $10FFFF) or ((CP >= $D800) and (CP <= $DFFF)) then
    CP := $FFFD;
  if CP <= $FFFF then
    S := S + Char(CP)
  else
  begin
    CP := CP - $10000;
    S := S + Char($D800 + (CP shr 10)) + Char($DC00 + (CP and $3FF));
  end;
end;

// ---------- TGpCss ----------

class function TGpCss.Preprocess(const ASource: string): string;
var
  I, N: Integer;
  C: Char;
  Out_: string;
  S: string;
begin
  // CSS input preprocessing: NUL -> U+FFFD; CRLF -> LF; lone CR -> LF; FF -> LF
  S := StringReplace(ASource, #0, #$FFFD, [rfReplaceAll]);
  Out_ := '';
  N := Length(S);
  I := 1;
  while I <= N do
  begin
    C := S[I];
    if C = #13 then
    begin
      Out_ := Out_ + #10;
      if (I < N) and (S[I + 1] = #10) then
        Inc(I);
    end
    else if (C = #10) or (C = #12) then
      Out_ := Out_ + #10
    else
      Out_ := Out_ + C;
    Inc(I);
  end;
  Result := Out_;
end;

// ---------- tokenizer ----------

constructor TGpCssTokenizer.Create(const ASource: string);
begin
  inherited Create;
  FSrc := TGpCss.Preprocess(ASource);
  FPos := 1;
end;

function IsValidEscapeAt(const S: string; I: Integer): Boolean; inline;
begin
  // S[I] = backslash; valid escape = not followed by newline / EOF
  Result := (I <= Length(S)) and (S[I] = '\') and (I < Length(S)) and not IsNewline(S[I + 1]);
end;

function WouldStartIdent(const S: string; I: Integer): Boolean;
var
  C1, C2, C3: Char;
  N: Integer;
begin
  N := Length(S);
  C1 := #0;
  C2 := #0;
  C3 := #0;
  if I <= N then
    C1 := S[I];
  if I + 1 <= N then
    C2 := S[I + 1];
  if I + 2 <= N then
    C3 := S[I + 2];
  if C1 = '-' then
  begin
    Result := IsNameStart(C2) or (C2 = '-') or ((C2 = '\') and not IsNewline(C3) and (I + 1 < N));
    Exit;
  end;
  if IsNameStart(C1) then
    Exit(True);
  if C1 = '\' then
    Exit(not IsNewline(C2) and (I < N));
  Result := False;
end;

function WouldStartNumber(const S: string; I: Integer): Boolean;
var
  C1, C2, C3: Char;
  N: Integer;
begin
  N := Length(S);
  C1 := #0;
  C2 := #0;
  C3 := #0;
  if I <= N then
    C1 := S[I];
  if I + 1 <= N then
    C2 := S[I + 1];
  if I + 2 <= N then
    C3 := S[I + 2];
  if (C1 = '+') or (C1 = '-') then
  begin
    if IsDigit(C2) then
      Exit(True);
    if (C2 = '.') and IsDigit(C3) then
      Exit(True);
    Exit(False);
  end;
  if C1 = '.' then
    Exit(IsDigit(C2));
  Result := IsDigit(C1);
end;

function ConsumeEscape(const S: string; var I: Integer): string;
var
  CP: Cardinal;
  Digits, MaxDigits: Integer;
  C: Char;
  N: Integer;
begin
  // S[I] = backslash on entry; advances I past escape
  N := Length(S);
  Inc(I);
  if I > N then
    Exit(#$FFFD);
  C := S[I];
  if not IsHexDigit(C) then
  begin
    // literal char (newline handled by caller)
    Inc(I);
    Exit(C);
  end;
  CP := 0;
  Digits := 0;
  MaxDigits := 6;
  while (I <= N) and (Digits < MaxDigits) and IsHexDigit(S[I]) do
  begin
    CP := CP * 16 + Cardinal(HexVal(S[I]));
    Inc(I);
    Inc(Digits);
  end;
  // optional single whitespace after hex
  if I <= N then
  begin
    if S[I] = #13 then
    begin
      Inc(I);
      if (I <= N) and (S[I] = #10) then
        Inc(I);
    end
    else if IsWs(S[I]) then
      Inc(I);
  end;
  Result := '';
  AppendCodePoint(Result, CP);
end;

function TGpCssTokenizer.Next: TGpCssToken;

  procedure ConsumeComments;
  begin
    while FPos + 1 <= Length(FSrc) do
    begin
      if (FSrc[FPos] = '/') and (FSrc[FPos + 1] = '*') then
      begin
        var I := FPos + 2;
        var Closed := False;
        while I + 1 <= Length(FSrc) do
        begin
          if (FSrc[I] = '*') and (FSrc[I + 1] = '/') then
          begin
            Closed := True;
            Break;
          end;
          Inc(I);
        end;
        if Closed then
          FPos := I + 2
        else
          FPos := Length(FSrc) + 1;
      end
      else
        Break;
    end;
  end;

  function Cur: Char;
  begin
    if FPos <= Length(FSrc) then
      Result := FSrc[FPos]
    else
      Result := #0;
  end;

  function PeekAt(Off: Integer): Char;
  begin
    if FPos + Off <= Length(FSrc) then
      Result := FSrc[FPos + Off]
    else
      Result := #0;
  end;

  function ConsumeIdentSeq: string;
  var
    C: Char;
  begin
    Result := '';
    while FPos <= Length(FSrc) do
    begin
      C := FSrc[FPos];
      if IsNameChar(C) then
      begin
        Result := Result + C;
        Inc(FPos);
      end
      else if IsValidEscapeAt(FSrc, FPos) then
        Result := Result + ConsumeEscape(FSrc, FPos)
      else if (C = '\') and (FPos = Length(FSrc)) then
      begin
        // lone backslash at EOF: escaped-codepoint consumption yields U+FFFD
        Result := Result + #$FFFD;
        Inc(FPos);
      end
      else
        Break;
    end;
  end;

  procedure ConsumeBadUrlRemnants;
  begin
    while FPos <= Length(FSrc) do
    begin
      if Cur = ')' then
      begin
        Inc(FPos);
        Exit;
      end;
      if IsValidEscapeAt(FSrc, FPos) then
        ConsumeEscape(FSrc, FPos)
      else
        Inc(FPos);
    end;
  end;

  function ConsumeUrlToken(const AStart: Integer): TGpCssToken;
  var
    UrlBuf: string;
    C: Char;
    Bad: Boolean;
    Closed: Boolean;
  begin
    Result := Default(TGpCssToken);
    // FPos just past 'url('
    UrlBuf := '';
    Bad := False;
    Closed := False;
    while (FPos <= Length(FSrc)) and IsWs(FSrc[FPos]) do
      Inc(FPos);
    while FPos <= Length(FSrc) do
    begin
      C := FSrc[FPos];
      if C = ')' then
      begin
        Inc(FPos);
        Closed := True;
        Break;
      end;
      if IsWs(C) then
      begin
        while (FPos <= Length(FSrc)) and IsWs(FSrc[FPos]) do
          Inc(FPos);
        if FPos > Length(FSrc) then
          Break; // EOF inside url -> emit what we have
        if FSrc[FPos] = ')' then
        begin
          Inc(FPos);
          Closed := True;
          Break;
        end;
        Bad := True;
        ConsumeBadUrlRemnants;
        Break;
      end
      else if (C = '"') or (C = '''') or (C = '(') or IsNonPrintable(C) then
      begin
        Bad := True;
        ConsumeBadUrlRemnants;
        Break;
      end
      else if C = '\' then
      begin
        if IsValidEscapeAt(FSrc, FPos) then
          UrlBuf := UrlBuf + ConsumeEscape(FSrc, FPos)
        else if FPos = Length(FSrc) then
        begin
          // lone backslash at EOF: escape yields U+FFFD, url stays good
          UrlBuf := UrlBuf + #$FFFD;
          Inc(FPos);
          Break;
        end
        else
        begin
          Bad := True;
          ConsumeBadUrlRemnants;
          Break;
        end;
      end
      else
      begin
        UrlBuf := UrlBuf + C;
        Inc(FPos);
      end;
    end;
    Result.Kind := gpCssBadUrl;
    if not Bad then
      Result.Kind := gpCssUrl;
    Result.Value := UrlBuf;
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    if (not Closed) and not Bad then
      Result.Flag := 'eof' // unterminated at EOF (30.a adapter reports eof-in-url)
    else
      Result.Flag := '';
    Result.StartPos := AStart;
    Result.EndPos := FPos;
  end;

  function ConsumeNumericToken(const AStart: Integer): TGpCssToken;
  var
    NumStr: string;
    Num: Double;
  begin
    Result := Default(TGpCssToken);
    NumStr := '';
    if (Cur = '+') or (Cur = '-') then
    begin
      NumStr := Cur;
      Inc(FPos);
    end;
    while IsDigit(Cur) do
    begin
      NumStr := NumStr + Cur;
      Inc(FPos);
    end;
    if (Cur = '.') and IsDigit(PeekAt(1)) then
    begin
      NumStr := NumStr + '.';
      Inc(FPos);
      while IsDigit(Cur) do
      begin
        NumStr := NumStr + Cur;
        Inc(FPos);
      end;
    end;
    // exponent
    if (Cur = 'e') or (Cur = 'E') then
    begin
      var SignOff := 1;
      var HaveSign := False;
      if (PeekAt(1) = '+') or (PeekAt(1) = '-') then
      begin
        SignOff := 2;
        HaveSign := True;
      end;
      if IsDigit(PeekAt(SignOff)) then
      begin
        NumStr := NumStr + Cur;
        Inc(FPos);
        if HaveSign then
        begin
          NumStr := NumStr + Cur;
          Inc(FPos);
        end;
        while IsDigit(Cur) do
        begin
          NumStr := NumStr + Cur;
          Inc(FPos);
        end;
      end;
    end;
    Num := 0;
    TryStrToFloat(NumStr, Num, GCssNumberFormat);
    Result.Number := Num;
    Result.Repr := NumStr;
    Result.Value := '';
    Result.UnitName := '';
    Result.Flag := '';
    Result.StartPos := AStart;
    // dimension / percentage
    if Cur = '%' then
    begin
      Inc(FPos);
      Result.Kind := gpCssPercentage;
      Result.EndPos := FPos;
    end
    else if WouldStartIdent(FSrc, FPos) then
    begin
      Result.UnitName := ConsumeIdentSeq; // nested call can't see FPos... replaced below
      Result.Kind := gpCssDimension;
      Result.EndPos := FPos;
    end
    else
    begin
      Result.Kind := gpCssNumber;
      Result.EndPos := FPos;
    end;
  end;

var
  StartPos: Integer;
  C: Char;
  SavePos: Integer;
begin
  ConsumeComments;
  if FPos > Length(FSrc) then
  begin
    Result.Kind := gpCssEof;
    Result.Value := '';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := FPos;
    Result.EndPos := FPos;
    Exit;
  end;
  StartPos := FPos;
  C := FSrc[FPos];
  // whitespace run
  if IsWs(C) then
  begin
    while (FPos <= Length(FSrc)) and IsWs(FSrc[FPos]) do
      Inc(FPos);
    Result.Kind := gpCssWhitespace;
    Result.Value := ' ';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := StartPos;
    Result.EndPos := FPos;
    Exit;
  end;
  case C of
    '"', '''':
      begin
        // string token — robust re-implementation (no shared nested state)
        var StrBuf := '';
        var Bad := False;
        var Closed := False;
        Inc(FPos); // past quote
        while FPos <= Length(FSrc) do
        begin
          var Ch := FSrc[FPos];
          if Ch = C then
          begin
            Inc(FPos);
            Closed := True;
            Break;
          end;
          if Ch = #10 then
          begin
            Bad := True;
            Break;
          end;
          if Ch = '\' then
          begin
            if FPos + 1 > Length(FSrc) then
            begin
              // trailing backslash at EOF in a string appends nothing
              // (eof-in-string is reported via the eof flag)
              Inc(FPos);
              Break;
            end;
            if FSrc[FPos + 1] = #10 then
            begin
              Inc(FPos);
              Inc(FPos);
            end
            else
              StrBuf := StrBuf + ConsumeEscape(FSrc, FPos);
          end
          else
          begin
            StrBuf := StrBuf + Ch;
            Inc(FPos);
          end;
        end;
        Result.Kind := gpCssString;
        if Bad then
          Result.Kind := gpCssBadString;
        Result.Value := StrBuf;
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        if (not Closed) and not Bad then
          Result.Flag := 'eof' // unterminated at EOF (30.a adapter reports eof-in-string)
        else
          Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    '#':
      begin
        if (FPos + 1 <= Length(FSrc)) and (IsNameChar(FSrc[FPos + 1]) or IsValidEscapeAt(FSrc, FPos + 1)) then
        begin
          Inc(FPos);
          Result.Kind := gpCssHash;
          Result.Value := ConsumeIdentSeq;
          Result.Flag := 'unrestricted';
          if WouldStartIdent(FSrc, StartPos + 1) then
            Result.Flag := 'id';
          Result.Number := 0;
          Result.UnitName := '';
          Result.Repr := '';
          Result.StartPos := StartPos;
          Result.EndPos := FPos;
        end
        else
        begin
          Inc(FPos);
          Result.Kind := gpCssDelim;
          Result.Value := '#';
          Result.Number := 0;
          Result.UnitName := '';
          Result.Repr := '';
          Result.Flag := '';
          Result.StartPos := StartPos;
          Result.EndPos := FPos;
        end;
        Exit;
      end;
    '@':
      begin
        if WouldStartIdent(FSrc, FPos + 1) then
        begin
          Inc(FPos);
          Result.Kind := gpCssAtKeyword;
          Result.Value := ConsumeIdentSeq;
          Result.Number := 0;
          Result.UnitName := '';
          Result.Repr := '';
          Result.Flag := '';
        end
        else
        begin
          Inc(FPos);
          Result.Kind := gpCssDelim;
          Result.Value := '@';
          Result.Number := 0;
          Result.UnitName := '';
          Result.Repr := '';
          Result.Flag := '';
        end;
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    '(':
      begin
        Inc(FPos);
        Result.Kind := gpCssOpenParen;
        Result.Value := '(';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    ')':
      begin
        Inc(FPos);
        Result.Kind := gpCssCloseParen;
        Result.Value := ')';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    '[':
      begin
        Inc(FPos);
        Result.Kind := gpCssOpenSquare;
        Result.Value := '[';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    ']':
      begin
        Inc(FPos);
        Result.Kind := gpCssCloseSquare;
        Result.Value := ']';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    '{':
      begin
        Inc(FPos);
        Result.Kind := gpCssOpenBrace;
        Result.Value := '{';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    '}':
      begin
        Inc(FPos);
        Result.Kind := gpCssCloseBrace;
        Result.Value := '}';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    ':':
      begin
        Inc(FPos);
        Result.Kind := gpCssColon;
        Result.Value := ':';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    ';':
      begin
        Inc(FPos);
        Result.Kind := gpCssSemicolon;
        Result.Value := ';';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    ',':
      begin
        Inc(FPos);
        Result.Kind := gpCssComma;
        Result.Value := ',';
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
  end;
  // comments markers
  if (C = '<') and (FPos + 3 <= Length(FSrc)) and (Copy(FSrc, FPos, 4) = '<!--') then
  begin
    Inc(FPos, 4);
    Result.Kind := gpCssCdo;
    Result.Value := '<!--';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := StartPos;
    Result.EndPos := FPos;
    Exit;
  end;
  // CDC '-->'
  if (C = '-') and (FPos + 2 <= Length(FSrc)) and (FSrc[FPos + 1] = '-') and (FSrc[FPos + 2] = '>') then
  begin
    Inc(FPos, 3);
    Result.Kind := gpCssCdc;
    Result.Value := '-->';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := StartPos;
    Result.EndPos := FPos;
    Exit;
  end;
  // unicode-range: u+<hex/?/>[-<hex>] (CSS Syntax consume a unicode-range token)
  if ((C = 'u') or (C = 'U')) and (PeekAt(1) = '+') and
     (IsHexDigit(PeekAt(2)) or (PeekAt(2) = '?')) then
  begin
    Inc(FPos, 2); // past u+
    var HexStr := '';
    var Wild := 0;
    while (FPos <= Length(FSrc)) and (Length(HexStr) + Wild < 6) and IsHexDigit(Cur) do
    begin
      HexStr := HexStr + Cur;
      Inc(FPos);
    end;
    while (FPos <= Length(FSrc)) and (Length(HexStr) + Wild < 6) and (Cur = '?') do
    begin
      Inc(Wild);
      Inc(FPos);
    end;
    var URStart, UREnd: Integer;
    if (Wild > 0) then
    begin
      // wildcards expand in place: U+4?? = U+0400..U+04FF
      var PaddedStart := HexStr;
      var PaddedEnd := HexStr;
      for var Q := 1 to Wild do
      begin
        PaddedStart := PaddedStart + '0';
        PaddedEnd := PaddedEnd + 'F';
      end;
      URStart := StrToIntDef('$' + PaddedStart, 0);
      UREnd := StrToIntDef('$' + PaddedEnd, 0);
    end
    else
    begin
      URStart := StrToIntDef('$' + HexStr, 0);
      UREnd := URStart;
      if (Cur = '-') and (FPos + 1 <= Length(FSrc)) and IsHexDigit(PeekAt(1)) then
      begin
        Inc(FPos); // past '-'
        var EndHex := '';
        while (FPos <= Length(FSrc)) and (Length(EndHex) < 6) and IsHexDigit(Cur) do
        begin
          EndHex := EndHex + Cur;
          Inc(FPos);
        end;
        UREnd := StrToIntDef('$' + EndHex, 0);
      end;
    end;
    // The u+<hex/?> pattern alone commits to a unicode-range token;
    // following name chars tokenize separately (e.g. U+1000000 -> range + number 0).
    Result.Kind := gpCssUnicodeRange;
    Result.RangeStart := URStart;
    Result.RangeEnd := UREnd;
    Result.Value := '';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := StartPos;
    Result.EndPos := FPos;
    Exit;
  end;
  // numeric
  if WouldStartNumber(FSrc, FPos) then
  begin
    Result := ConsumeNumericToken(StartPos);
    Exit;
  end;
  // ident-like
  if WouldStartIdent(FSrc, FPos) then
  begin
    var IdentVal := ConsumeIdentSeq;
    if Cur = '(' then
    begin
      if AsciiEqCI(IdentVal, 'url') then
      begin
        SavePos := FPos;
        Inc(FPos); // past '('
        while (FPos <= Length(FSrc)) and IsWs(FSrc[FPos]) do
          Inc(FPos);
        if (Cur = '"') or (Cur = '''') then
        begin
          // function token url(, string + ')' handled by caller
          FPos := SavePos + 1;
          Result.Kind := gpCssFunction;
          Result.Value := IdentVal;
          Result.Number := 0;
          Result.UnitName := '';
          Result.Repr := '';
          Result.Flag := '';
          Result.StartPos := StartPos;
          Result.EndPos := FPos;
          Exit;
        end;
        Result := ConsumeUrlToken(StartPos);
        Exit;
      end
      else
      begin
        Inc(FPos); // past '('
        Result.Kind := gpCssFunction;
        Result.Value := IdentVal;
        Result.Number := 0;
        Result.UnitName := '';
        Result.Repr := '';
        Result.Flag := '';
        Result.StartPos := StartPos;
        Result.EndPos := FPos;
        Exit;
      end;
    end;
    Result.Kind := gpCssIdent;
    Result.Value := IdentVal;
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := StartPos;
    Result.EndPos := FPos;
    Exit;
  end;
  // backslash escape at start of ident handled in WouldStartIdent; lone backslash = delim
  Inc(FPos);
  Result.Kind := gpCssDelim;
  Result.Value := C;
  Result.Number := 0;
  Result.UnitName := '';
  Result.Repr := '';
  Result.Flag := '';
  Result.StartPos := StartPos;
  Result.EndPos := FPos;
end;

function TGpCssTokenizer.TokenizeAll: TGpCssTokenList;
var
  T: TGpCssToken;
begin
  Result := nil;
  repeat
    T := Next;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
  until T.Kind = gpCssEof;
end;

class function TGpCss.Tokenize(const ASource: string): TGpCssTokenList;
var
  Tk: TGpCssTokenizer;
begin
  Tk := TGpCssTokenizer.Create(ASource);
  try
    Result := Tk.TokenizeAll;
  finally
    Tk.Free;
  end;
end;

// ---------- token serialization ----------

class function TGpCss.EscapeIdentifier(const AIdent: string): string;
var
  Code: Integer;
  C: Char;

  procedure AppendEscapedCode;
  begin
    Result := Result + '\' + AsciiLower(IntToHex(Code, 0)) + ' ';
  end;

begin
  Result := '';
  for var I := 1 to Length(AIdent) do
  begin
    C := AIdent[I];
    Code := Ord(C);
    if Code = 0 then
      Result := Result + #$FFFD
    else if ((Code >= 1) and (Code <= 31)) or (Code = 127) then
      AppendEscapedCode
    else if IsDigit(C) and ((I = 1) or ((I = 2) and (AIdent[1] = '-'))) then
      AppendEscapedCode
    else if (C = '-') and (Length(AIdent) = 1) then
      Result := '\-'
    else if IsNameChar(C) then
      Result := Result + C
    else
      Result := Result + '\' + C;
  end;
end;

class function TGpCss.SerializeToken(const T: TGpCssToken): string;
var
  I: Integer;
begin
  case T.Kind of
    gpCssEof:
      Result := '';
    gpCssIdent:
      Result := EscapeIdentifier(T.Value);
    gpCssFunction:
      Result := T.Value + '(';
    gpCssAtKeyword:
      Result := '@' + T.Value;
    gpCssHash:
      Result := '#' + T.Value;
    gpCssString, gpCssBadString:
      begin
        Result := '"';
        for I := 1 to Length(T.Value) do
        begin
          var Ch := T.Value[I];
          if (Ch = '"') or (Ch = '\') then
            Result := Result + '\' + Ch
          else if Ch = #10 then
            Result := Result + '\A '
          else
            Result := Result + Ch;
        end;
        Result := Result + '"';
      end;
    gpCssUrl, gpCssBadUrl:
      begin
        var UrlString := T;
        UrlString.Kind := gpCssString;
        Result := 'url(' + SerializeToken(UrlString) + ')';
      end;
    gpCssNumber:
      Result := T.Repr;
    gpCssPercentage:
      Result := T.Repr + '%';
    gpCssDimension:
      Result := T.Repr + T.UnitName;
    gpCssWhitespace:
      Result := ' ';
    gpCssCdo:
      Result := '<!--';
    gpCssCdc:
      Result := '-->';
    gpCssColon:
      Result := ':';
    gpCssSemicolon:
      Result := ';';
    gpCssComma:
      Result := ',';
    gpCssOpenSquare:
      Result := '[';
    gpCssCloseSquare:
      Result := ']';
    gpCssOpenParen:
      Result := '(';
    gpCssCloseParen:
      Result := ')';
    gpCssOpenBrace:
      Result := '{';
    gpCssCloseBrace:
      Result := '}';
    gpCssDelim:
      Result := T.Value;
    gpCssUnicodeRange:
      begin
        Result := 'U+' + IntToHex(T.RangeStart, 1);
        if T.RangeEnd <> T.RangeStart then
          Result := Result + '-' + IntToHex(T.RangeEnd, 1);
      end;
  else
    Result := '';
  end;
end;

class function TGpCss.SerializeTokens(const ATokens: TGpCssTokenList): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(ATokens) do
    Result := Result + SerializeToken(ATokens[I]);
end;

// ---------- specificity ----------

class function TGpCssSpecificity.Create(const AA, AB, AC: Integer): TGpCssSpecificity;
begin
  Result := Default(TGpCssSpecificity);
  Result.A := AA;
  Result.B := AB;
  Result.C := AC;
end;

function TGpCssSpecificity.Compare(const Other: TGpCssSpecificity): Integer;
begin
  if A <> Other.A then
    Exit(Ord(A > Other.A) - Ord(A < Other.A));
  if B <> Other.B then
    Exit(Ord(B > Other.B) - Ord(B < Other.B));
  if C <> Other.C then
    Exit(Ord(C > Other.C) - Ord(C < Other.C));
  Result := 0;
end;

class operator TGpCssSpecificity.Equal(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) = 0;
end;

class operator TGpCssSpecificity.NotEqual(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) <> 0;
end;

class operator TGpCssSpecificity.LessThan(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) < 0;
end;

class operator TGpCssSpecificity.LessThanOrEqual(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) <= 0;
end;

class operator TGpCssSpecificity.GreaterThan(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) > 0;
end;

class operator TGpCssSpecificity.GreaterThanOrEqual(const L, R: TGpCssSpecificity): Boolean;
begin
  Result := L.Compare(R) >= 0;
end;

// ---------- rule classes ----------

constructor TGpCssRule.Create(const AKind: TGpCssRuleKind);
begin
  inherited Create;
  FKind := AKind;
end;

function TGpCssRule.SelectorNamespaces: TArray<TGpCssNamespace>;
begin
  var Rule := Self;
  while Rule <> nil do
  begin
    if Rule.FImported then
      Exit(Rule.FImportNamespaces);
    Rule := Rule.FParentRule;
  end;
  if FParentSheet <> nil then
    Exit(FParentSheet.FNamespaces);
  Result := nil;
end;

constructor TGpCssStyleRule.Create(const ASelectorText: string; const ADeclarations: TGpCssDeclarationList);
begin
  inherited Create(gpCssRuleStyle);
  FSelectorText := ASelectorText;
  FDeclarations := ADeclarations;
  UpdateSelectors;
  FNestedRules := TGpCssRuleList.Create(True);
  FStyleDecl := nil;
  FStyleMap := nil;
end;

constructor TGpCssAtRule.Create(const AName, APrelude: string);
begin
  inherited Create(gpCssRuleAt);
  FName := AsciiLower(AName);
  FPrelude := APrelude;
  if FName = 'namespace' then
    FValidNamespacePrelude := ParseNamespacePrelude(TGpCss.Tokenize(APrelude), FNamespace);
  FRawBlock := '';
  FHasBlock := False;
  FDeclarations := nil;
  FNestedRules := TGpCssRuleList.Create(True);
end;

destructor TGpCssAtRule.Destroy;
begin
  FreeAndNil(FStyleDecl);
  FreeAndNil(FMediaList);
  FreeAndNil(FQueryList);
  FNestedRules.Free;
  inherited Destroy;
end;

constructor TGpCssStyleSheet.Create;
begin
  inherited Create;
  FRules := TGpCssRuleList.Create(True);
  FOrigin := gpCssOriginAuthor; // enum zero is UA: set explicitly (32.a)
end;

destructor TGpCssStyleSheet.Destroy;
begin
  FreeAndNil(FMediaList);
  FRules.Free;
  inherited Destroy;
end;

class function TGpCssStyleSheet.Parse(const ASource: string): TGpCssStyleSheet;
begin
  Result := TGpCss.ParseStyleSheet(ASource);
end;

function TGpCssStyleSheet.InsertRule(const ARuleText: string; AIndex: Integer): Integer;
var
  Parsed: TGpCssStyleSheet;
  Rule: TGpCssRule;
begin
  Result := -1;
  Parsed := TGpCss.ParseStyleSheet(ARuleText);
  try
    if Parsed.FRules.Count = 0 then
      Exit;
    Rule := Parsed.FRules.Extract(Parsed.FRules[0]);
  finally
    Parsed.Free;
  end;
  if Rule = nil then
    Exit;
  if AIndex < 0 then
    AIndex := FRules.Count;
  if AIndex > FRules.Count then
    AIndex := FRules.Count;
  FRules.Insert(AIndex, Rule);
  CollectNamespaces(Self);
  LinkSheetParents(Self);
  BumpCssSerial;
  Result := AIndex;
end;

procedure TGpCssStyleSheet.DeleteRule(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < FRules.Count) then
  begin
    FRules.Delete(AIndex);
    CollectNamespaces(Self);
    LinkSheetParents(Self);
    BumpCssSerial;
  end;
end;

procedure TGpCssStyleSheet.ReplaceSync(const AText: string);
var
  Parsed: TGpCssStyleSheet;
begin
  Parsed := TGpCss.ParseStyleSheet(AText);
  FreeAndNil(FRules);
  FRules := Parsed.FRules;
  Parsed.FRules := nil;
  Parsed.Free;
  FSource := AText;
  CollectNamespaces(Self);
  LinkSheetParents(Self);
  BumpCssSerial;
end;

destructor TGpCssStyleRule.Destroy;
begin
  FreeAndNil(FStyleDecl);
  FreeAndNil(FStyleMap);
  FreeStyleMapValues;
  FreeAndNil(FNestedRules);
  inherited Destroy;
end;

function TGpCssStyleRule.GetStyle: TGpCSSStyleDeclaration;
begin
  if FStyleDecl = nil then
    FStyleDecl := TGpCssRuleStyleDeclaration.Create(Self);
  Result := FStyleDecl;
end;

procedure TGpCssStyleRule.SetSelectorText(const AValue: string);
begin
  FSelectorText := AValue;
  UpdateSelectors;
  BumpCssSerial;
end;

procedure TGpCssAtRule.SetPreludeTokens(const ATokens: TGpCssTokenList);
begin
  FPrelude := TGpCss.SerializeTokens(ATokens);
  if FName = 'namespace' then
    FValidNamespacePrelude := ParseNamespacePrelude(ATokens, FNamespace);
end;

procedure TGpCssStyleRule.UpdateSelectors;
begin
  FSelectors := ParseSelectors(FSelectorText, SelectorNamespaces);
  FInvalidSelector := Length(FSelectors) = 0;
end;

constructor TGpCssRuleStyleDeclaration.Create(ARule: TGpCssStyleRule);
begin
  inherited Create(nil);
  FRule := ARule;
end;

function TGpCssRuleStyleDeclaration.ReadText: string;
begin
  if FRule = nil then
    Result := ''
  else
    Result := TGpCss.SerializeDeclarations(FRule.FDeclarations);
end;

procedure TGpCssRuleStyleDeclaration.WriteText(const AText: string);
begin
  if FRule <> nil then
  begin
    FRule.FDeclarations := TGpCss.ParseDeclarations(AText);
    BumpCssSerial;
  end;
end;

function TGpCssRuleStyleDeclaration.GetParentRule: TObject;
begin
  Result := FRule;
end;

constructor TGpCssAtRuleStyleDeclaration.Create(ARule: TGpCssAtRule);
begin
  inherited Create(nil);
  FRule := ARule;
end;

function TGpCssAtRuleStyleDeclaration.ReadText: string;
begin
  if FRule = nil then
    Result := ''
  else
    Result := TGpCss.SerializeDeclarations(FRule.FDeclarations);
end;

procedure TGpCssAtRuleStyleDeclaration.WriteText(const AText: string);
begin
  if FRule <> nil then
  begin
    FRule.FDeclarations := TGpCss.ParseDeclarations(AText);
    FRule.FRawBlock := ''; // force cssText reserialization from declarations
    BumpCssSerial;
  end;
end;

function TGpCssAtRuleStyleDeclaration.GetParentRule: TObject;
begin
  Result := FRule;
end;

// ---------- CSSOM rule surface (W4) ----------

function FirstPreludeToken(const APrelude: string): string;
var
  T: TGpCssToken;
begin
  Result := '';
  for T in TGpCss.Tokenize(APrelude) do
  begin
    if T.Kind = gpCssWhitespace then
      Continue;
    if (T.Kind = gpCssIdent) or (T.Kind = gpCssString) or (T.Kind = gpCssUrl) then
      Exit(T.Value);
    Exit('');
  end;
end;

function SerializeCssRuleText(const ARule: TGpCssRule): string;
var
  SR: TGpCssStyleRule;
  AR: TGpCssAtRule;
  I: Integer;
  Inner: string;
begin
  Result := '';
  if ARule = nil then
    Exit;
  if ARule.Kind = gpCssRuleStyle then
  begin
    SR := TGpCssStyleRule(ARule);
    Inner := TGpCss.SerializeDeclarations(SR.FDeclarations);
    for I := 0 to SR.FNestedRules.Count - 1 do
    begin
      if Inner <> '' then
        Inner := Inner + ' ';
      Inner := Inner + SerializeCssRuleText(SR.FNestedRules[I]);
    end;
    Result := SR.FSelectorText + ' {' + Inner + '}';
  end
  else
  begin
    AR := TGpCssAtRule(ARule);
    Result := '@' + AR.FName;
    if AR.FPrelude <> '' then
      Result := Result + ' ' + AR.FPrelude;
    if AR.FHasBlock then
    begin
      if AR.FRawBlock <> '' then
        Inner := AR.FRawBlock
      else
      begin
        Inner := TGpCss.SerializeDeclarations(AR.FDeclarations);
        for I := 0 to AR.FNestedRules.Count - 1 do
        begin
          if Inner <> '' then
            Inner := Inner + ' ';
          Inner := Inner + SerializeCssRuleText(AR.FNestedRules[I]);
        end;
      end;
      Result := Result + ' {' + Inner + '}';
    end
    else
      Result := Result + ';';
  end;
end;

procedure LinkRuleParents(const ARule: TGpCssRule; const AParentRule: TGpCssRule;
  const ASheet: TGpCssStyleSheet);
var
  I: Integer;
  List: TGpCssRuleList;
begin
  if ARule = nil then
    Exit;
  ARule.FParentRule := AParentRule;
  ARule.FParentSheet := ASheet;
  if ARule.Kind = gpCssRuleStyle then
  begin
    TGpCssStyleRule(ARule).UpdateSelectors;
    List := TGpCssStyleRule(ARule).FNestedRules;
  end
  else
    List := TGpCssAtRule(ARule).FNestedRules;
  if List <> nil then
    for I := 0 to List.Count - 1 do
      LinkRuleParents(List[I], ARule, ASheet);
end;

procedure LinkSheetParents(const ASheet: TGpCssStyleSheet);
var
  I: Integer;
begin
  if ASheet = nil then
    Exit;
  for I := 0 to ASheet.FRules.Count - 1 do
    LinkRuleParents(ASheet.FRules[I], nil, ASheet);
end;

function InsertParsedRuleInto(const AList: TGpCssRuleList; const AText: string;
  AIndex: Integer; const AParentRule: TGpCssRule; const ASheet: TGpCssStyleSheet): Integer;
var
  Parsed: TGpCssStyleSheet;
  Rule: TGpCssRule;
begin
  Result := -1;
  if AList = nil then
    Exit;
  Parsed := TGpCss.ParseStyleSheet(AText);
  try
    if Parsed.FRules.Count = 0 then
      Exit;
    Rule := Parsed.FRules.Extract(Parsed.FRules[0]);
  finally
    Parsed.Free;
  end;
  if Rule = nil then
    Exit;
  if AIndex < 0 then
    AIndex := AList.Count;
  if AIndex > AList.Count then
    AIndex := AList.Count;
  AList.Insert(AIndex, Rule);
  LinkRuleParents(Rule, AParentRule, ASheet);
  BumpCssSerial;
  Result := AIndex;
end;

procedure DeleteRuleFromList(const AList: TGpCssRuleList; AIndex: Integer);
begin
  if (AList <> nil) and (AIndex >= 0) and (AIndex < AList.Count) then
  begin
    AList.Delete(AIndex);
    BumpCssSerial;
  end;
end;

// TGpCssRule CSSOM

function TGpCssRule.CssomTypeWord: Word;
begin
  if FKind = gpCssRuleStyle then
    Result := 1 // STYLE_RULE
  else
    Result := 0;
end;

procedure TGpCssRule.CopyFromParsed(const AParsed: TGpCssRule);
begin
  // base: nothing shared to copy
end;

function TGpCssRule.GetCssText: string;
begin
  Result := SerializeCssRuleText(Self);
end;

procedure TGpCssRule.SetCssText(const AValue: string);
var
  Parsed: TGpCssStyleSheet;
  NewRule: TGpCssRule;
  Ok: Boolean;
begin
  Parsed := TGpCss.ParseStyleSheet(AValue);
  try
    if Parsed.FRules.Count = 0 then
      Exit;
    NewRule := Parsed.FRules[0];
    Ok := False;
    if (Kind = gpCssRuleStyle) and (NewRule.Kind = gpCssRuleStyle) then
    begin
      CopyFromParsed(NewRule);
      Ok := True;
    end
    else if (Kind = gpCssRuleAt) and (NewRule.Kind = gpCssRuleAt) and
      SameText(TGpCssAtRule(NewRule).FName, TGpCssAtRule(Self).FName) then
    begin
      CopyFromParsed(NewRule);
      Ok := True;
    end;
    if Ok then
    begin
      if (FParentSheet <> nil) and (FParentRule = nil) and (Kind = gpCssRuleAt) then
      begin
        CollectNamespaces(FParentSheet);
        LinkSheetParents(FParentSheet);
      end
      else
        LinkRuleParents(Self, FParentRule, FParentSheet);
      BumpCssSerial;
    end;
  finally
    Parsed.Free;
  end;
end;

procedure TGpCssRule.SetParentRule(const AParent: TGpCssRule);
begin
  FParentRule := AParent;
end;

procedure TGpCssRule.SetParentSheet(const ASheet: TGpCssStyleSheet);
begin
  FParentSheet := ASheet;
end;

// TGpCssStyleRule CSSOM

function TGpCssStyleRule.CssomTypeWord: Word;
var
  P: TGpCssRule;
  PN: string;
begin
  Result := 1; // STYLE_RULE
  P := ParentRule;
  if P <> nil then
  begin
    PN := AsciiLower(TGpCssAtRule(P).FName);
    if (PN = 'keyframes') or ((System.Length(PN) >= 10) and (Copy(PN, System.Length(PN) - 8, 9) = 'keyframes')) then
      Result := 8; // KEYFRAME_RULE: blocks inside @keyframes
  end;
end;

procedure TGpCssStyleRule.CopyFromParsed(const AParsed: TGpCssRule);
var
  Other: TGpCssStyleRule;
begin
  if not (AParsed is TGpCssStyleRule) then
    Exit;
  Other := TGpCssStyleRule(AParsed);
  FSelectorText := Other.FSelectorText;
  FSelectors := Other.FSelectors;
  FDeclarations := Other.FDeclarations;
  FInvalidSelector := Other.FInvalidSelector;
  FNestedRules.Free;
  FNestedRules := Other.FNestedRules;
  Other.FNestedRules := nil;
  FreeAndNil(FStyleMap); // declarations changed; repopulate on next read
  FreeStyleMapValues;
end;

function TGpCssStyleRule.GetKeyText: string;
begin
  Result := FSelectorText;
end;

procedure TGpCssStyleRule.SetKeyText(const AValue: string);
begin
  SetSelectorText(AValue);
end;

procedure TGpCssStyleRule.FreeStyleMapValues;
var
  V: TObject;
begin
  for V in FStyleMapValues do
    V.Free;
  FStyleMapValues := nil;
end;

function TGpCssStyleRule.GetStyleMap: TObject;
var
  Map: TGpStylePropertyMap;
  Decl: TGpCssDeclaration;
  Value: TGpCSSStyleValue;
  Values: TArray<TObject>;
begin
  if FStyleMap = nil then
  begin
    Map := TGpStylePropertyMap.Create;
    for Decl in FDeclarations do
    begin
      Value := TGpCSSStyleValue.Parse(Decl.Name, Decl.Value);
      if Value <> nil then
      begin
        SetLength(FStyleMapValues, Length(FStyleMapValues) + 1);
        FStyleMapValues[High(FStyleMapValues)] := Value;
        Values := TArray<TObject>.Create(Value);
        Map.SetValue(Decl.Name, Values);
      end;
    end;
    FStyleMap := Map;
  end;
  Result := FStyleMap;
end;

function TGpCssStyleRule.InsertRule(const ARuleText: string; AIndex: Integer): Integer;
begin
  Result := InsertParsedRuleInto(FNestedRules, ARuleText, AIndex, Self, FParentSheet);
end;

procedure TGpCssStyleRule.DeleteRule(AIndex: Integer);
begin
  DeleteRuleFromList(FNestedRules, AIndex);
end;

// TGpCssAtRule CSSOM

function TGpCssAtRule.CssomTypeWord: Word;
var
  N: string;
begin
  N := AsciiLower(FName);
  if N = 'import' then
    Result := 3 // IMPORT_RULE
  else if N = 'media' then
    Result := 4 // MEDIA_RULE
  else if N = 'font-face' then
    Result := 5 // FONT_FACE_RULE
  else if N = 'page' then
    Result := 6 // PAGE_RULE
  else if (N = 'keyframes') or ((System.Length(N) >= 10) and (Copy(N, System.Length(N) - 8, 9) = 'keyframes')) then
    Result := 7 // KEYFRAMES_RULE
  else if N = 'namespace' then
    Result := 10 // NAMESPACE_RULE
  else if N = 'supports' then
    Result := 12 // SUPPORTS_RULE
  else if N = 'font-feature-values' then
    Result := 14 // FONT_FEATURE_VALUES_RULE
  else
    Result := 0; // no legacy constant staged for newer at-rules
end;

procedure TGpCssAtRule.CopyFromParsed(const AParsed: TGpCssRule);
var
  Other: TGpCssAtRule;
begin
  if not (AParsed is TGpCssAtRule) then
    Exit;
  Other := TGpCssAtRule(AParsed);
  FPrelude := Other.FPrelude;
  FNamespace := Other.FNamespace;
  FValidNamespacePrelude := Other.FValidNamespacePrelude;
  FRawBlock := Other.FRawBlock;
  FHasBlock := Other.FHasBlock;
  FDeclarations := Other.FDeclarations;
  FNestedRules.Free;
  FNestedRules := Other.FNestedRules;
  Other.FNestedRules := nil;
end;

function TGpCssAtRule.GetStyle: TGpCSSStyleDeclaration;
begin
  if FStyleDecl = nil then
    FStyleDecl := TGpCssAtRuleStyleDeclaration.Create(Self);
  Result := FStyleDecl;
end;

function TGpCssAtRule.GetMedia: TGpMediaList;
begin
  if FMediaList = nil then
    FMediaList := TGpMediaList.ForAtRule(Self);
  Result := FMediaList;
end;

function TGpCssAtRule.GetQuery: TGpMediaList;
begin
  if FQueryList = nil then
    FQueryList := TGpMediaList.ForAtRule(Self, True);
  Result := FQueryList;
end;

function TGpCssAtRule.GetCssomName: string;
var
  PN: string;
begin
  Result := '';
  if (FName = 'layer') or (FName = 'font-palette-values') or
    (FName = 'custom-media') or (FName = 'position-try') then
    Result := FirstPreludeToken(FPrelude)
  else if (FName = 'keyframes') or ((System.Length(FName) >= 10) and (Copy(FName, System.Length(FName) - 8, 9) = 'keyframes')) then
    Result := UnquoteCssString(Trim(AnimationName))
  else if FName = 'property' then
    Result := PropertyRuleName
  else if FName = 'page' then
    Result := Trim(FPrelude)
  else if ParentRule <> nil then
  begin
    PN := AsciiLower(TGpCssAtRule(ParentRule).FName);
    if PN = 'page' then
      Result := FName; // margin-rule name (@top-center etc.)
  end;
end;

function TGpCssAtRule.GetHref: string;
var
  Target, LayerName, SupportsCond, Media: string;
  LayerPresent, LayerAnonymous: Boolean;
begin
  Result := '';
  if FName <> 'import' then
    Exit;
  ParseImportPrelude(FPrelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
  Result := Target;
end;

function TGpCssAtRule.GetLayerName: string;
var
  Target, LayerName, SupportsCond, Media: string;
  LayerPresent, LayerAnonymous: Boolean;
begin
  Result := '';
  if FName <> 'import' then
    Exit;
  ParseImportPrelude(FPrelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
  Result := LayerName;
end;

function TGpCssAtRule.GetSupportsText: string;
var
  Target, LayerName, SupportsCond, Media: string;
  LayerPresent, LayerAnonymous: Boolean;
begin
  Result := '';
  if FName <> 'import' then
    Exit;
  ParseImportPrelude(FPrelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
  Result := SupportsCond;
end;

procedure TGpCssAtRule.SetLinkedSheet(const ASheet: TGpCssStyleSheet);
begin
  FLinkedSheet := ASheet;
  if (ASheet <> nil) and (FParentSheet <> nil) and (ASheet.ParentStyleSheet = nil) then
    ASheet.SetParentStyleSheet(FParentSheet);
end;

function TGpCssAtRule.GetConditionText: string;
begin
  Result := FPrelude;
end;

procedure TGpCssAtRule.SetConditionText(const AValue: string);
begin
  FPrelude := AValue;
  BumpCssSerial;
end;

function TGpCssAtRule.GetSelectorText: string;
begin
  Result := FPrelude;
end;

procedure TGpCssAtRule.SetSelectorText(const AValue: string);
begin
  FPrelude := AValue;
  BumpCssSerial;
end;

function TGpCssAtRule.GetFontFamily: string;
begin
  Result := UnquoteCssString(FirstPreludeToken(FPrelude));
end;

procedure TGpCssAtRule.SetFontFamily(const AValue: string);
begin
  FPrelude := AValue;
  BumpCssSerial;
end;

function TGpCssAtRule.GetValueText: string;
begin
  Result := FRawBlock;
end;

procedure TGpCssAtRule.SetValueText(const AValue: string);
begin
  FRawBlock := AValue;
  FDeclarations := TGpCss.ParseDeclarations(AValue);
  BumpCssSerial;
end;

function TGpCssAtRule.GetBasePalette: string;
begin
  Result := DescriptorValue('base-palette');
end;

function TGpCssAtRule.GetOverrideColors: string;
begin
  Result := DescriptorValue('override-colors');
end;

function TGpCssAtRule.GetContainerName: string;
var
  S: string;
begin
  S := Trim(FPrelude);
  Result := '';
  if (S <> '') and (S[1] <> '(') then
    Result := FirstPreludeToken(S);
end;

function TGpCssAtRule.GetContainerQuery: string;
var
  N: string;
  P: Integer;
begin
  Result := Trim(FPrelude);
  N := GetContainerName;
  if N <> '' then
  begin
    P := Pos(N, FPrelude);
    if P > 0 then
      Result := Trim(Copy(FPrelude, P + System.Length(N), MaxInt));
  end;
end;

function TGpCssAtRule.GetConditions: TArray<TGpCssContainerCondition>;
begin
  Result := nil;
  if Trim(FPrelude) = '' then
    Exit;
  SetLength(Result, 1);
  Result[0].Name := GetContainerName;
  Result[0].Query := GetContainerQuery;
end;

function TGpCssAtRule.GetNamespaceURI: string;
begin
  Result := '';
  if FValidNamespacePrelude and not FHasBlock then
    Result := FNamespace.Url;
end;

function TGpCssAtRule.GetPrefix: string;
begin
  Result := '';
  if FValidNamespacePrelude and not FHasBlock then
    Result := FNamespace.Prefix;
end;

function TGpCssAtRule.GetSyntax: string;
begin
  Result := UnquoteCssString(Trim(DescriptorValue('syntax')));
end;

function TGpCssAtRule.GetInherits: Boolean;
begin
  Result := SameText(Trim(DescriptorValue('inherits')), 'true');
end;

function TGpCssAtRule.GetInitialValue: string;
begin
  Result := DescriptorValue('initial-value');
end;

function TGpCssAtRule.GetNavigation: string;
begin
  Result := DescriptorValue('navigation');
end;

function TGpCssAtRule.GetLength: Integer;
begin
  Result := FNestedRules.Count;
end;

function TGpCssAtRule.Item(AIndex: Integer): TGpCssRule;
begin
  if (AIndex >= 0) and (AIndex < FNestedRules.Count) then
    Result := FNestedRules[AIndex]
  else
    Result := nil;
end;

function TGpCssAtRule.InsertRule(const ARuleText: string; AIndex: Integer): Integer;
begin
  Result := InsertParsedRuleInto(FNestedRules, ARuleText, AIndex, Self, FParentSheet);
  if Result >= 0 then
    FRawBlock := '';
end;

procedure TGpCssAtRule.DeleteRule(AIndex: Integer);
begin
  DeleteRuleFromList(FNestedRules, AIndex);
  FRawBlock := '';
end;

procedure TGpCssAtRule.AppendRule(const ARuleText: string);
begin
  if InsertRule(ARuleText, -1) >= 0 then
    FRawBlock := '';
end;

function KeyTextMatches(const ARule: TGpCssRule; const ASelect: string): Boolean;
var
  SR: TGpCssStyleRule;
  Parts: TArray<string>;
  Part: string;
begin
  Result := False;
  if (ARule = nil) or (ARule.Kind <> gpCssRuleStyle) then
    Exit;
  SR := TGpCssStyleRule(ARule);
  if SameText(Trim(SR.SelectorText), Trim(ASelect)) then
    Exit(True);
  Parts := SplitTopLevelChar(Trim(SR.SelectorText), ',');
  for Part in Parts do
    if SameText(Trim(Part), Trim(ASelect)) then
      Exit(True);
end;

function TGpCssAtRule.FindRule(const ASelect: string): TGpCssRule;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FNestedRules.Count - 1 do
    if KeyTextMatches(FNestedRules[I], ASelect) then
      Exit(FNestedRules[I]);
end;

procedure TGpCssAtRule.DeleteRule(const ASelect: string);
var
  I: Integer;
begin
  for I := 0 to FNestedRules.Count - 1 do
    if KeyTextMatches(FNestedRules[I], ASelect) then
    begin
      DeleteRuleFromList(FNestedRules, I);
      FRawBlock := '';
      Exit;
    end;
end;

function TGpCssAtRule.GetNameList: TArray<string>;
var
  Parts: TArray<string>;
  Part, T: string;
begin
  Result := nil;
  Parts := SplitTopLevelChar(FPrelude, ',');
  for Part in Parts do
  begin
    T := Trim(Part);
    if T <> '' then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := T;
    end;
  end;
end;

procedure SplitScopePrelude(const APrelude: string; out AStart, AEnd: string);
var
  I, N, Depth: Integer;
begin
  AStart := Trim(APrelude);
  AEnd := '';
  N := System.Length(APrelude);
  Depth := 0;
  I := 1;
  while I + 3 <= N do
  begin
    if APrelude[I] = '(' then
      Inc(Depth)
    else if APrelude[I] = ')' then
      Dec(Depth)
    else if (Depth = 0) and (APrelude[I] <= ' ') and
      SameText(Copy(APrelude, I + 1, 2), 'to') and (APrelude[I + 3] <= ' ') then
    begin
      AStart := Trim(Copy(APrelude, 1, I - 1));
      AEnd := Trim(Copy(APrelude, I + 4, MaxInt));
      Exit;
    end;
    Inc(I);
  end;
end;

function TGpCssAtRule.GetScopeStart: string;
var
  S, E: string;
begin
  SplitScopePrelude(FPrelude, S, E);
  Result := S;
end;

function TGpCssAtRule.GetScopeEnd: string;
var
  S, E: string;
begin
  SplitScopePrelude(FPrelude, S, E);
  Result := E;
end;

function TGpCssAtRule.GetTypes: TArray<string>;
var
  Parts: TArray<string>;
  Part, T: string;
begin
  Result := nil;
  Parts := SplitTopLevelChar(DescriptorValue('types'), ',');
  for Part in Parts do
  begin
    T := Trim(Part);
    if T <> '' then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := T;
    end;
  end;
end;

// TGpMediaList (W4)

function ParseMediaItems(const AText: string): TArray<string>;
var
  Parts: TArray<string>;
  Part, T: string;
begin
  Result := nil;
  Parts := SplitTopLevelChar(AText, ',');
  for Part in Parts do
  begin
    T := Trim(Part);
    if T <> '' then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := T;
    end;
  end;
end;

function JoinMediaItems(const AItems: TArray<string>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AItems) do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + AItems[I];
  end;
end;

function AtRuleMediaText(const ARule: TGpCssAtRule; AQueryMode: Boolean): string;
var
  Target, LayerName, SupportsCond, Media: string;
  LayerPresent, LayerAnonymous: Boolean;
  First: string;
  P: Integer;
begin
  Result := '';
  if ARule = nil then
    Exit;
  if AQueryMode then
  begin
    First := FirstPreludeToken(ARule.FPrelude);
    Result := Trim(ARule.FPrelude);
    if First <> '' then
    begin
      P := Pos(First, ARule.FPrelude);
      if P > 0 then
        Result := Trim(Copy(ARule.FPrelude, P + System.Length(First), MaxInt));
    end;
  end
  else if SameText(ARule.FName, 'import') then
  begin
    ParseImportPrelude(ARule.FPrelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
    Result := Media;
  end
  else
    Result := ARule.FPrelude;
end;

constructor TGpMediaList.Create(const AText: string);
begin
  inherited Create;
  FItems := ParseMediaItems(AText);
end;

destructor TGpMediaList.Destroy;
begin
  inherited Destroy;
end;

class function TGpMediaList.ForSheet(const ASheet: TGpCssStyleSheet): TGpMediaList;
begin
  Result := TGpMediaList.Create('');
  Result.FOwnerSheet := ASheet;
  Result.RefreshFromOwner;
end;

class function TGpMediaList.ForAtRule(const ARule: TGpCssAtRule; const AAsQuery: Boolean): TGpMediaList;
begin
  Result := TGpMediaList.Create('');
  Result.FOwnerRule := ARule;
  Result.FQueryMode := AAsQuery;
  Result.RefreshFromOwner;
end;

procedure TGpMediaList.RefreshFromOwner;
begin
  if FOwnerSheet <> nil then
    FItems := ParseMediaItems(FOwnerSheet.FMediaText)
  else if FOwnerRule <> nil then
    FItems := ParseMediaItems(AtRuleMediaText(FOwnerRule, FQueryMode));
end;

procedure TGpMediaList.WriteBackToOwner;
var
  Text: string;
  Target, LayerName, SupportsCond, Media: string;
  LayerPresent, LayerAnonymous: Boolean;
  First: string;
begin
  Text := JoinMediaItems(FItems);
  if FOwnerSheet <> nil then
  begin
    FOwnerSheet.FMediaText := Text;
    BumpCssSerial;
  end
  else if FOwnerRule <> nil then
  begin
    if FQueryMode then
    begin
      First := FirstPreludeToken(FOwnerRule.FPrelude);
      if Text <> '' then
        FOwnerRule.FPrelude := First + ' ' + Text
      else
        FOwnerRule.FPrelude := First;
    end
    else if SameText(FOwnerRule.FName, 'import') then
    begin
      ParseImportPrelude(FOwnerRule.FPrelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
      FOwnerRule.FPrelude := '"' + Target + '"';
      if Text <> '' then
        FOwnerRule.FPrelude := FOwnerRule.FPrelude + ' ' + Text;
    end
    else
      FOwnerRule.FPrelude := Text;
    BumpCssSerial;
  end;
end;

function TGpMediaList.GetMediaText: string;
begin
  if (FOwnerSheet <> nil) or (FOwnerRule <> nil) then
    RefreshFromOwner;
  Result := JoinMediaItems(FItems);
end;

procedure TGpMediaList.SetMediaText(const AValue: string);
begin
  FItems := ParseMediaItems(AValue);
  WriteBackToOwner;
end;

function TGpMediaList.GetLength: Integer;
begin
  if (FOwnerSheet <> nil) or (FOwnerRule <> nil) then
    RefreshFromOwner;
  Result := System.Length(FItems);
end;

function TGpMediaList.Item(AIndex: Integer): string;
begin
  if (FOwnerSheet <> nil) or (FOwnerRule <> nil) then
    RefreshFromOwner;
  if (AIndex >= 0) and (AIndex < System.Length(FItems)) then
    Result := FItems[AIndex]
  else
    Result := '';
end;

procedure TGpMediaList.AppendMedium(const AMedium: string);
var
  M: string;
  I: Integer;
begin
  M := Trim(AMedium);
  if M = '' then
    Exit;
  if (FOwnerSheet <> nil) or (FOwnerRule <> nil) then
    RefreshFromOwner;
  for I := 0 to High(FItems) do
    if SameText(FItems[I], M) then
      Exit;
  SetLength(FItems, System.Length(FItems) + 1);
  FItems[High(FItems)] := M;
  WriteBackToOwner;
end;

procedure TGpMediaList.DeleteMedium(const AMedium: string);
var
  M: string;
  I, J: Integer;
begin
  M := Trim(AMedium);
  if (FOwnerSheet <> nil) or (FOwnerRule <> nil) then
    RefreshFromOwner;
  for I := 0 to High(FItems) do
    if SameText(FItems[I], M) then
    begin
      for J := I to High(FItems) - 1 do
        FItems[J] := FItems[J + 1];
      SetLength(FItems, System.Length(FItems) - 1);
      WriteBackToOwner;
      Exit;
    end;
end;

// TGpCssStyleSheet CSSOM (W4)

class function TGpCssStyleSheetInit.Default: TGpCssStyleSheetInit;
begin
  Result.Media := '';
  Result.Disabled := False;
  Result.BaseURL := '';
end;

class function TGpCssStyleSheet.CreateWithInit(const AInit: TGpCssStyleSheetInit): TGpCssStyleSheet;
begin
  Result := TGpCssStyleSheet.Create;
  Result.FMediaText := AInit.Media;
  Result.FDisabled := AInit.Disabled;
  Result.FHref := AInit.BaseURL;
end;

function TGpCssStyleSheet.GetSheetType: string;
begin
  Result := 'text/css';
end;

function TGpCssStyleSheet.GetMedia: TGpMediaList;
begin
  if FMediaList = nil then
    FMediaList := TGpMediaList.ForSheet(Self);
  Result := FMediaList;
end;

procedure TGpCssStyleSheet.SetOwnerNode(const ANode: TGpNode);
begin
  FOwnerNode := ANode;
end;

procedure TGpCssStyleSheet.SetParentStyleSheet(const ASheet: TGpCssStyleSheet);
begin
  FParentSheet := ASheet;
end;

procedure TGpCssStyleSheet.SetOwnerRule(const ARule: TGpCssRule);
begin
  FOwnerRule := ARule;
end;

function TGpCssStyleSheet.Replace(const AText: string): TGpPromise<TGpCssStyleSheet>;
begin
  ReplaceSync(AText);
  Result := TGpPromise<TGpCssStyleSheet>.Resolved(Self);
end;

procedure TGpCssStyleSheet.RemoveRule(AIndex: Integer);
begin
  DeleteRule(AIndex);
end;

function TGpCssStyleSheet.AddRule(const ASelector: string; const AStyle: string; AIndex: Integer): Integer;
begin
  Result := InsertRule(ASelector + '{' + AStyle + '}', AIndex);
end;

// TGpCssFontFaceDescriptors / TGpPropertyDefinition defaults (W4)

class function TGpCssFontFaceDescriptors.Default: TGpCssFontFaceDescriptors;
begin
  Result.Style := 'normal';
  Result.Weight := 'normal';
  Result.Width := '';
  Result.Stretch := 'normal';
  Result.UnicodeRange := 'U+0-10FFFF';
  Result.Variant := 'normal';
  Result.FeatureSettings := 'normal';
  Result.VariationSettings := 'normal';
  Result.Display := 'auto';
  Result.AscentOverride := 'normal';
  Result.DescentOverride := 'normal';
  Result.LineGapOverride := 'normal';
  Result.SizeAdjust := '100%';
end;

class function TGpPropertyDefinition.Default: TGpPropertyDefinition;
begin
  Result.Name := '';
  Result.Syntax := '*';
  Result.Inherits := False;
  Result.InitialValue := '';
  Result.HasInitialValue := False;
end;

// TGpCssFontFace (W4)

procedure TGpCssFontFace.ApplyDescriptors(const ADescriptors: TGpCssFontFaceDescriptors);
begin
  FStyle := ADescriptors.Style;
  FWeight := ADescriptors.Weight;
  if ADescriptors.Width <> '' then
    FWidth := ADescriptors.Width
  else
    FWidth := ADescriptors.Stretch;
  FUnicodeRange := ADescriptors.UnicodeRange;
  FVariant := ADescriptors.Variant;
  FFeatureSettings := ADescriptors.FeatureSettings;
  FVariationSettings := ADescriptors.VariationSettings;
  FDisplay := ADescriptors.Display;
  FAscentOverride := ADescriptors.AscentOverride;
  FDescentOverride := ADescriptors.DescentOverride;
  FLineGapOverride := ADescriptors.LineGapOverride;
  FSizeAdjust := ADescriptors.SizeAdjust;
end;

constructor TGpCssFontFace.Create(const AFamily, ASource: string;
  const ADescriptors: TGpCssFontFaceDescriptors);
begin
  inherited Create;
  FFamily := AFamily;
  FSourceText := ASource;
  FStatus := 'unloaded';
  ApplyDescriptors(ADescriptors);
end;

constructor TGpCssFontFace.Create(const AFamily: string; const ASourceBytes: TBytes;
  const ADescriptors: TGpCssFontFaceDescriptors);
begin
  inherited Create;
  FFamily := AFamily;
  FSourceBytes := Copy(ASourceBytes);
  FStatus := 'unloaded';
  ApplyDescriptors(ADescriptors);
end;

destructor TGpCssFontFace.Destroy;
begin
  FreeAndNil(FLoadedPromise);
  inherited Destroy;
end;

function TGpCssFontFace.GetStretch: string;
begin
  Result := FWidth;
end;

procedure TGpCssFontFace.SetStretch(const AValue: string);
begin
  FWidth := AValue;
end;

function TGpCssFontFace.GetHasSourceBytes: Boolean;
begin
  Result := System.Length(FSourceBytes) > 0;
end;

function TGpCssFontFace.GetLoaded: TGpPromise<TGpCssFontFace>;
begin
  if FLoadedPromise = nil then
  begin
    FLoadedPromise := TGpPromise<TGpCssFontFace>.Create(FStylesheetFace);
    if FStatus = 'loaded' then
      FLoadedPromise.Resolve(Self)
    else if FStatus = 'error' then
      FLoadedPromise.Reject(TGpError.Create(GpStatusInvalidArgument, 'Font source could not be loaded'));
  end;
  Result := FLoadedPromise;
end;

function TGpCssFontFace.Load: TGpPromise<TGpCssFontFace>;
begin
  if FStylesheetFace or (FStatus = 'loaded') then
    Exit(GetLoaded);
  if (System.Length(FSourceBytes) > 0) or (Pos('data:', AsciiLower(Trim(FSourceText))) = 1) then
  begin
    FStatus := 'loaded';
    Result := GetLoaded;
    Result.Resolve(Self);
  end
  else
  begin
    FStatus := 'error';
    if FLoadedPromise <> nil then
      FLoadedPromise.Reject(TGpError.Create(GpStatusInvalidArgument,
        'FontFace source cannot be loaded (staged)'));
    Result := TGpPromise<TGpCssFontFace>.Rejected(TGpError.Create(GpStatusInvalidArgument,
      'FontFace source cannot be loaded (staged)'));
  end;
end;

class function TGpCssFontFace.FromFontFaceRule(const ARule: TGpCssAtRule): TGpCssFontFace;
var
  D: TGpCssFontFaceDescriptors;
  V: string;
begin
  Result := nil;
  if ARule = nil then
    Exit;
  D := TGpCssFontFaceDescriptors.Default;
  V := Trim(ARule.DescriptorValue('font-style'));
  if V <> '' then D.Style := V;
  V := Trim(ARule.DescriptorValue('font-weight'));
  if V <> '' then D.Weight := V;
  V := Trim(ARule.DescriptorValue('font-stretch'));
  if V <> '' then D.Stretch := V;
  V := Trim(ARule.DescriptorValue('width'));
  if V <> '' then D.Width := V;
  V := Trim(ARule.DescriptorValue('unicode-range'));
  if V <> '' then D.UnicodeRange := V;
  V := Trim(ARule.DescriptorValue('font-variant'));
  if V <> '' then D.Variant := V;
  V := Trim(ARule.DescriptorValue('font-feature-settings'));
  if V <> '' then D.FeatureSettings := V;
  V := Trim(ARule.DescriptorValue('font-variation-settings'));
  if V <> '' then D.VariationSettings := V;
  V := Trim(ARule.DescriptorValue('font-display'));
  if V <> '' then D.Display := V;
  V := Trim(ARule.DescriptorValue('ascent-override'));
  if V <> '' then D.AscentOverride := V;
  V := Trim(ARule.DescriptorValue('descent-override'));
  if V <> '' then D.DescentOverride := V;
  V := Trim(ARule.DescriptorValue('line-gap-override'));
  if V <> '' then D.LineGapOverride := V;
  V := Trim(ARule.DescriptorValue('size-adjust'));
  if V <> '' then D.SizeAdjust := V;
  Result := TGpCssFontFace.Create(
    UnquoteCssString(Trim(ARule.DescriptorValue('font-family'))),
    Trim(ARule.DescriptorValue('src')), D);
end;

// TGpCssFontFaceSetIterator (W4)

constructor TGpCssFontFaceSetIterator.Create(const AItems: TArray<TGpCssFontFace>);
begin
  inherited Create;
  FItems := AItems;
end;

function TGpCssFontFaceSetIterator.Next: TGpCssFontFaceSetIteratorResult;
begin
  if FIndex < System.Length(FItems) then
  begin
    Result.Value := FItems[FIndex];
    Result.Done := False;
    Inc(FIndex);
  end
  else
  begin
    Result.Value := nil;
    Result.Done := True;
  end;
end;

// TGpFontFaceSetLoadEventInit / TGpCssFontFaceSetLoadEvent (W4)

class function TGpFontFaceSetLoadEventInit.Default: TGpFontFaceSetLoadEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.Fontfaces := nil;
end;

constructor TGpCssFontFaceSetLoadEvent.Create(const AType: string;
  const AInit: TGpFontFaceSetLoadEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FFontfaces := AInit.Fontfaces;
end;

// TGpCssFontFaceSet (W4)

constructor TGpCssFontFaceSet.Create;
begin
  inherited Create;
end;

destructor TGpCssFontFaceSet.Destroy;
var
  F: TGpCssFontFace;
begin
  for var Promise in FReadyPromises do Promise.Free;
  for F in FOwnedFaces do
    F.Free;
  inherited Destroy;
end;

procedure TGpCssFontFaceSet.BeginStylesheetLoad(const ARules: TArray<TGpCssAtRule>);
begin
  if Length(FStyleFaces) = 0 then
    for var Face in FOwnedFaces do Delete(Face);
  for var Face in FStyleFaces do
  begin
    if Face.Status = 'loading' then
    begin
      Face.FStatus := 'error';
      Face.GetLoaded.Reject(TGpError.Create(GpStatusInvalidArgument, 'Font load cancelled'));
    end;
    Delete(Face);
  end;
  FStyleFaces := nil;
  for var Rule in ARules do
  begin
    var Face := TGpCssFontFace.FromFontFaceRule(Rule);
    Face.FStylesheetFace := True;
    Face.FStatus := 'loading';
    FOwnedFaces := FOwnedFaces + [Face];
    FStyleFaces := FStyleFaces + [Face];
    Add(Face);
  end;
  if Length(FStyleFaces) > 0 then
  begin
    if (Length(FReadyPromises) = 0) or FReadyPromises[High(FReadyPromises)].IsResolved then
      FReadyPromises := FReadyPromises + [TGpPromise<TObject>.Create(True)];
  end
  else if Length(FReadyPromises) > 0 then
    FReadyPromises[High(FReadyPromises)].Resolve(Self);
end;

procedure TGpCssFontFaceSet.NotifyStylesheetLoading;
begin
  if Length(FStyleFaces) > 0 then FireLoadEvent('loading', FStyleFaces);
end;

procedure TGpCssFontFaceSet.SetStylesheetResult(AIndex: Integer; ALoaded: Boolean);
begin
  var Face := FStyleFaces[AIndex];
  if ALoaded then
  begin
    Face.FStatus := 'loaded';
    Face.GetLoaded.Resolve(Face);
  end
  else
  begin
    Face.FStatus := 'error';
    Face.GetLoaded.Reject(TGpError.Create(GpStatusInvalidArgument, 'Font source could not be loaded'));
  end;
end;

procedure TGpCssFontFaceSet.FinishStylesheetLoad;
begin
  var Loaded, Errors: TArray<TGpCssFontFace>;
  for var Face in FStyleFaces do
    if Face.Status = 'loaded' then Loaded := Loaded + [Face]
    else if Face.Status = 'error' then Errors := Errors + [Face]
    else Exit;
  var Ready := GetReady;
  var Guard := Ready.Cancellation;
  Ready.Resolve(Self);
  FireLoadEvent('loadingdone', Loaded);
  if not Guard.IsCancelled and (Length(Errors) > 0) then FireLoadEvent('loadingerror', Errors);
end;

class function TGpCssFontFaceSet.FromSheets(const ASheets: TArray<TGpCssStyleSheet>): TGpCssFontFaceSet;
var
  ResultSet: TGpCssFontFaceSet;

  procedure WalkRules(const ARules: TGpCssRuleList);
  var
    I: Integer;
    R: TGpCssRule;
    Face: TGpCssFontFace;
  begin
    if ARules = nil then
      Exit;
    for I := 0 to ARules.Count - 1 do
    begin
      R := ARules[I];
      if R = nil then
        Continue;
      if R.Kind = gpCssRuleStyle then
      begin
        WalkRules(TGpCssStyleRule(R).NestedRules);
        Continue;
      end;
      if SameText(TGpCssAtRule(R).Name, 'font-face') then
      begin
        Face := TGpCssFontFace.FromFontFaceRule(TGpCssAtRule(R));
        if Face <> nil then
        begin
          SetLength(ResultSet.FOwnedFaces, System.Length(ResultSet.FOwnedFaces) + 1);
          ResultSet.FOwnedFaces[High(ResultSet.FOwnedFaces)] := Face;
          ResultSet.Add(Face);
        end;
      end;
      WalkRules(TGpCssAtRule(R).NestedRules);
    end;
  end;

var
  I: Integer;
begin
  ResultSet := TGpCssFontFaceSet.Create;
  for I := 0 to High(ASheets) do
    if ASheets[I] <> nil then
      WalkRules(ASheets[I].Rules);
  Result := ResultSet;
end;

function TGpCssFontFaceSet.GetSize: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpCssFontFaceSet.GetStatus: string;
var
  F: TGpCssFontFace;
begin
  // Preserve the standalone W4 set's status semantics.
  Result := 'loaded';
  for F in FItems do
    if (F.Status = 'loading') or (not F.FStylesheetFace and (F.Status <> 'loaded')) then
      Exit('loading');
end;

function TGpCssFontFaceSet.GetReady: TGpPromise<TObject>;
begin
  if Length(FReadyPromises) = 0 then
    FReadyPromises := [TGpPromise<TObject>.Resolved(Self)];
  Result := FReadyPromises[High(FReadyPromises)];
end;

procedure TGpCssFontFaceSet.SetOnLoading(const AValue: TGpEventHandler);
begin
  FOnLoading := AValue;
  SetEventHandler('loading', AValue);
end;

procedure TGpCssFontFaceSet.SetOnLoadingDone(const AValue: TGpEventHandler);
begin
  FOnLoadingDone := AValue;
  SetEventHandler('loadingdone', AValue);
end;

procedure TGpCssFontFaceSet.SetOnLoadingError(const AValue: TGpEventHandler);
begin
  FOnLoadingError := AValue;
  SetEventHandler('loadingerror', AValue);
end;

procedure TGpCssFontFaceSet.Add(const AFont: TGpCssFontFace);
var
  I: Integer;
begin
  if AFont = nil then
    Exit;
  for I := 0 to High(FItems) do
    if FItems[I] = AFont then
      Exit;
  SetLength(FItems, System.Length(FItems) + 1);
  FItems[High(FItems)] := AFont;
end;

function TGpCssFontFaceSet.Has(const AFont: TGpCssFontFace): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(FItems) do
    if FItems[I] = AFont then
      Exit(True);
end;

function TGpCssFontFaceSet.Delete(const AFont: TGpCssFontFace): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  for I := 0 to High(FItems) do
    if FItems[I] = AFont then
    begin
      for J := I to High(FItems) - 1 do
        FItems[J] := FItems[J + 1];
      SetLength(FItems, System.Length(FItems) - 1);
      Exit(True);
    end;
end;

procedure TGpCssFontFaceSet.Clear;
begin
  FItems := nil;
end;

function TGpCssFontFaceSet.Entries: TGpCssFontFaceSetIterator;
begin
  Result := TGpCssFontFaceSetIterator.Create(FItems);
end;

function TGpCssFontFaceSet.Values: TGpCssFontFaceSetIterator;
begin
  Result := TGpCssFontFaceSetIterator.Create(FItems);
end;

procedure TGpCssFontFaceSet.ForEach(const ACallback: TGpCssFontFaceSetForEachCallback;
  const AThisArg: TObject);
var
  F: TGpCssFontFace;
begin
  if not Assigned(ACallback) then
    Exit;
  for F in FItems do
    ACallback(F, F, Self);
end;

function TGpCssFontFaceSet.MatchingFaces(const AFont, AText: string): TArray<TGpCssFontFace>;
var
  Haystack, Fam: string;
  F: TGpCssFontFace;
begin
  Result := nil;
  Haystack := AsciiLower(AFont);
  for F in FItems do
  begin
    Fam := AsciiLower(Trim(UnquoteCssString(F.Family)));
    if (Fam <> '') and (Pos(Fam, Haystack) > 0) and
      TGpCssUnicodeRange.Parse(F.UnicodeRange).MatchesText(AText, False) then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := F;
    end;
  end;
end;

procedure TGpCssFontFaceSet.FireLoadEvent(const AType: string;
  const AFaces: TArray<TGpCssFontFace>);
var
  Init: TGpFontFaceSetLoadEventInit;
  Ev: TGpCssFontFaceSetLoadEvent;
begin
  Init := TGpFontFaceSetLoadEventInit.Default;
  Init.Fontfaces := AFaces;
  Ev := TGpCssFontFaceSetLoadEvent.Create(AType, Init);
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpCssFontFaceSet.Load(const AFont: string; const AText: string): TGpPromise<TArray<TGpCssFontFace>>;
var
  Matched: TArray<TGpCssFontFace>;
  F: TGpCssFontFace;
  P: TGpPromise<TGpCssFontFace>;
  AnyError: Boolean;
begin
  Matched := MatchingFaces(AFont, AText);
  for var Face in Matched do
    if Face.FStylesheetFace then
    begin
      var Promise := TGpPromise<TArray<TGpCssFontFace>>.Create(True);
      var Cancellation := Promise.Cancellation;
      var Remaining := Length(Matched);
      var CompleteFace: TGpPromise<TGpCssFontFace>.TContinuation :=
        procedure(const AResult: TGpResult<TGpCssFontFace, TGpError>)
        begin
          if Cancellation.IsCancelled then Exit;
          if AResult.IsError then
            Promise.Reject(AResult.Error)
          else
          begin
            Dec(Remaining);
            if Remaining = 0 then Promise.Resolve(Matched);
          end;
        end;
      for var Match in Matched do
      begin
        var Loaded := Match.Load;
        if not Match.FStylesheetFace and Loaded.IsRejected then
        begin
          Promise.Reject(Loaded.Result.Error);
          Loaded.Free;
        end
        else
          Loaded.&Then(CompleteFace);
      end;
      Exit(Promise);
    end;
  AnyError := False;
  for F in Matched do
  begin
    P := F.Load;
    if F.Status = 'error' then
    begin
      AnyError := True;
      if not F.FStylesheetFace then P.Free;
    end;
  end;
  if System.Length(Matched) > 0 then
  begin
    if AnyError then
      FireLoadEvent('loadingerror', Matched)
    else
      FireLoadEvent('loadingdone', Matched);
  end;
  Result := TGpPromise<TArray<TGpCssFontFace>>.Resolved(Matched);
end;

function TGpCssFontFaceSet.Check(const AFont: string; const AText: string): Boolean;
var
  Matched: TArray<TGpCssFontFace>;
  F: TGpCssFontFace;
begin
  Matched := MatchingFaces(AFont, AText);
  Result := System.Length(Matched) > 0;
  if not Result then
    Exit;
  for F in Matched do
    if F.Status <> 'loaded' then
      Exit(False);
end;

// TGpCss.TryRegisterProperty (W4, CSS.registerProperty backing)

class function TGpCss.TryRegisterProperty(const ADefinition: TGpPropertyDefinition): Boolean;
var
  Reg: TGpCssRegisteredProperty;
  I: Integer;
  NameText, SyntaxText, InitialText: string;
  Universal: Boolean;
begin
  Reg := Default(TGpCssRegisteredProperty);
  Result := False;
  NameText := Trim(ADefinition.Name);
  if (System.Length(NameText) < 2) or (NameText[1] <> '-') or (NameText[2] <> '-') then
    Exit;
  SyntaxText := Trim(ADefinition.Syntax);
  if SyntaxText = '' then
    SyntaxText := '*';
  Universal := SyntaxText = '*';
  Reg.Name := NameText;
  Reg.Syntax := SyntaxText;
  Reg.Inherits := ADefinition.Inherits;
  Reg.HasInitialValue := ADefinition.HasInitialValue;
  Reg.InitialValue := '';
  if not Universal and not Reg.HasInitialValue then
    Exit;
  if Reg.HasInitialValue then
  begin
    InitialText := Trim(ADefinition.InitialValue);
    if Pos('var(', AsciiLower(InitialText)) > 0 then
      Exit;
    if not TGpCss.RegisteredValueValid(Reg.Syntax, InitialText) then
      Exit;
    Reg.InitialValue := InitialText;
  end;
  for I := 0 to High(GRegisteredGlobals) do
    if GRegisteredGlobals[I].Name = Reg.Name then
    begin
      GRegisteredGlobals[I] := Reg;
      BumpCssSerial;
      Exit(True);
    end;
  SetLength(GRegisteredGlobals, System.Length(GRegisteredGlobals) + 1);
  GRegisteredGlobals[High(GRegisteredGlobals)] := Reg;
  BumpCssSerial;
  Result := True;
end;

// ---------- parser ----------

constructor TGpCssParser.Create(const ATokens: TGpCssTokenList);
begin
  inherited Create;
  FToks := ATokens;
end;

function IsBalancingOpener(K: TGpCssTokenKind): Boolean; inline;
begin
  Result := (K = gpCssOpenParen) or (K = gpCssOpenSquare) or (K = gpCssOpenBrace) or (K = gpCssFunction);
end;

function BalancingCloser(K: TGpCssTokenKind): TGpCssTokenKind; inline;
begin
  case K of
    gpCssOpenParen:
      Result := gpCssCloseParen;
    gpCssOpenSquare:
      Result := gpCssCloseSquare;
    gpCssOpenBrace:
      Result := gpCssCloseBrace;
  else
    Result := gpCssEof;
  end;
end;

// collect tokens until matching close brace at depth 0; consumes close; returns inner list
function CollectBlock(const Toks: TGpCssTokenList; var Pos: Integer): TGpCssTokenList;
var
  Depth: Integer;
  T: TGpCssToken;
begin
  Result := nil;
  Depth := 1; // already inside '{'
  while Pos < Length(Toks) do
  begin
    T := Toks[Pos];
    if T.Kind = gpCssEof then
      Break;
    if T.Kind = gpCssOpenBrace then
      Inc(Depth)
    else if T.Kind = gpCssCloseBrace then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        Inc(Pos);
        Break;
      end;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
    Inc(Pos);
  end;
end;

// collect tokens until top-level terminator; returns list; Pos left at terminator
function CollectUntil(const Toks: TGpCssTokenList; var Pos: Integer; const Terminators: array of TGpCssTokenKind): TGpCssTokenList;
var
  Depth: Integer;
  T: TGpCssToken;
  I: Integer;
  IsTerm: Boolean;
begin
  Result := nil;
  Depth := 0;
  while Pos < Length(Toks) do
  begin
    T := Toks[Pos];
    if T.Kind = gpCssEof then
      Break;
    if Depth = 0 then
    begin
      // stop conditions: '}' always terminator here too
      IsTerm := False;
      for I := Low(Terminators) to High(Terminators) do
        if T.Kind = Terminators[I] then
          IsTerm := True;
      if IsTerm then
        Break;
    end;
    if IsBalancingOpener(T.Kind) then
      Inc(Depth)
    else if (T.Kind = gpCssCloseParen) or (T.Kind = gpCssCloseSquare) or (T.Kind = gpCssCloseBrace) then
    begin
      if Depth > 0 then
        Dec(Depth)
      else
        Break; // stray closer terminates
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := T;
    Inc(Pos);
  end;
end;

procedure SkipWs(const Toks: TGpCssTokenList; var Pos: Integer); inline;
begin
  while (Pos < Length(Toks)) and (Toks[Pos].Kind = gpCssWhitespace) do
    Inc(Pos);
end;

procedure TrimWsEnds(var Toks: TGpCssTokenList);
var
  A, B: Integer;
begin
  A := 0;
  B := Length(Toks);
  while (A < B) and (Toks[A].Kind = gpCssWhitespace) do
    Inc(A);
  while (B > A) and (Toks[B - 1].Kind = gpCssWhitespace) do
    Dec(B);
  if (A > 0) or (B < Length(Toks)) then
    Toks := Copy(Toks, A, B - A);
end;

function DetectImportant(var Toks: TGpCssTokenList): Boolean;
var
  N, BangPos: Integer;
begin
  Result := False;
  N := Length(Toks);
  // strip trailing ws
  while (N > 0) and (Toks[N - 1].Kind = gpCssWhitespace) do
    Dec(N);
  if N < 2 then
    Exit;
  // last significant token must be ident 'important'
  if not ((Toks[N - 1].Kind = gpCssIdent) and AsciiEqCI(Toks[N - 1].Value, 'important')) then
    Exit;
  // find preceding '!' delim, skipping ws between
  BangPos := N - 2;
  while (BangPos >= 0) and (Toks[BangPos].Kind = gpCssWhitespace) do
    Dec(BangPos);
  if BangPos < 0 then
    Exit;
  if not ((Toks[BangPos].Kind = gpCssDelim) and (Toks[BangPos].Value = '!')) then
    Exit;
  // truncate tokens before '!'
  SetLength(Toks, BangPos);
  // trim trailing ws
  while (Length(Toks) > 0) and (Toks[High(Toks)].Kind = gpCssWhitespace) do
    SetLength(Toks, Length(Toks) - 1);
  Result := True;
end;

function IsCustomProperty(const Name: string): Boolean; inline;
begin
  Result := (Length(Name) >= 2) and (Name[1] = '-') and (Name[2] = '-');
end;

class function TGpCssParser.ParseDeclarationList(const ATokens: TGpCssTokenList): TGpCssDeclarationList;
var
  Pos: Integer;
  Toks: TGpCssTokenList;
  N: Integer;
  Name: string;
  ValueToks: TGpCssTokenList;
  Important: Boolean;
begin
  Result := nil;
  Toks := ATokens;
  N := Length(Toks);
  Pos := 0;
  while Pos < N do
  begin
    SkipWs(Toks, Pos);
    if Pos >= N then
      Break;
    if Toks[Pos].Kind = gpCssSemicolon then
    begin
      Inc(Pos);
      Continue;
    end;
    if Toks[Pos].Kind = gpCssCloseBrace then
      Break;
    if Toks[Pos].Kind = gpCssAtKeyword then
    begin
      // nested at-rule inside declaration list: skip prelude + optional block, recover
      Inc(Pos);
      var Inner := CollectUntil(Toks, Pos, [gpCssSemicolon, gpCssOpenBrace, gpCssCloseBrace]);
      // CollectUntil leaves Pos at terminator
      if (Pos < N) and (Toks[Pos].Kind = gpCssSemicolon) then
        Inc(Pos)
      else if (Pos < N) and (Toks[Pos].Kind = gpCssOpenBrace) then
      begin
        Inc(Pos);
        CollectBlock(Toks, Pos);
      end;
      Continue;
    end;
    // declaration name
    if Toks[Pos].Kind <> gpCssIdent then
    begin
      // garbage: recover to next ';' at top level
      while Pos < N do
      begin
        if (Toks[Pos].Kind = gpCssSemicolon) then
        begin
          Inc(Pos);
          Break;
        end;
        if Toks[Pos].Kind = gpCssCloseBrace then
          Break;
        Inc(Pos);
      end;
      Continue;
    end;
    Name := Toks[Pos].Value;
    Inc(Pos);
    // expect colon
    SkipWs(Toks, Pos);
    if (Pos >= N) or (Toks[Pos].Kind <> gpCssColon) then
    begin
      // invalid declaration: recover to next ';'
      while Pos < N do
      begin
        if (Toks[Pos].Kind = gpCssSemicolon) then
        begin
          Inc(Pos);
          Break;
        end;
        if Toks[Pos].Kind = gpCssCloseBrace then
          Break;
        Inc(Pos);
      end;
      Continue;
    end;
    Inc(Pos);
    // value tokens until top-level ';' or end
    ValueToks := CollectUntil(Toks, Pos, [gpCssSemicolon, gpCssCloseBrace]);
    if (Pos < N) and (Toks[Pos].Kind = gpCssSemicolon) then
      Inc(Pos);
    // !important
    Important := DetectImportant(ValueToks);
    TrimWsEnds(ValueToks);
    var BadSvgValue := False;
    for var Token in ValueToks do
      if Token.Kind in [gpCssBadUrl, gpCssBadString] then
      begin
        var Info: TGpCssPropertyInfo;
        BadSvgValue := TGpCss.FindProperty(Name, Info) and (Info.Kind = gpCssPropSvg);
        Break;
      end;
    if BadSvgValue then
      Continue;
    // custom property names are case-sensitive; keep everything else as-is for output
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Name := Name;
    Result[High(Result)].Value := TGpCss.SerializeTokens(ValueToks);
    Result[High(Result)].Important := Important;
  end;
end;

// Parses a style-rule block's contents (CSS Nesting, 30.c): declarations
// and nested qualified/at-rules in source order. A segment is a nested
// rule when a top-level '{' precedes any ';' — except custom-property
// declarations, whose values may contain {} blocks.
procedure ParseBlockContents(const Toks: TGpCssTokenList; out ADecls: TGpCssDeclarationList; out ARules: TGpCssRuleList);
var
  Pos, N, I, J, Depth, SegStart, BracePos: Integer;
  IsCustom: Boolean;
  SegToks, PreludeToks, BlockToks: TGpCssTokenList;
  SegDecls, SubDecls: TGpCssDeclarationList;
  SubRules: TGpCssRuleList;
  AtRule: TGpCssAtRule;
  HadBlock: Boolean;
begin
  ADecls := nil;
  ARules := TGpCssRuleList.Create(True);
  N := Length(Toks);
  Pos := 0;
  while Pos < N do
  begin
    SkipWs(Toks, Pos);
    if Pos >= N then
      Break;
    if Toks[Pos].Kind = gpCssEof then
      Break;
    if Toks[Pos].Kind = gpCssCloseBrace then
      Break;
    if Toks[Pos].Kind = gpCssSemicolon then
    begin
      Inc(Pos);
      Continue;
    end;
    if Toks[Pos].Kind = gpCssAtKeyword then
    begin
      var AtName := Toks[Pos].Value;
      Inc(Pos);
      PreludeToks := CollectUntil(Toks, Pos, [gpCssSemicolon, gpCssOpenBrace, gpCssCloseBrace]);
      AtRule := TGpCssAtRule.Create(AtName, '');
      TrimWsEnds(PreludeToks);
      AtRule.SetPreludeTokens(PreludeToks);
      HadBlock := False;
      BlockToks := nil;
      if (Pos < N) and (Toks[Pos].Kind = gpCssOpenBrace) then
      begin
        Inc(Pos);
        BlockToks := CollectBlock(Toks, Pos);
        HadBlock := True;
      end
      else if (Pos < N) and (Toks[Pos].Kind = gpCssSemicolon) then
        Inc(Pos);
      if HadBlock then
      begin
        AtRule.FHasBlock := True;
        AtRule.FRawBlock := TGpCss.SerializeTokens(BlockToks);
        AtRule.FDeclarations := TGpCssParser.ParseDeclarationList(BlockToks);
        var SubParser := TGpCssParser.Create(BlockToks);
        try
          AtRule.FNestedRules.Free;
          AtRule.FNestedRules := SubParser.ParseRuleList(False, False);
        finally
          SubParser.Free;
        end;
      end;
      ARules.Add(AtRule);
      Continue;
    end;
    // lookahead: nested rule (top-level '{' before ';') or declaration?
    SegStart := Pos;
    BracePos := -1;
    Depth := 0;
    I := Pos;
    while I < N do
    begin
      var K := Toks[I].Kind;
      if K = gpCssEof then
        Break;
      if Depth = 0 then
      begin
        if K = gpCssOpenBrace then
        begin
          BracePos := I;
          Break;
        end;
        if (K = gpCssSemicolon) or (K = gpCssCloseBrace) then
          Break;
      end;
      if IsBalancingOpener(K) then
        Inc(Depth)
      else if (K = gpCssCloseParen) or (K = gpCssCloseSquare) or (K = gpCssCloseBrace) then
      begin
        if Depth > 0 then
          Dec(Depth)
        else
          Break;
      end;
      Inc(I);
    end;
    IsCustom := False;
    if (Toks[SegStart].Kind = gpCssIdent) and (Length(Toks[SegStart].Value) >= 2) and
       (Toks[SegStart].Value[1] = '-') and (Toks[SegStart].Value[2] = '-') then
    begin
      J := SegStart + 1;
      while (J < N) and (Toks[J].Kind = gpCssWhitespace) do
        Inc(J);
      IsCustom := (J < N) and (Toks[J].Kind = gpCssColon);
    end;
    if (BracePos >= 0) and not IsCustom then
    begin
      PreludeToks := Copy(Toks, SegStart, BracePos - SegStart);
      TrimWsEnds(PreludeToks);
      Pos := BracePos + 1;
      BlockToks := CollectBlock(Toks, Pos);
      ParseBlockContents(BlockToks, SubDecls, SubRules);
      var StyleRule := TGpCssStyleRule.Create(TGpCss.SerializeTokens(PreludeToks), SubDecls);
      StyleRule.FNestedRules.Free;
      StyleRule.FNestedRules := SubRules;
      ARules.Add(StyleRule);
      Continue;
    end;
    // declaration segment
    SegToks := CollectUntil(Toks, Pos, [gpCssSemicolon, gpCssCloseBrace]);
    if (Pos < N) and (Toks[Pos].Kind = gpCssSemicolon) then
      Inc(Pos);
    SegDecls := TGpCssParser.ParseDeclarationList(SegToks);
    for var D in SegDecls do
    begin
      SetLength(ADecls, Length(ADecls) + 1);
      ADecls[High(ADecls)] := D;
    end;
  end;
end;

function TGpCssParser.ParseRuleList(const ATopLevel: Boolean; const AStopAtCloseBrace: Boolean): TGpCssRuleList;
var
  N: Integer;
  PreludeToks: TGpCssTokenList;
  BlockToks: TGpCssTokenList;
  SelectorText: string;
  Decls: TGpCssDeclarationList;
  StyleRule: TGpCssStyleRule;
  AtRule: TGpCssAtRule;
  AtName: string;
  HadBlock: Boolean;
begin
  Result := TGpCssRuleList.Create(True);
  N := Length(FToks);
  while FPos < N do
  begin

    SkipWs(FToks, FPos);
    if FPos >= N then
      Break;
    if FToks[FPos].Kind = gpCssEof then
      Break;
    if (FToks[FPos].Kind = gpCssCloseBrace) then
    begin
      if AStopAtCloseBrace then
        Break
      else
      begin
        Inc(FPos);
        Continue;
      end;
    end;
    if (FToks[FPos].Kind = gpCssSemicolon) then
    begin
      Inc(FPos);
      Continue;
    end;
    // CDO/CDC allowed at top level only
    if ATopLevel and ((FToks[FPos].Kind = gpCssCdo) or (FToks[FPos].Kind = gpCssCdc)) then
    begin
      Inc(FPos);
      Continue;
    end;

    if FToks[FPos].Kind = gpCssAtKeyword then
    begin
      AtName := FToks[FPos].Value;
      Inc(FPos);
      PreludeToks := CollectUntil(FToks, FPos, [gpCssSemicolon, gpCssOpenBrace, gpCssCloseBrace]);
      AtRule := TGpCssAtRule.Create(AtName, '');
      TrimWsEnds(PreludeToks);
      AtRule.SetPreludeTokens(PreludeToks);
      HadBlock := False;
      BlockToks := nil;
      if (FPos < N) and (FToks[FPos].Kind = gpCssOpenBrace) then
      begin
        Inc(FPos);
        BlockToks := CollectBlock(FToks, FPos);
        HadBlock := True;
      end
      else if (FPos < N) and (FToks[FPos].Kind = gpCssSemicolon) then
        Inc(FPos);
      if HadBlock then
      begin
        AtRule.FHasBlock := True;
        AtRule.FRawBlock := TGpCss.SerializeTokens(BlockToks);
        AtRule.FDeclarations := ParseDeclarationList(BlockToks);
        // best-effort nested rules
        var SubParser := TGpCssParser.Create(BlockToks);
        try
          AtRule.FNestedRules.Free;
          AtRule.FNestedRules := SubParser.ParseRuleList(False, False);
        finally
          SubParser.Free;
        end;
      end;
      Result.Add(AtRule);
      Continue;
    end;

    // qualified rule
    PreludeToks := CollectUntil(FToks, FPos, [gpCssOpenBrace, gpCssSemicolon, gpCssCloseBrace]);
    // invalid: no block
    if (FPos >= N) or (FToks[FPos].Kind <> gpCssOpenBrace) then
    begin
      if (FPos < N) and (FToks[FPos].Kind = gpCssSemicolon) then
        Inc(FPos)
      else if (FPos < N) and (FToks[FPos].Kind = gpCssCloseBrace) then
        ; // leave for caller
      Continue;
    end;
    Inc(FPos); // past '{'
    BlockToks := CollectBlock(FToks, FPos);
    TrimWsEnds(PreludeToks);
    SelectorText := TGpCss.SerializeTokens(PreludeToks);
    // CSS Nesting (30.c): the block may hold nested rules interleaved
    // with declarations; nested rules land on the style rule.
    var Nested: TGpCssRuleList;
    ParseBlockContents(BlockToks, Decls, Nested);
    StyleRule := TGpCssStyleRule.Create(SelectorText, Decls);
    StyleRule.FNestedRules.Free;
    StyleRule.FNestedRules := Nested;
    Result.Add(StyleRule);
  end;
end;

class function TGpCssParser.ParseStyleSheetTokens(const ATokens: TGpCssTokenList): TGpCssRuleList;
var
  P: TGpCssParser;
begin
  P := TGpCssParser.Create(ATokens);
  try
    Result := P.ParseRuleList(True, False);
  finally
    P.Free;
  end;
end;

class function TGpCss.ParseStyleSheet(const ASource: string): TGpCssStyleSheet;
var
  Toks: TGpCssTokenList;
begin

  Toks := Tokenize(ASource);
  Result := TGpCssStyleSheet.Create;

  Result.FSource := ASource;
  Result.FRules.Free;

  Result.FRules := TGpCssParser.ParseStyleSheetTokens(Toks);
  CollectNamespaces(Result);
  LinkSheetParents(Result);
end;

class function TGpCss.ParseDeclarations(const ASource: string): TGpCssDeclarationList;
var
  Toks, Wrapped: TGpCssTokenList;
  Inner: TGpCssTokenList;
  Pos: Integer;
begin
  // accept bare declaration text or a { ... } block
  Toks := Tokenize(ASource);
  // strip optional outer braces
  if (Length(Toks) >= 2) and (Toks[0].Kind = gpCssOpenBrace) then
  begin
    Inner := Toks;
    Pos := 1;
    Wrapped := CollectBlock(Inner, Pos);
    Result := TGpCssParser.ParseDeclarationList(Wrapped);
    Exit;
  end;
  Result := TGpCssParser.ParseDeclarationList(Toks);
end;

class function TGpCss.SerializeDeclarations(const ADecls: TGpCssDeclarationList): string;
var
  D: TGpCssDeclaration;
  Name: string;
begin
  Result := '';
  for D in ADecls do
  begin
    if (Length(D.Name) >= 2) and (D.Name[1] = '-') and (D.Name[2] = '-') then
      Name := D.Name // custom properties are case-sensitive
    else
      Name := AsciiLower(D.Name);
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Name + ': ' + D.Value;
    if D.Important then
      Result := Result + ' !important';
    Result := Result + ';';
  end;
end;

// ---------- at-rule descriptors + @namespace + @import (30.b) ----------

function TGpCssAtRule.DescriptorValue(const AName: string): string;
var
  D: TGpCssDeclaration;
begin
  Result := '';
  for D in FDeclarations do
    if AsciiEqCI(D.Name, AName) then
      Exit(D.Value);
end;

function FirstPreludeValue(const APrelude: string): string;
var
  Toks: TGpCssTokenList;
  T: TGpCssToken;
begin
  Result := '';
  Toks := TGpCss.Tokenize(APrelude);
  for T in Toks do
  begin
    if T.Kind = gpCssWhitespace then
      Continue;
    if (T.Kind = gpCssIdent) or (T.Kind = gpCssString) or (T.Kind = gpCssUrl) then
      Exit(T.Value);
    Exit('');
  end;
end;

function TGpCssAtRule.AnimationName: string;
begin
  Result := FirstPreludeValue(FPrelude);
end;

function TGpCssAtRule.PropertyRuleName: string;
begin
  Result := FirstPreludeValue(FPrelude);
end;

// ---------- @property registration (32.e) ----------

function SplitValueTopLevelSpace(const S: string): TArray<string>; forward;

function SplitTopLevelChar(const S: string; const ACh: Char): TArray<string>;
var
  Depth, I, Start: Integer;
  Quote: Char;
begin
  Result := nil;
  Depth := 0;
  Quote := #0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
  begin
    var Ch := #0;
    if I <= Length(S) then
      Ch := S[I];
    if Quote <> #0 then
    begin
      if (Ch = Quote) and (I >= 2) and (S[I - 1] <> '\') then
        Quote := #0;
    end
    else if (Ch = '"') or (Ch = '''') then
      Quote := Ch
    else if (Ch = '(') or (Ch = '[') or (Ch = '<') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') or (Ch = '>') then
    begin
      if Depth > 0 then
        Dec(Depth);
    end;
    if (I > Length(S)) or ((Ch = ACh) and (Depth = 0) and (Quote = #0)) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(Copy(S, Start, I - Start));
      Start := I + 1;
    end;
  end;
end;

function UnquoteCssString(const S: string): string;
var
  T: string;
  I: Integer;
begin
  T := Trim(S);
  if (Length(T) >= 2) and (((T[1] = '"') and (T[High(T)] = '"')) or ((T[1] = '''') and (T[High(T)] = ''''))) then
  begin
    Result := '';
    I := 2;
    while I < High(T) do
    begin
      if (T[I] = '\') and (I + 1 < High(T)) then
      begin
        Result := Result + T[I + 1];
        Inc(I, 2);
      end
      else
      begin
        Result := Result + T[I];
        Inc(I);
      end;
    end;
  end
  else
    Result := T;
end;

function DescriptorFound(const ARule: TGpCssAtRule; const AName: string; out AValue: string): Boolean;
var
  D: TGpCssDeclaration;
begin
  Result := False;
  AValue := '';
  for D in ARule.Declarations do
    if AsciiEqCI(D.Name, AName) then
    begin
      AValue := D.Value;
      Exit(True);
    end;
end;

function IsCssWideKeywordText(const S: string): Boolean;
var
  L: string;
begin
  L := AsciiLower(Trim(S));
  Result := (L = 'initial') or (L = 'inherit') or (L = 'unset') or
    (L = 'revert') or (L = 'revert-layer') or (L = 'default');
end;

function IsIdentTokenText(const S: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  Result := False;
  if S = '' then
    Exit;
  // first char: letter, '-' or '_' (never a digit)
  C := S[1];
  if not (((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
    (C = '-') or (C = '_') or (C >= #$80)) then
    Exit;
  for I := 2 to Length(S) do
  begin
    C := S[I];
    if not (((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
      ((C >= '0') and (C <= '9')) or (C = '-') or (C = '_') or (C >= #$80)) then
      Exit;
  end;
  Result := True;
end;

type
  TGpCssSyntaxComponent = record
    TypeName: string; // lowercased '<...>' inner name, or '*' universal, or '' for ident literal
    Ident: string;    // custom-ident literal when TypeName=''
    Multiplier: Char; // #0 none, '+' one-or-more, '#' comma list
  end;

  TGpCssSyntaxAlternatives = TArray<TArray<TGpCssSyntaxComponent>>;

function IsKnownSyntaxType(const AName: string): Boolean;
const
  Types: array[0..13] of string = ('length', 'number', 'integer', 'percentage',
    'length-percentage', 'angle', 'time', 'resolution', 'color', 'image', 'url',
    'transform-list', 'transform-function', 'custom-ident');
var
  I: Integer;
begin
  for I := 0 to High(Types) do
    if Types[I] = AName then
      Exit(True);
  Result := False;
end;

function ParseSyntaxComponent(const ATok: string; out AComp: TGpCssSyntaxComponent): Boolean;
var
  T, Inner: string;
begin
  Result := False;
  AComp.TypeName := '';
  AComp.Ident := '';
  AComp.Multiplier := #0;
  T := Trim(ATok);
  if T = '' then
    Exit;
  if (T[High(T)] = '+') or (T[High(T)] = '#') then
  begin
    AComp.Multiplier := T[High(T)];
    T := Trim(Copy(T, 1, Length(T) - 1));
  end;
  if T = '' then
    Exit;
  if (Length(T) >= 2) and (T[1] = '<') and (T[High(T)] = '>') then
  begin
    Inner := AsciiLower(Trim(Copy(T, 2, Length(T) - 2)));
    if not IsKnownSyntaxType(Inner) then
      Exit;
    AComp.TypeName := Inner;
    Exit(True);
  end;
  if IsIdentTokenText(T) and not IsCssWideKeywordText(T) then
  begin
    AComp.Ident := T;
    Exit(True);
  end;
end;

function ParsePropertySyntax(const ASyntax: string; out AAlts: TGpCssSyntaxAlternatives): Boolean;
var
  AltTexts, CompTexts: TArray<string>;
  AltText: string;
  Comps: TArray<TGpCssSyntaxComponent>;
  Comp: TGpCssSyntaxComponent;
  I, J: Integer;
begin
  Result := False;
  AAlts := nil;
  if Trim(ASyntax) = '*' then
  begin
    SetLength(AAlts, 1);
    SetLength(AAlts[0], 1);
    AAlts[0][0].TypeName := '*';
    AAlts[0][0].Ident := '';
    AAlts[0][0].Multiplier := #0;
    Exit(True);
  end;
  AltTexts := SplitTopLevelChar(ASyntax, '|');
  if Length(AltTexts) = 0 then
    Exit;
  for I := 0 to High(AltTexts) do
  begin
    AltText := Trim(AltTexts[I]);
    if AltText = '' then
      Exit;
    CompTexts := SplitValueTopLevelSpace(AltText);
    if Length(CompTexts) = 0 then
      Exit;
    Comps := nil;
    for J := 0 to High(CompTexts) do
    begin
      if not ParseSyntaxComponent(CompTexts[J], Comp) then
        Exit;
      SetLength(Comps, Length(Comps) + 1);
      Comps[High(Comps)] := Comp;
    end;
    SetLength(AAlts, Length(AAlts) + 1);
    AAlts[High(AAlts)] := Comps;
  end;
  Result := True;
end;

function TryParseDotFloat(const S: string; out AValue: Double): Boolean;
begin
  Result := TryStrToFloat(Trim(S), AValue, GCssNumberFormat);
end;

function SplitNumberUnit(const S: string; out AUnit: string): Boolean;
var
  I, N: Integer;
  Num: Double;
begin
  Result := False;
  AUnit := '';
  N := Length(S);
  I := 1;
  if (I <= N) and ((S[I] = '+') or (S[I] = '-')) then
    Inc(I);
  while (I <= N) and (((S[I] >= '0') and (S[I] <= '9')) or (S[I] = '.')) do
    Inc(I);
  if I = 1 then
    Exit;
  if not TryParseDotFloat(Copy(S, 1, I - 1), Num) then
    Exit;
  AUnit := AsciiLower(Trim(Copy(S, I, MaxInt)));
  Result := True;
end;

function IsLengthToken(const S: string): Boolean;
var
  U: string;
  Num: Double;
begin
  Result := False;
  if Copy(AsciiLower(S), 1, 5) = 'calc(' then
    Exit(True); // staged: calc contents not evaluated (33.b)
  if (Copy(AsciiLower(S), 1, 7) = 'anchor(') or (Copy(AsciiLower(S), 1, 12) = 'anchor-size(') then
    Exit(True); // 35.d: anchor() resolves at layout time, not parse time
  if not SplitNumberUnit(S, U) then
    Exit;
  if U = '' then
    Exit(TryParseDotFloat(S, Num) and (Num = 0)); // unitless only for zero
  Result := (U = 'px') or (U = 'em') or (U = 'rem') or (U = 'ex') or
    (U = 'ch') or (U = 'vw') or (U = 'vh') or (U = 'vmin') or (U = 'vmax') or
    (U = 'cm') or (U = 'mm') or (U = 'in') or (U = 'pt') or (U = 'pc') or (U = 'q') or
    (U = 'svw') or (U = 'svh') or (U = 'lvw') or (U = 'lvh') or (U = 'dvw') or (U = 'dvh') or
    (U = 'cqw') or (U = 'cqh') or (U = 'cqi') or (U = 'cqb') or (U = 'cqmin') or (U = 'cqmax');
end;

function IsColorToken(const S: string): Boolean;
var
  L: string;
  I: Integer;
begin
  Result := False;
  L := AsciiLower(Trim(S));
  if L = '' then
    Exit;
  if L[1] = '#' then
  begin
    if (Length(L) <> 4) and (Length(L) <> 5) and (Length(L) <> 7) and (Length(L) <> 9) then
      Exit;
    for I := 2 to Length(L) do
      if not (CharInSet(L[I], ['0'..'9', 'a'..'f'])) then
        Exit;
    Exit(True);
  end;
  if (Copy(L, 1, 4) = 'rgb(') or (Copy(L, 1, 5) = 'rgba(') or (Copy(L, 1, 4) = 'hsl(') or
    (Copy(L, 1, 5) = 'hsla(') or (Copy(L, 1, 4) = 'hwb(') or (Copy(L, 1, 4) = 'lab(') or
    (Copy(L, 1, 5) = 'lch(') or (Copy(L, 1, 6) = 'oklab(') or (Copy(L, 1, 7) = 'oklch(') or
    (Copy(L, 1, 6) = 'color(') then
    Exit(True);
  // staged: any bare ident accepted as a named color keyword
  Result := IsIdentTokenText(Trim(S)) and not IsCssWideKeywordText(S);
end;

function SyntaxComponentMatches(const AComp: TGpCssSyntaxComponent; const AToken: string): Boolean;
var
  U: string;
  Num: Double;
  L: string;
begin
  Result := False;
  if AComp.TypeName = '*' then
    Exit(True);
  if AComp.TypeName = '' then
    Exit(AToken = AComp.Ident);
  L := AsciiLower(Trim(AToken));
  if AComp.TypeName = 'custom-ident' then
    Exit(IsIdentTokenText(AToken) and not IsCssWideKeywordText(AToken));
  if AComp.TypeName = 'transform-list' then
    Exit(AToken <> '');
  if AComp.TypeName = 'transform-function' then
    Exit(AToken <> '');
  if AComp.TypeName = 'length' then
    Exit(IsLengthToken(AToken));
  if AComp.TypeName = 'length-percentage' then
    Exit(IsLengthToken(AToken) or (SplitNumberUnit(AToken, U) and (U = '%')));
  if AComp.TypeName = 'percentage' then
    Exit(SplitNumberUnit(AToken, U) and (U = '%'));
  if AComp.TypeName = 'number' then
    Exit(TryParseDotFloat(AToken, Num));
  if AComp.TypeName = 'integer' then
    Exit(TryParseDotFloat(AToken, Num) and (Num = Round(Num)) and (Pos('.', Trim(AToken)) = 0));
  if AComp.TypeName = 'angle' then
    Exit(SplitNumberUnit(AToken, U) and ((U = 'deg') or (U = 'rad') or (U = 'grad') or (U = 'turn') or
      ((U = '') and TryParseDotFloat(AToken, Num) and (Num = 0))));
  if AComp.TypeName = 'time' then
    Exit(SplitNumberUnit(AToken, U) and ((U = 's') or (U = 'ms')));
  if AComp.TypeName = 'resolution' then
    Exit(SplitNumberUnit(AToken, U) and ((U = 'dpi') or (U = 'dpcm') or (U = 'dppx') or (U = 'x')));
  if AComp.TypeName = 'color' then
    Exit(IsColorToken(AToken));
  if AComp.TypeName = 'image' then
    Exit((Copy(L, 1, 4) = 'url(') or (Pos('gradient(', L) > 0) or (L = 'none'));
  if AComp.TypeName = 'url' then
    Exit(Copy(L, 1, 4) = 'url(');
end;

function SyntaxAlternativeMatches(const AComps: TArray<TGpCssSyntaxComponent>; const AValue: string): Boolean;
var
  Tokens, Parts: TArray<string>;
  I, TI, HashIdx: Integer;
begin
  Result := False;
  HashIdx := -1;
  for I := 0 to High(AComps) do
    if AComps[I].Multiplier = '#' then
      HashIdx := I;
  if HashIdx >= 0 then
  begin
    // staged subset: a '#' component takes the whole comma list
    Parts := SplitTopLevelChar(AValue, ',');
    if Length(Parts) = 0 then
      Exit;
    for I := 0 to High(Parts) do
      if not SyntaxComponentMatches(AComps[HashIdx], Trim(Parts[I])) then
        Exit;
    Exit(True);
  end;
  Tokens := SplitValueTopLevelSpace(Trim(AValue));
  if Length(Tokens) = 0 then
    Exit;
  TI := 0;
  for I := 0 to High(AComps) do
  begin
    if AComps[I].Multiplier = '+' then
    begin
      if TI >= Length(Tokens) then
        Exit;
      while TI < Length(Tokens) do
      begin
        if not SyntaxComponentMatches(AComps[I], Tokens[TI]) then
          Exit;
        Inc(TI);
      end;
    end
    else
    begin
      if TI >= Length(Tokens) then
        Exit;
      if not SyntaxComponentMatches(AComps[I], Tokens[TI]) then
        Exit;
      Inc(TI);
    end;
  end;
  Result := TI = Length(Tokens);
end;

class function TGpCss.RegisteredValueValid(const ASyntax, AValue: string): Boolean;
var
  Alts: TGpCssSyntaxAlternatives;
  I: Integer;
begin
  Result := False;
  if not ParsePropertySyntax(ASyntax, Alts) then
    Exit;
  if (Length(Alts) = 1) and (Length(Alts[0]) = 1) and (Alts[0][0].TypeName = '*') then
    Exit(True);
  if Trim(AValue) = '' then
    Exit;
  for I := 0 to High(Alts) do
    if SyntaxAlternativeMatches(Alts[I], AValue) then
      Exit(True);
end;

function TryBuildRegistration(const ARule: TGpCssAtRule; out AReg: TGpCssRegisteredProperty): Boolean;
var
  Toks: TGpCssTokenList;
  T: TGpCssToken;
  TokCount: Integer;
  NameTok: string;
  SyntaxText, InheritsText, InitialText: string;
  Alts: TGpCssSyntaxAlternatives;
  Universal: Boolean;
begin
  Result := False;
  // prelude must be exactly one custom-property name token
  Toks := TGpCss.Tokenize(ARule.Prelude);
  TokCount := 0;
  NameTok := '';
  for T in Toks do
  begin
    if (T.Kind = gpCssWhitespace) or (T.Kind = gpCssEof) then
      Continue;
    Inc(TokCount);
    NameTok := T.Value;
    if T.Kind <> gpCssIdent then
      Exit;
  end;
  if (TokCount <> 1) or (Length(NameTok) < 3) or (Copy(NameTok, 1, 2) <> '--') then
    Exit;
  if not DescriptorFound(ARule, 'syntax', SyntaxText) then
    Exit;
  SyntaxText := UnquoteCssString(SyntaxText);
  if not ParsePropertySyntax(SyntaxText, Alts) then
    Exit;
  Universal := Trim(SyntaxText) = '*';
  if not DescriptorFound(ARule, 'inherits', InheritsText) then
    Exit;
  InheritsText := AsciiLower(Trim(InheritsText));
  if (InheritsText <> 'true') and (InheritsText <> 'false') then
    Exit;
  AReg.Name := NameTok;
  AReg.Syntax := Trim(SyntaxText);
  AReg.Inherits := InheritsText = 'true';
  AReg.HasInitialValue := DescriptorFound(ARule, 'initial-value', InitialText);
  if not Universal and not AReg.HasInitialValue then
    Exit;
  if AReg.HasInitialValue then
  begin
    InitialText := Trim(InitialText);
    if Pos('var(', AsciiLower(InitialText)) > 0 then
      Exit; // staged: var() in initial-value rejects the registration
    if not TGpCss.RegisteredValueValid(AReg.Syntax, InitialText) then
      Exit;
    AReg.InitialValue := InitialText;
  end
  else
    AReg.InitialValue := '';
  Result := True;
end;

procedure CollectRegistrationsFromRules(const ARules: TGpCssRuleList; var AList: TGpCssRegisteredPropertyList);
var
  I, J: Integer;
  R: TGpCssRule;
  Reg: TGpCssRegisteredProperty;
begin
  if ARules = nil then
    Exit;
  for I := 0 to ARules.Count - 1 do
  begin
    R := ARules[I];
    if R = nil then
      Continue;
    if R.Kind = gpCssRuleAt then
    begin
      var AR := TGpCssAtRule(R);
      if AsciiEqCI(AR.Name, 'property') and TryBuildRegistration(AR, Reg) then
      begin
        var Replaced := False;
        for J := 0 to High(AList) do
          if AList[J].Name = Reg.Name then
          begin
            AList[J] := Reg;
            Replaced := True;
            Break;
          end;
        if not Replaced then
        begin
          SetLength(AList, Length(AList) + 1);
          AList[High(AList)] := Reg;
        end;
      end;
      CollectRegistrationsFromRules(AR.NestedRules, AList);
    end
    else
      CollectRegistrationsFromRules(TGpCssStyleRule(R).NestedRules, AList);
  end;
end;

class function TGpCss.RegisteredProperties(const ASheets: TArray<TGpCssStyleSheet>): TGpCssRegisteredPropertyList;
var
  I, J: Integer;
  Replaced: Boolean;
begin
  Result := nil;
  for I := 0 to High(ASheets) do
    if ASheets[I] <> nil then
      CollectRegistrationsFromRules(ASheets[I].Rules, Result);
  // CSS.registerProperty() registrations (W4) merge last (later wins).
  for I := 0 to High(GRegisteredGlobals) do
  begin
    Replaced := False;
    for J := 0 to High(Result) do
      if Result[J].Name = GRegisteredGlobals[I].Name then
      begin
        Result[J] := GRegisteredGlobals[I];
        Replaced := True;
        Break;
      end;
    if not Replaced then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := GRegisteredGlobals[I];
    end;
  end;
end;

function ParseNamespacePrelude(const ATokens: TGpCssTokenList; out ANs: TGpCssNamespace): Boolean;
var
  I: Integer;

  function Kind: TGpCssTokenKind;
  begin
    if I >= Length(ATokens) then
      Exit(gpCssEof);
    Result := ATokens[I].Kind;
  end;

  procedure SkipWhitespace;
  begin
    while Kind = gpCssWhitespace do
      Inc(I);
  end;

begin
  ANs := Default(TGpCssNamespace);
  I := 0;
  SkipWhitespace;
  if Kind = gpCssIdent then
  begin
    ANs.Prefix := ATokens[I].Value;
    Inc(I);
    SkipWhitespace;
  end;
  if (Kind = gpCssFunction) and AsciiEqCI(ATokens[I].Value, 'url') then
  begin
    Inc(I);
    SkipWhitespace;
    if Kind <> gpCssString then
      Exit(False);
    ANs.Url := ATokens[I].Value;
    Inc(I);
    SkipWhitespace;
    if Kind <> gpCssCloseParen then
      Exit(False);
  end
  else if Kind in [gpCssString, gpCssUrl] then
    ANs.Url := ATokens[I].Value
  else
    Exit(False);
  Inc(I);
  SkipWhitespace;
  Result := Kind = gpCssEof;
end;

class function TGpCssUnicodeRange.Parse(const ARange: string): TGpCssUnicodeRange;
begin
  Result := Default(TGpCssUnicodeRange);
  if (ARange = '') or SameText(ARange, 'U+0-10FFFF') then Exit;
  for var Token in ARange.Split([',']) do
  begin
    var Value := UpperCase(Trim(Token));
    if not Value.StartsWith('U+') then Continue;
    Delete(Value, 1, 2);
    var Parts := Value.Split(['-']);
    var First, Last: Integer;
    if (Length(Parts) = 1) and (Length(Value) <= 6) then
    begin
      if not TryStrToInt('$' + StringReplace(Value, '?', '0', [rfReplaceAll]), First) or
        not TryStrToInt('$' + StringReplace(Value, '?', 'F', [rfReplaceAll]), Last) then Continue;
    end
    else if Length(Parts) = 2 then
    begin
      if (Length(Parts[0]) > 6) or (Length(Parts[1]) > 6) or
        not TryStrToInt('$' + Parts[0], First) or not TryStrToInt('$' + Parts[1], Last) then Continue;
    end
    else
      Continue;
    if (First >= 0) and (First <= Last) and (First <= $10FFFF) then
      Result.FRanges := Result.FRanges + [TPair<Cardinal, Cardinal>.Create(First, Last)];
  end;
end;

function TGpCssUnicodeRange.MatchesText(const AText: string; ARequireAll: Boolean): Boolean;
begin
  if (Length(FRanges) = 0) or (AText = '') then Exit(True);
  var I := 1;
  while I <= Length(AText) do
  begin
    var Code := Cardinal(Ord(AText[I]));
    Inc(I);
    if (Code >= $D800) and (Code <= $DBFF) and (I <= Length(AText)) and
      (Ord(AText[I]) >= $DC00) and (Ord(AText[I]) <= $DFFF) then
    begin
      Code := $10000 + (Code - $D800) * $400 + Cardinal(Ord(AText[I]) - $DC00);
      Inc(I);
    end;
    var Found := False;
    for var Span in FRanges do
      if (Code >= Span.Key) and (Code <= Span.Value) then
      begin
        Found := True;
        Break;
      end;
    if Found <> ARequireAll then Exit(Found);
  end;
  Result := ARequireAll;
end;

function FindNamespace(const ANamespaces: TArray<TGpCssNamespace>; const APrefix: string;
  out AConstraint: TGpCssNamespaceConstraint): Boolean;
begin
  AConstraint := Default(TGpCssNamespaceConstraint);
  for var I := High(ANamespaces) downto 0 do
  begin
    if ANamespaces[I].Prefix <> APrefix then
      Continue;
    AConstraint.Restricted := True;
    AConstraint.URI := ANamespaces[I].Url;
    Exit(True);
  end;
  Result := False;
end;

procedure CollectNamespaces(ASheet: TGpCssStyleSheet);
var
  I: Integer;
  AR: TGpCssAtRule;
  LName: string;
begin
  ASheet.FNamespaces := nil;
  for I := 0 to ASheet.FRules.Count - 1 do
  begin
    if ASheet.FRules[I].FImported then
      Continue;
    if ASheet.FRules[I].Kind <> gpCssRuleAt then
      Break;
    AR := TGpCssAtRule(ASheet.FRules[I]);
    LName := AsciiLower(AR.Name);
    if not AR.HasBlock and ((LName = 'charset') or (LName = 'import') or (LName = 'layer')) then
      Continue;
    if LName <> 'namespace' then
      Break;
    if not AR.HasBlock and AR.FValidNamespacePrelude then
    begin
      SetLength(ASheet.FNamespaces, Length(ASheet.FNamespaces) + 1);
      ASheet.FNamespaces[High(ASheet.FNamespaces)] := AR.FNamespace;
    end;
  end;
end;

function ResolveImportUrl(const ABase, ATarget: string): string;
var
  B, U: TGpUrl;
begin
  Result := ATarget;
  if (ABase <> '') and TGpUrl.TryParse(ABase, B) and TGpUrl.TryResolve(B, ATarget, U) then
    Result := U.Serialize;
end;

procedure ParseImportPrelude(const APrelude: string; out ATarget, ALayerName, ASupportsCond, AMedia: string;
  out ALayerPresent, ALayerAnonymous: Boolean);
var
  Toks: TGpCssTokenList;
  I, N, Depth, Start: Integer;
  ParenToks: TGpCssTokenList;
begin
  ATarget := '';
  ALayerName := '';
  ASupportsCond := '';
  AMedia := '';
  ALayerPresent := False;
  ALayerAnonymous := False;
  Toks := TGpCss.Tokenize(APrelude);
  N := Length(Toks);
  I := 0;
  while (I < N) and (Toks[I].Kind = gpCssWhitespace) do
    Inc(I);
  if I >= N then
    Exit;
  if (Toks[I].Kind = gpCssUrl) or (Toks[I].Kind = gpCssString) then
  begin
    ATarget := UnquoteCssString(Toks[I].Value);
    Inc(I);
  end
  else if (Toks[I].Kind = gpCssFunction) and SameText(Toks[I].Value, 'url') then
  begin
    // url("...") form: extract the string argument
    Inc(I);
    while (I < N) and (Toks[I].Kind = gpCssWhitespace) do
      Inc(I);
    if (I < N) and (Toks[I].Kind = gpCssString) then
    begin
      ATarget := UnquoteCssString(Toks[I].Value);
      Inc(I);
    end
    else
      Exit;
    // skip past closing paren and whitespace
    while (I < N) and (Toks[I].Kind = gpCssWhitespace) do
      Inc(I);
    if (I < N) and (Toks[I].Kind = gpCssCloseParen) then
      Inc(I);
  end
  else
    Exit;
  while I < N do
  begin
    while (I < N) and (Toks[I].Kind = gpCssWhitespace) do
      Inc(I);
    if I >= N then
      Break;
    if (Toks[I].Kind in [gpCssIdent, gpCssFunction]) and AsciiEqCI(Toks[I].Value, 'layer') then
    begin
      ALayerPresent := True;
      var Named := Toks[I].Kind = gpCssFunction;
      Inc(I);
      if not Named then
      begin
        while (I < N) and (Toks[I].Kind = gpCssWhitespace) do
          Inc(I);
        Named := (I < N) and (Toks[I].Kind = gpCssOpenParen);
        if Named then
          Inc(I);
      end;
      ALayerAnonymous := not Named;
      if Named then
      begin
        Depth := 1;
        ParenToks := nil;
        while (I < N) and (Depth > 0) do
        begin
          if Toks[I].Kind = gpCssOpenParen then
            Inc(Depth)
          else if Toks[I].Kind = gpCssCloseParen then
          begin
            Dec(Depth);
            if Depth = 0 then
            begin
              Inc(I);
              Break;
            end;
          end;
          SetLength(ParenToks, Length(ParenToks) + 1);
          ParenToks[High(ParenToks)] := Toks[I];
          Inc(I);
        end;
        ALayerName := Trim(TGpCss.SerializeTokens(ParenToks));
      end;
      Continue;
    end;
    if (Toks[I].Kind = gpCssFunction) and AsciiEqCI(Toks[I].Value, 'supports') then
    begin
      Inc(I);
      Depth := 1;
      ParenToks := nil;
      while (I < N) and (Depth > 0) do
      begin
        if (Toks[I].Kind = gpCssOpenParen) or (Toks[I].Kind = gpCssFunction) then
          Inc(Depth)
        else if Toks[I].Kind = gpCssCloseParen then
        begin
          Dec(Depth);
          if Depth = 0 then
          begin
            Inc(I);
            Break;
          end;
        end;
        SetLength(ParenToks, Length(ParenToks) + 1);
        ParenToks[High(ParenToks)] := Toks[I];
        Inc(I);
      end;
      ASupportsCond := Trim(TGpCss.SerializeTokens(ParenToks));
      Continue;
    end;
    // whatever remains is the media query list
    Start := I;
    while I < N do
      Inc(I);
    AMedia := Trim(TGpCss.SerializeTokens(Copy(Toks, Start, N - Start)));
    Break;
  end;
end;

function WrapImportRules(ARules: TGpCssRuleList; const ALayerName, ASupportsCond, AMedia: string;
  ALayerPresent, ALayerAnonymous: Boolean): TGpCssRuleList;
var
  AR: TGpCssAtRule;

  function Wrap(const AName, APrelude: string; const AInner: TGpCssRuleList): TGpCssRuleList;
  begin
    AR := TGpCssAtRule.Create(AName, APrelude);
    AR.FHasBlock := True;
    AR.FNestedRules.Free;
    AR.FNestedRules := AInner;
    Result := TGpCssRuleList.Create(True);
    Result.Add(AR);
  end;

begin
  Result := ARules;
  if AMedia <> '' then
    Result := Wrap('media', AMedia, Result);
  if ASupportsCond <> '' then
    Result := Wrap('supports', '(' + ASupportsCond + ')', Result);
  if ALayerPresent then
  begin
    if ALayerAnonymous then
      Result := Wrap('layer', '', Result)
    else
      Result := Wrap('layer', ALayerName, Result);
  end;
end;

function ResolveImportsInto(const ASheet: TGpCssStyleSheet; const ABaseUrl: string;
  const ALoadFunc: TGpCssImportLoadFunc; var AVisited: TArray<string>): Boolean;
var
  J: Integer;
  InPhase: Boolean;
  R: TGpCssRule;
  AR: TGpCssAtRule;
  LName, Target, LayerName, SupportsCond, Media, Resolved, Text: string;
  LayerPresent, LayerAnonymous, Seen: Boolean;
  NewRules, Wrapped, BaseList: TGpCssRuleList;
  Imported: TGpCssStyleSheet;
  W: TGpCssRule;
begin
  Result := False;
  if (ASheet = nil) or not Assigned(ALoadFunc) then
    Exit;
  InPhase := True;
  NewRules := TGpCssRuleList.Create(True);
  while ASheet.FRules.Count > 0 do
  begin
    R := ASheet.FRules[0];
    if R.FImported then
    begin
      NewRules.Add(ASheet.FRules.Extract(R));
      Continue;
    end;
    AR := nil;
    LName := '';
    if R.Kind = gpCssRuleAt then
    begin
      AR := TGpCssAtRule(R);
      LName := AsciiLower(AR.Name);
    end;
    if InPhase and (AR <> nil) and not AR.HasBlock and
       ((LName = 'import') or (LName = 'charset') or (LName = 'layer')) then
    begin
      if LName = 'import' then
      begin
        ParseImportPrelude(AR.Prelude, Target, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
        if Target <> '' then
        begin
          Resolved := ResolveImportUrl(ABaseUrl, Target);
          Seen := False;
          for J := 0 to High(AVisited) do
            if AVisited[J] = Resolved then
            begin
              Seen := True;
              Break;
            end;
          if not Seen then
          begin
            SetLength(AVisited, Length(AVisited) + 1);
            AVisited[High(AVisited)] := Resolved;
            var LoadResult := ALoadFunc(Resolved);
            Text := LoadResult.Text;
            if LoadResult.Ok then
            begin
              Imported := TGpCss.ParseStyleSheet(Text);
              try
                ResolveImportsInto(Imported, Resolved, ALoadFunc, AVisited);
                BaseList := TGpCssRuleList.Create(True);
                while Imported.FRules.Count > 0 do
                begin
                  W := TGpCssRule(Imported.FRules.Extract(Imported.FRules[0]));
                  if not W.FImported then
                  begin
                    W.FImported := True;
                    W.FImportNamespaces := Imported.FNamespaces;
                    W.FImportBaseUrl := Resolved;
                  end;
                  BaseList.Add(W);
                end;
                Wrapped := WrapImportRules(BaseList, LayerName, SupportsCond, Media, LayerPresent, LayerAnonymous);
                while Wrapped.Count > 0 do
                begin
                  W := TGpCssRule(Wrapped.Extract(Wrapped[0]));
                  if not W.FImported then
                  begin
                    W.FImported := True;
                    W.FImportNamespaces := ASheet.FNamespaces;
                  end;
                  NewRules.Add(W);
                end;
                Wrapped.Free;
                Result := True;
              finally
                Imported.Free;
              end;
            end;
          end;
        end;
        // the @import rule itself is consumed by resolution
        ASheet.FRules.Delete(0);
      end
      else
        NewRules.Add(TGpCssRule(ASheet.FRules.Extract(R)));
    end
    else
    begin
      InPhase := False;
      NewRules.Add(TGpCssRule(ASheet.FRules.Extract(R)));
    end;
  end;
  ASheet.FRules.Free;
  ASheet.FRules := NewRules;
  LinkSheetParents(ASheet);
  if Result then
    BumpCssSerial;
end;

class function TGpCss.ResolveImports(const ASheet: TGpCssStyleSheet; const ABaseUrl: string;
  const ALoadFunc: TGpCssImportLoadFunc): Boolean;
var
  Visited: TArray<string>;
begin
  Visited := nil;
  Result := ResolveImportsInto(ASheet, ABaseUrl, ALoadFunc, Visited);
end;

// ---------- selector parsing ----------

type
  TGpCssSelParser = class
  private
    FToks: TGpCssTokenList;
    FPos: Integer;
    FValid: Boolean;
    FNamespaces: TArray<TGpCssNamespace>;
    FDefaultNamespace: TGpCssNamespaceConstraint;
    FIgnoreSubjectDefault: Boolean;
    function Peek: TGpCssTokenKind; inline;
    function CurTok: TGpCssToken; inline;
    procedure SkipWs;
    function ParseQualifiedName(AAttribute: Boolean; out AName: string;
      out ANamespace: TGpCssNamespaceConstraint; out AUniversal: Boolean): Boolean;
    function ParseSimpleSelector(var Simple: TGpCssSimpleSelector): Boolean;
    function ParseCompound: TGpCssCompoundSelector;
    function ParseComplex: TGpCssComplexSelector;
  public
    constructor Create(const AToks: TGpCssTokenList; const ANamespaces: TArray<TGpCssNamespace>;
      AIgnoreSubjectDefault: Boolean);
    function ParseSelectorList: TGpCssSelectorList;
  end;

constructor TGpCssSelParser.Create(const AToks: TGpCssTokenList;
  const ANamespaces: TArray<TGpCssNamespace>; AIgnoreSubjectDefault: Boolean);
begin
  inherited Create;
  FToks := AToks;
  FValid := True;
  FNamespaces := ANamespaces;
  FIgnoreSubjectDefault := AIgnoreSubjectDefault;
  FindNamespace(FNamespaces, '', FDefaultNamespace);
end;

function TGpCssSelParser.Peek: TGpCssTokenKind;
begin
  if FPos < Length(FToks) then
    Result := FToks[FPos].Kind
  else
    Result := gpCssEof;
end;

function TGpCssSelParser.CurTok: TGpCssToken;
begin
  if FPos < Length(FToks) then
    Result := FToks[FPos]
  else
  begin
    Result.Kind := gpCssEof;
    Result.Value := '';
    Result.Number := 0;
    Result.UnitName := '';
    Result.Repr := '';
    Result.Flag := '';
    Result.StartPos := 0;
    Result.EndPos := 0;
  end;
end;

procedure TGpCssSelParser.SkipWs;
begin
  while Peek = gpCssWhitespace do
    Inc(FPos);
end;

// An+B microsyntax (strict, token-based; 30.a)
function IsIntegerRepr(const T: TGpCssToken): Boolean;
begin
  Result := (Pos('.', T.Repr) = 0) and (Pos('e', T.Repr) = 0) and (Pos('E', T.Repr) = 0) and
    (T.Number = Trunc(T.Number));
end;

class function TGpCss.TryParseAnPlusB(const S: string; out A, B: Integer): Boolean;
var
  Toks: TGpCssTokenList;
  I, N, Sign: Integer;

  procedure SkipWs(var J: Integer);
  begin
    while (J < N) and (Toks[J].Kind = gpCssWhitespace) do
      Inc(J);
  end;

  function AtEnd(J: Integer): Boolean;
  begin
    SkipWs(J);
    Result := J >= N;
  end;

begin
  Result := False;
  A := 0;
  B := 0;
  Toks := Tokenize(S);
  // drop EOF token(s)
  var M := 0;
  var K: TGpCssToken;
  var WithoutEof: TGpCssTokenList := nil;
  for K in Toks do
    if K.Kind <> gpCssEof then
    begin
      SetLength(WithoutEof, M + 1);
      WithoutEof[M] := K;
      Inc(M);
    end;
  Toks := WithoutEof;
  N := Length(Toks);
  I := 0;
  SkipWs(I);
  if I >= N then
    Exit;
  // odd / even
  if (Toks[I].Kind = gpCssIdent) and AsciiEqCI(Toks[I].Value, 'odd') then
  begin
    Inc(I);
    if not AtEnd(I) then
      Exit;
    A := 2;
    B := 1;
    Exit(True);
  end;
  if (Toks[I].Kind = gpCssIdent) and AsciiEqCI(Toks[I].Value, 'even') then
  begin
    Inc(I);
    if not AtEnd(I) then
      Exit;
    A := 2;
    B := 0;
    Exit(True);
  end;
  // consume the A part
  if Toks[I].Kind = gpCssNumber then
  begin
    if not IsIntegerRepr(Toks[I]) then
      Exit;
    A := 0;
    B := Round(Toks[I].Number);
    Inc(I);
    if not AtEnd(I) then
      Exit;
    Exit(True);
  end;
  // The A part may carry a B suffix glued into the same token
  // (dimension unit `n-1`, ident `-n-1`): Rest holds that suffix.
  var Rest: string := '';
  if Toks[I].Kind = gpCssDimension then
  begin
    var U := LowerCase(Toks[I].UnitName);
    if (Length(U) < 1) or (U[1] <> 'n') then
      Exit;
    if not IsIntegerRepr(Toks[I]) then
      Exit;
    A := Round(Toks[I].Number);
    Rest := Copy(U, 2, MaxInt);
    Inc(I);
  end
  else if Toks[I].Kind = gpCssIdent then
  begin
    var V := LowerCase(Toks[I].Value);
    if V = 'n' then
      A := 1
    else if V = '-n' then
      A := -1
    else if V.StartsWith('n') and (Length(V) > 1) and ((V[2] = '+') or (V[2] = '-')) then
    begin
      A := 1;
      Rest := Copy(V, 2, MaxInt);
    end
    else if V.StartsWith('-n') and (Length(V) > 2) and ((V[3] = '+') or (V[3] = '-')) then
    begin
      A := -1;
      Rest := Copy(V, 3, MaxInt);
    end
    else
      Exit;
    Inc(I);
  end
  else if (Toks[I].Kind = gpCssDelim) and ((Toks[I].Value = '+') or (Toks[I].Value = '-')) then
  begin
    // sign must touch the n (no whitespace token between)
    if Toks[I].Value = '+' then
      Sign := 1
    else
      Sign := -1;
    Inc(I);
    if (I >= N) or (Toks[I].Kind <> gpCssIdent) then
      Exit;
    var V2 := LowerCase(Toks[I].Value);
    if V2 = 'n' then
      A := Sign
    else if V2.StartsWith('n') and (Length(V2) > 1) and ((V2[2] = '+') or (V2[2] = '-')) then
    begin
      A := Sign;
      Rest := Copy(V2, 2, MaxInt);
    end
    else
      Exit;
    Inc(I);
  end
  else
    Exit;
  // B suffix glued into the A token: [+-]digits, or a lone sign whose
  // magnitude is the following number token.
  if Rest <> '' then
  begin
    if (Rest = '+') or (Rest = '-') then
    begin
      if Rest = '+' then
        Sign := 1
      else
        Sign := -1;
      SkipWs(I);
      if (I >= N) or (Toks[I].Kind <> gpCssNumber) then
        Exit;
      if not IsIntegerRepr(Toks[I]) then
        Exit;
      if (Length(Toks[I].Repr) > 0) and ((Toks[I].Repr[1] = '+') or (Toks[I].Repr[1] = '-')) then
        Exit; // double sign
      B := Sign * Round(Toks[I].Number);
      Inc(I);
      if not AtEnd(I) then
        Exit;
      Exit(True);
    end;
    var DigitsOk := (Length(Rest) >= 2) and ((Rest[1] = '+') or (Rest[1] = '-'));
    var D := 2;
    while DigitsOk and (D <= Length(Rest)) do
    begin
      if not IsDigit(Rest[D]) then
        DigitsOk := False;
      Inc(D);
    end;
    if not DigitsOk then
      Exit;
    B := StrToIntDef(Rest, 0);
    if not AtEnd(I) then
      Exit;
    Exit(True);
  end;
  // optional B part
  SkipWs(I);
  if I >= N then
  begin
    B := 0;
    Exit(True);
  end;
  if Toks[I].Kind = gpCssNumber then
  begin
    if not IsIntegerRepr(Toks[I]) then
      Exit;
    B := Round(Toks[I].Number);
    Inc(I);
    if not AtEnd(I) then
      Exit;
    Exit(True);
  end;
  if (Toks[I].Kind = gpCssDelim) and ((Toks[I].Value = '+') or (Toks[I].Value = '-')) then
  begin
    if Toks[I].Value = '+' then
      Sign := 1
    else
      Sign := -1;
    Inc(I);
    SkipWs(I);
    if (I >= N) or (Toks[I].Kind <> gpCssNumber) then
      Exit;
    if not IsIntegerRepr(Toks[I]) then
      Exit;
    B := Sign * Round(Toks[I].Number);
    Inc(I);
    if not AtEnd(I) then
      Exit;
    Exit(True);
  end;
  Result := False;
end;

function ParseAnPlusB(const S: string; var A, B: Integer): Boolean;
begin
  Result := TGpCss.TryParseAnPlusB(S, A, B);
end;

// Splits `:nth-child(An+B of S)` at the top-level `of` keyword (31.c):
// depth-0, string-aware, whitespace-delimited, case-insensitive.
function SplitNthOfArg(const S: string; out AAnB, ASel: string): Boolean;
var
  Depth, I: Integer;
  Quote: Char;
  Lower: string;
begin
  Result := False;
  AAnB := '';
  ASel := '';
  Depth := 0;
  Quote := #0;
  Lower := AsciiLower(S);
  for I := 1 to Length(S) do
  begin
    var Ch := S[I];
    if Quote <> #0 then
    begin
      if (Ch = Quote) and (S[I - 1] <> '\') then
        Quote := #0;
      Continue;
    end;
    if (Ch = '"') or (Ch = '''') then
      Quote := Ch
    else if (Ch = '(') or (Ch = '[') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') then
    begin
      if Depth > 0 then
        Dec(Depth);
    end
    else if (Depth = 0) and (I + 2 <= Length(S)) and (Copy(Lower, I, 2) = 'of') and
      (I > 1) and (S[I - 1] <= ' ') and (S[I + 2] <= ' ') then
    begin
      AAnB := Trim(Copy(S, 1, I - 1));
      ASel := Trim(Copy(S, I + 2, MaxInt));
      Exit(True);
    end;
  end;
end;

function TGpCssSelParser.ParseQualifiedName(AAttribute: Boolean; out AName: string;
  out ANamespace: TGpCssNamespaceConstraint; out AUniversal: Boolean): Boolean;
var
  Prefix: TGpCssToken;
  HasBar: Boolean;

  function DelimAt(AIndex: Integer; const AValue: string): Boolean;
  begin
    Result := (AIndex < Length(FToks)) and (FToks[AIndex].Kind = gpCssDelim) and
      (FToks[AIndex].Value = AValue);
  end;

begin
  ANamespace := Default(TGpCssNamespaceConstraint);
  if AAttribute then
    ANamespace.Restricted := True
  else
    ANamespace := FDefaultNamespace;

  if DelimAt(FPos, '|') then
  begin
    ANamespace.Restricted := True;
    ANamespace.URI := '';
    Inc(FPos);
  end
  else if (Peek = gpCssIdent) or DelimAt(FPos, '*') then
  begin
    Prefix := CurTok;
    HasBar := DelimAt(FPos + 1, '|') and not (AAttribute and DelimAt(FPos + 2, '='));
    if HasBar then
    begin
      Inc(FPos, 2);
      if Prefix.Kind = gpCssDelim then
        ANamespace.Restricted := False
      else if not FindNamespace(FNamespaces, Prefix.Value, ANamespace) then
        Exit(False);
    end;
  end;

  AUniversal := not AAttribute and DelimAt(FPos, '*');
  Result := (Peek = gpCssIdent) or AUniversal;
  if Result then
  begin
    AName := CurTok.Value;
    Inc(FPos);
  end;
end;

function TGpCssSelParser.ParseSimpleSelector(var Simple: TGpCssSimpleSelector): Boolean;
var
  T: TGpCssToken;
  PseudoName: string;
  ArgToks: TGpCssTokenList;
  Depth: Integer;
  Universal: Boolean;
begin
  Result := False;
  T := CurTok;
  if T.Kind = gpCssDelim then
  begin
    if T.Value = '.' then
    begin
      // class
      Inc(FPos);
      if Peek <> gpCssIdent then
      begin
        FValid := False;
        Exit;
      end;
      Simple.Kind := gpCssSimpleClass;
      Simple.Name := CurTok.Value;
      Inc(FPos);
      Result := True;
    end;
    Exit;
  end;
  if T.Kind = gpCssHash then
  begin
    Simple.Kind := gpCssSimpleId;
    Simple.Name := T.Value;
    Inc(FPos);
    Result := True;
    Exit;
  end;
  if T.Kind = gpCssOpenSquare then
  begin
    // attribute selector
    Inc(FPos);
    SkipWs;
    if not ParseQualifiedName(True, Simple.AttrName, Simple.Namespace, Universal) then
    begin
      FValid := False;
      while (Peek <> gpCssEof) and (Peek <> gpCssCloseSquare) do
        Inc(FPos);
      if Peek = gpCssCloseSquare then
        Inc(FPos);
      Exit;
    end;
    Simple.Kind := gpCssSimpleAttr;
    Simple.AttrOp := gpCssAttrExists;
    Simple.AttrValue := '';
    Simple.AttrCaseInsensitive := False;
    SkipWs;
    if Peek = gpCssCloseSquare then
    begin
      Inc(FPos);
      Result := True;
      Exit;
    end;
    // operator
    if Peek = gpCssDelim then
    begin
      var Op := CurTok.Value;
      Inc(FPos);
      if (Peek = gpCssDelim) and (CurTok.Value = '=') then
      begin
        // ~= |= ^= $= *=
        if Op = '~' then
          Simple.AttrOp := gpCssAttrIncludes
        else if Op = '|' then
          Simple.AttrOp := gpCssAttrDashMatch
        else if Op = '^' then
          Simple.AttrOp := gpCssAttrPrefix
        else if Op = '$' then
          Simple.AttrOp := gpCssAttrSuffix
        else if Op = '*' then
          Simple.AttrOp := gpCssAttrSubstring
        else
        begin
          FValid := False;
        end;
        Inc(FPos);
      end
      else if Op = '=' then
        Simple.AttrOp := gpCssAttrEquals
      else
      begin
        FValid := False;
      end;
    end
    else
    begin
      FValid := False;
    end;
    SkipWs;
    // value
    if Peek = gpCssString then
    begin
      Simple.AttrValue := CurTok.Value;
      Inc(FPos);
    end
    else if Peek = gpCssIdent then
    begin
      Simple.AttrValue := CurTok.Value;
      Inc(FPos);
    end
    else if Peek = gpCssNumber then
    begin
      Simple.AttrValue := CurTok.Repr;
      Inc(FPos);
    end
    else
    begin
      FValid := False;
    end;
    SkipWs;
    // optional case flag i/s
    if Peek = gpCssIdent then
    begin
      if AsciiEqCI(CurTok.Value, 'i') then
        Simple.AttrCaseInsensitive := True
      else if AsciiEqCI(CurTok.Value, 's') then
        Simple.AttrCaseInsensitive := False
      else
        FValid := False;
      Inc(FPos);
      SkipWs;
    end;
    if Peek = gpCssCloseSquare then
      Inc(FPos)
    else
      FValid := False;
    Result := FValid;
    Exit;
  end;
  if T.Kind = gpCssColon then
  begin
    Inc(FPos);
    // pseudo-element '::'
    if Peek = gpCssColon then
    begin
      Inc(FPos);
      if Peek = gpCssFunction then
      begin
        // functional pseudo-element: only ::slotted(<compound>) is supported
        PseudoName := AsciiLower(CurTok.Value);
        if PseudoName <> 'slotted' then
        begin
          FValid := False;
          Exit;
        end;
        Inc(FPos);
        Depth := 1;
        ArgToks := nil;
        while FPos < Length(FToks) do
        begin
          if (FToks[FPos].Kind = gpCssOpenParen) or (FToks[FPos].Kind = gpCssFunction) then
            Inc(Depth)
          else if FToks[FPos].Kind = gpCssCloseParen then
          begin
            Dec(Depth);
            if Depth = 0 then
              Break;
          end;
          SetLength(ArgToks, Length(ArgToks) + 1);
          ArgToks[High(ArgToks)] := FToks[FPos];
          Inc(FPos);
        end;
        if FPos < Length(FToks) then
          Inc(FPos); // past ')'
        TrimWsEnds(ArgToks);
        Simple.Kind := gpCssSimplePseudoElement;
        Simple.Name := PseudoName;
        Simple.Arg := TGpCss.SerializeTokens(ArgToks);
        if Length(ParseSelectors(Simple.Arg, FNamespaces)) = 0 then
          FValid := False;
        Result := True;
        Exit;
      end;
      if Peek <> gpCssIdent then
      begin
        FValid := False;
        Exit;
      end;
      Simple.Kind := gpCssSimplePseudoElement;
      Simple.Name := AsciiLower(CurTok.Value);
      Inc(FPos);
      Result := True;
      Exit;
    end;
    // legacy pseudo-elements
    if Peek = gpCssIdent then
    begin
      PseudoName := AsciiLower(CurTok.Value);
      if (PseudoName = 'before') or (PseudoName = 'after') or (PseudoName = 'first-line') or (PseudoName = 'first-letter') then
      begin
        Simple.Kind := gpCssSimplePseudoElement;
        Simple.Name := PseudoName;
        Inc(FPos);
        Result := True;
        Exit;
      end;
    end;
    // pseudo-class
    ArgToks := nil;
    if Peek = gpCssIdent then
    begin
      PseudoName := AsciiLower(CurTok.Value);
      Inc(FPos);
      Simple.Kind := gpCssSimplePseudoClass;
      Simple.Name := PseudoName;
      Result := True;
    end
    else if Peek = gpCssFunction then
    begin
      PseudoName := AsciiLower(CurTok.Value);
      Inc(FPos);
      // capture raw arg tokens until matching ')'
      Depth := 1;
      ArgToks := nil;
      while FPos < Length(FToks) do
      begin
        if (FToks[FPos].Kind = gpCssOpenParen) or (FToks[FPos].Kind = gpCssFunction) then
          Inc(Depth)
        else if FToks[FPos].Kind = gpCssCloseParen then
        begin
          Dec(Depth);
          if Depth = 0 then
            Break;
        end;
        SetLength(ArgToks, Length(ArgToks) + 1);
        ArgToks[High(ArgToks)] := FToks[FPos];
        Inc(FPos);
      end;
      if FPos < Length(FToks) then
        Inc(FPos); // past ')'
      Simple.Kind := gpCssSimplePseudoClass;
      Simple.Name := PseudoName;
      TrimWsEnds(ArgToks);
      Simple.Arg := TGpCss.SerializeTokens(ArgToks);
      // An+B for nth-*; `:nth-child(An+B of S)` keeps S for filtering (31.c),
      // `of S` on the *-of-type forms is invalid per spec.
      if (PseudoName = 'nth-child') or (PseudoName = 'nth-last-child') or (PseudoName = 'nth-of-type') or (PseudoName = 'nth-last-of-type') then
      begin
        var AA, BB: Integer;
        var AnBPart, OfPart: string;
        var NthArg := Simple.Arg;
        if SplitNthOfArg(Simple.Arg, AnBPart, OfPart) then
        begin
          if (PseudoName = 'nth-child') or (PseudoName = 'nth-last-child') then
          begin
            if OfPart = '' then
              FValid := False
            else
              Simple.NthOf := OfPart;
          end
          else
            FValid := False; // `of S` is only valid on -child forms
          NthArg := AnBPart;
        end;
        if ParseAnPlusB(NthArg, AA, BB) then
        begin
          Simple.NthA := AA;
          Simple.NthB := BB;
        end
        else
          FValid := False;
      end;
      if (Simple.NthOf <> '') and (Length(ParseSelectors(Simple.NthOf, FNamespaces)) = 0) then
        FValid := False;
      if (PseudoName = 'not') or (PseudoName = 'has') or
        (PseudoName = 'host') or (PseudoName = 'host-context') then
        if Length(ParseSelectors(Simple.Arg, FNamespaces,
          (PseudoName = 'not') or (PseudoName = 'has'))) = 0 then
          FValid := False;
      Result := True;
    end
    else
    begin
      FValid := False;
      Exit;
    end;
    Exit;
  end;
end;

function TGpCssSelParser.ParseCompound: TGpCssCompoundSelector;
var
  Simple: TGpCssSimpleSelector;
  Universal: Boolean;
begin
  Result := Default(TGpCssCompoundSelector);
  // optional leading type / universal
  SkipWs; // handled by caller
  if (Peek = gpCssIdent) or ((Peek = gpCssDelim) and
    ((CurTok.Value = '*') or (CurTok.Value = '|'))) then
  begin
    Simple := Default(TGpCssSimpleSelector);
    if not ParseQualifiedName(False, Simple.Name, Simple.Namespace, Universal) then
    begin
      FValid := False;
      Exit;
    end;
    if Universal then
      Simple.Kind := gpCssSimpleUniversal
    else
      Simple.Kind := gpCssSimpleType;
    Result.Simples := [Simple];
  end
  else
    Result.ImplicitNamespace := FDefaultNamespace;
  // remaining simple selectors
  while FPos < Length(FToks) do
  begin
    if Peek = gpCssWhitespace then
      Break;
    if (Peek = gpCssComma) or (Peek = gpCssEof) then
      Break;
    if (Peek = gpCssDelim) and ((CurTok.Value = '>') or (CurTok.Value = '+') or (CurTok.Value = '~')) then
      Break;
    if Peek = gpCssCloseParen then
      Break;
    Simple := Default(TGpCssSimpleSelector);
    if ParseSimpleSelector(Simple) then
    begin
      SetLength(Result.Simples, Length(Result.Simples) + 1);
      Result.Simples[High(Result.Simples)] := Simple;
    end
    else
      Break;
  end;
end;

function TGpCssSelParser.ParseComplex: TGpCssComplexSelector;
var
  Comb: TGpCssCombinator;
  Compound: TGpCssCompoundSelector;
  HadWs: Boolean;
  First: Boolean;
begin
  Result.Compounds := nil;
  Result.RawText := '';
  Result.Namespaces := FNamespaces;
  Comb := gpCssCombNone;
  First := True;
  while FPos < Length(FToks) do
  begin
    HadWs := False;
    while Peek = gpCssWhitespace do
    begin
      HadWs := True;
      Inc(FPos);
    end;
    if (FPos >= Length(FToks)) or (Peek = gpCssComma) or (Peek = gpCssEof) or (Peek = gpCssCloseParen) then
      Break;
    // explicit combinator
    if (Peek = gpCssDelim) and ((CurTok.Value = '>') or (CurTok.Value = '+') or (CurTok.Value = '~')) then
    begin
      if CurTok.Value = '>' then
        Comb := gpCssCombChild
      else if CurTok.Value = '+' then
        Comb := gpCssCombNextSibling
      else
        Comb := gpCssCombSubsequentSibling;
      Inc(FPos);
      SkipWs;
      // combinator must be followed by a compound
      if (FPos >= Length(FToks)) or (Peek = gpCssComma) or (Peek = gpCssEof) or (Peek = gpCssCloseParen) then
      begin
        FValid := False;
        Break;
      end;
    end
    else if not First then
    begin
      if not HadWs then
      begin
        FValid := False;
        Break;
      end;
      Comb := gpCssCombDescendant;
    end;
    Compound := ParseCompound;
    Compound.Combinator := Comb;
    if Length(Compound.Simples) = 0 then
    begin
      FValid := False;
      Break;
    end;
    SetLength(Result.Compounds, Length(Result.Compounds) + 1);
    Result.Compounds[High(Result.Compounds)] := Compound;
    Comb := gpCssCombNone;
    First := False;
  end;
  if FIgnoreSubjectDefault and (Length(Result.Compounds) > 0) then
    Result.Compounds[High(Result.Compounds)].ImplicitNamespace.Restricted := False;
end;

function TGpCssSelParser.ParseSelectorList: TGpCssSelectorList;
var
  Sel: TGpCssComplexSelector;
begin
  Result := nil;
  SkipWs;
  if FPos >= Length(FToks) then
    Exit;
  while FPos < Length(FToks) do
  begin
    Sel := ParseComplex;
    SkipWs;
    if Length(Sel.Compounds) = 0 then
      FValid := False;
    // reconstruct raw text for diagnostics
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Sel;
    if Peek = gpCssComma then
    begin
      Inc(FPos);
      SkipWs;
      if FPos >= Length(FToks) then
        FValid := False;
      Continue;
    end;
    Break;
  end;
end;

function ParseSelectors(const ASource: string; const ANamespaces: TArray<TGpCssNamespace>;
  AIgnoreSubjectDefault, AForgiving: Boolean): TGpCssSelectorList;
var
  Toks: TGpCssTokenList;
  P: TGpCssSelParser;
begin
  if AForgiving and (Pos(',', ASource) > 0) then
  begin
    Result := nil;
    for var Part in SplitSelectorListTop(ASource) do
    begin
      var Branch := ParseSelectors(Part, ANamespaces, AIgnoreSubjectDefault);
      if Length(Branch) = 1 then
        Result := Result + Branch;
    end;
    Exit;
  end;
  Toks := TGpCss.Tokenize(ASource);
  // drop EOF
  if (Length(Toks) > 0) and (Toks[High(Toks)].Kind = gpCssEof) then
    SetLength(Toks, Length(Toks) - 1);
  P := TGpCssSelParser.Create(Toks, ANamespaces, AIgnoreSubjectDefault);
  try
    Result := P.ParseSelectorList;
    if not P.FValid or (P.FPos <> Length(Toks)) then
      Result := nil;
  finally
    P.Free;
  end;
end;

class function TGpCss.ParseSelectorList(const ASource: string): TGpCssSelectorList;
begin
  Result := ParseSelectors(ASource, nil);
end;

class function TGpCss.SelectorText(const Sel: TGpCssComplexSelector): string;
begin
  Result := Sel.RawText;
end;

// ---------- specificity of parsed selectors ----------

function ParsePseudoSelectors(const S: TGpCssSimpleSelector;
  const ANamespaces: TArray<TGpCssNamespace>): TGpCssSelectorList;
begin
  if S.NthOf <> '' then
    Exit(ParseSelectors(S.NthOf, ANamespaces));
  var Forgiving := (S.Name = 'is') or (S.Name = 'where');
  Result := ParseSelectors(S.Arg, ANamespaces,
    Forgiving or (S.Name = 'not') or (S.Name = 'has'), Forgiving);
end;

function BestArgSpecificity(const ANested: TGpCssSelectorList): TGpCssSpecificity;
var
  I: Integer;
  Cur: TGpCssSpecificity;
begin
  Result := TGpCssSpecificity.Create(0, 0, 0);
  for I := 0 to High(ANested) do
  begin
    Cur := TGpCss.SpecificityOf(ANested[I]);
    if Cur.Compare(Result) > 0 then
      Result := Cur;
  end;
end;

function SpecificityOfSimple(const S: TGpCssSimpleSelector;
  const ANamespaces: TArray<TGpCssNamespace>): TGpCssSpecificity;
begin
  Result := TGpCssSpecificity.Create(0, 0, 0);
  case S.Kind of
    gpCssSimpleId:
      Result.A := 1;
    gpCssSimpleClass, gpCssSimpleAttr:
      Result.B := 1;
    gpCssSimpleType:
      Result.C := 1;
    gpCssSimplePseudoElement:
      begin
        Result.C := 1;
        if S.Name = 'slotted' then
        begin
          // ::slotted(<compound>): pseudo-element plus argument specificity
          var ArgSpec := BestArgSpecificity(ParsePseudoSelectors(S, ANamespaces));
          Result.A := Result.A + ArgSpec.A;
          Result.B := Result.B + ArgSpec.B;
          Result.C := Result.C + ArgSpec.C;
        end;
      end;
    gpCssSimplePseudoClass:
      begin
        if S.Name = 'where' then
          Exit; // :where adds nothing
        if (S.Name = 'host') or (S.Name = 'host-context') then
        begin
          // :host / :host-context(<compound>): pseudo-class plus argument
          Result.B := 1;
          if S.Arg <> '' then
          begin
            var ArgSpec2 := BestArgSpecificity(ParsePseudoSelectors(S, ANamespaces));
            Result.A := Result.A + ArgSpec2.A;
            Result.B := Result.B + ArgSpec2.B;
            Result.C := Result.C + ArgSpec2.C;
          end;
          Exit;
        end;
        if (S.Name = 'not') or (S.Name = 'is') or (S.Name = 'has') then
        begin
          // add specificity of most specific argument
          Result := BestArgSpecificity(ParsePseudoSelectors(S, ANamespaces));
          Exit;
        end;
        if ((S.Name = 'nth-child') or (S.Name = 'nth-last-child')) and (S.NthOf <> '') then
        begin
          // :nth-child(An+B of S): the pseudo-class plus the most
          // specific selector in S (Selectors 4).
          Result.B := 1;
          var OfSpec := BestArgSpecificity(ParsePseudoSelectors(S, ANamespaces));
          Result.A := Result.A + OfSpec.A;
          Result.B := Result.B + OfSpec.B;
          Result.C := Result.C + OfSpec.C;
          Exit;
        end;
        Result.B := 1; // ordinary pseudo-class
      end;
  end;
end;

class function TGpCss.SpecificityOf(const Sel: TGpCssComplexSelector): TGpCssSpecificity;
var
  I, J: Integer;
  S: TGpCssSpecificity;
begin
  Result := TGpCssSpecificity.Create(0, 0, 0);
  for I := 0 to High(Sel.Compounds) do
    for J := 0 to High(Sel.Compounds[I].Simples) do
    begin
      S := SpecificityOfSimple(Sel.Compounds[I].Simples[J], Sel.Namespaces);
      Result.A := Result.A + S.A;
      Result.B := Result.B + S.B;
      Result.C := Result.C + S.C;
    end;
end;

class function TGpCss.Specificity(const ASelectorText: string): TGpCssSpecificity;
var
  Sels: TGpCssSelectorList;
begin
  Result := TGpCssSpecificity.Create(0, 0, 0);
  Sels := ParseSelectorList(ASelectorText);
  if Length(Sels) = 0 then
    Exit;
  Result := SpecificityOf(Sels[0]);
end;

// ---------- matching ----------

function AsciiEq(const A, B: string): Boolean; inline;
begin
  Result := AsciiLower(A) = AsciiLower(B);
end;

function ElementTag(const E: TGpElement): string; inline;
begin
  Result := AsciiLower(E.TagName);
end;

function SameElementType(const A, B: TGpElement): Boolean;
begin
  Result := (A.NamespaceURI = B.NamespaceURI) and (A.LocalName = B.LocalName);
end;

// The document at the top of E's parent chain (nil when detached).
// Parent-chain objects are owned by the tree, so this never dereferences
// a possibly-freed OwnerDocument pointer.
function RootDocumentOf(const E: TGpElement): TGpDocument;
var
  N: TGpNode;
begin
  Result := nil;
  N := E;
  if N = nil then
    Exit;
  while N.Parent <> nil do
    N := N.Parent;
  if N.Kind = gpNodeDocument then
    Result := TGpDocument(N);
end;

function HtmlNameMatching(const E: TGpElement): Boolean;
begin
  Result := GpUsesHtmlNamespace(E);
  if Result then
  begin
    var Doc := RootDocumentOf(E);
    Result := (Doc = nil) or (Doc.ContentType = 'text/html');
  end;
end;

// Quirks mode: #id and .class selectors match ASCII case-insensitively for
// HTML-namespace elements (Selectors spec). getElementById stays exact.
function QuirksInsensitiveMatch(const E: TGpElement): Boolean;
var
  Doc: TGpDocument;
begin
  Doc := E.OwnerDocument;
  Result := (Doc <> nil) and (Doc.Mode = gpDocQuirks) and
    ((E.NamespaceURI = '') or (E.NamespaceURI = 'http://www.w3.org/1999/xhtml'));
end;

function HasClassToken(const E: TGpElement; const AName: string): Boolean;
var
  Cls: TArray<string>;
  I: Integer;
  Insensitive: Boolean;
begin
  Cls := E.ClassTokens;
  Insensitive := QuirksInsensitiveMatch(E);
  for I := 0 to High(Cls) do
    if Insensitive then
    begin
      if AsciiEq(Cls[I], AName) then
        Exit(True);
    end
    else if Cls[I] = AName then
      Exit(True);
  Result := False;
end;

function ElementSiblings(const E: TGpElement): TArray<TGpElement>;
var
  P: TGpNode;
  C: TGpNode;
begin
  Result := nil;
  if E.Parent = nil then
    Exit;
  P := E.Parent;
  for C in P.ChildNodes do
    if C.Kind = gpNodeElement then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := TGpElement(C);
    end;
end;

function SiblingIndex(const E: TGpElement): Integer; // 1-based among element siblings
var
  Sibs: TArray<TGpElement>;
  I: Integer;
begin
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
      Exit(I + 1);
  Result := 1;
end;

function SiblingIndexFromEnd(const E: TGpElement): Integer;
var
  Sibs: TArray<TGpElement>;
  I: Integer;
begin
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
      Exit(Length(Sibs) - I);
  Result := 1;
end;

function SiblingIndexOfType(const E: TGpElement): Integer;
var
  Sibs: TArray<TGpElement>;
  I, N: Integer;
begin
  N := 0;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
  begin
    if SameElementType(Sibs[I], E) then
    begin
      Inc(N);
      if Sibs[I] = E then
        Exit(N);
    end;
  end;
  Result := 1;
end;

function SiblingIndexOfTypeFromEnd(const E: TGpElement): Integer;
var
  Sibs: TArray<TGpElement>;
  I, N: Integer;
begin
  N := 0;
  Sibs := ElementSiblings(E);
  for I := High(Sibs) downto 0 do
  begin
    if SameElementType(Sibs[I], E) then
    begin
      Inc(N);
      if Sibs[I] = E then
        Exit(N);
    end;
  end;
  Result := 1;
end;

function SiblingCount(const E: TGpElement): Integer;
var
  Sibs: TArray<TGpElement>;
begin
  Sibs := ElementSiblings(E);
  Result := Length(Sibs);
end;

function SiblingCountOfType(const E: TGpElement): Integer;
var
  Sibs: TArray<TGpElement>;
  I, N: Integer;
begin
  N := 0;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if SameElementType(Sibs[I], E) then
      Inc(N);
  Result := N;
end;

function PrevSiblingElement(const E: TGpElement): TGpElement;
var
  Sibs: TArray<TGpElement>;
  I: Integer;
begin
  Result := nil;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
    begin
      if I > 0 then
        Result := Sibs[I - 1];
      Exit;
    end;
end;

function PrevSiblingElements(const E: TGpElement): TArray<TGpElement>;
var
  Sibs: TArray<TGpElement>;
  I, J: Integer;
begin
  Result := nil;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
    begin
      SetLength(Result, I);
      for J := 0 to I - 1 do
        Result[J] := Sibs[J];
      Exit;
    end;
end;

function MatchesNth(Index, Count, A, B: Integer): Boolean;
var
  K: Integer;
begin
  if (Index < 1) or (Index > Count) then
    Exit(False);
  if A = 0 then
    Exit(Index = B);
  K := Index - B;
  if A = 1 then
    Exit(K >= 0);
  Result := (K mod A = 0) and (K div A >= 0);
end;

function IsEmptyElement(const E: TGpElement): Boolean;
var
  C: TGpNode;
begin
  for C in E.ChildNodes do
  begin
    if C.Kind = gpNodeElement then
      Exit(False);
    if (C.Kind = gpNodeText) and (C.Data <> '') then
      Exit(False);
    if C.Kind = gpNodeCData then
      Exit(False);
  end;
  Result := True;
end;

function IsRootElement(const E: TGpElement): Boolean;
var
  Doc: TGpDocument;
begin
  Result := False;
  if (E.Parent <> nil) and (E.Parent.Kind = gpNodeDocument) then
  begin
    Doc := E.OwnerDocument;
    if (Doc <> nil) and (Doc.DocumentElement = E) then
      Result := True;
  end;
end;

function SplitTopLevel(const S: string; const Keyword: string): TArray<string>; forward;

// ---- element state helpers (31.a/31.c) ----

// 0 = Hovered, 1 = Active, 2 = Focused. :hover/:active/:focus-within
// match an element when it or a descendant carries the state.
function SelfOrDescendantState(const E: TGpElement; const AKind: Integer): Boolean;
var
  C: TGpNode;
  Flag: Boolean;
begin
  Result := False;
  if E = nil then
    Exit;
  case AKind of
    0: Flag := E.Hovered;
    1: Flag := E.Active;
  else
    Flag := E.Focused;
  end;
  if Flag then
    Exit(True);
  for C in E.ChildNodes do
    if (C.Kind = gpNodeElement) and SelfOrDescendantState(TGpElement(C), AKind) then
      Exit(True);
end;

function IsLinkElement(const E: TGpElement): Boolean;
var
  Tag: string;
begin
  Tag := ElementTag(E);
  Result := ((Tag = 'a') or (Tag = 'area') or (Tag = 'link')) and E.HasAttribute('href');
end;

function InputTypeAttr(const E: TGpElement): string;
begin
  Result := AsciiLower(E.GetAttributeOrDefault('type', ''));
  if Result = '' then
    Result := 'text';
end;

// Elements the :disabled/:enabled pseudo-classes apply to (Selectors 4
// §13.2 subset): button, input (not hidden), select, textarea, optgroup,
// option.
function IsDisabledCandidate(const E: TGpElement): Boolean;
var
  Tag: string;
begin
  Tag := ElementTag(E);
  Result := (Tag = 'button') or (Tag = 'select') or (Tag = 'textarea') or
    (Tag = 'optgroup') or (Tag = 'option') or
    ((Tag = 'input') and (InputTypeAttr(E) <> 'hidden'));
end;

function IsInFirstLegendOf(const E, AFieldset: TGpElement): Boolean;
var
  C, N: TGpNode;
  Legend: TGpElement;
begin
  Result := False;
  Legend := nil;
  for C in AFieldset.ChildNodes do
    if (C.Kind = gpNodeElement) and (ElementTag(TGpElement(C)) = 'legend') then
    begin
      Legend := TGpElement(C);
      Break;
    end;
  if Legend = nil then
    Exit;
  N := E;
  while N <> nil do
  begin
    if N = Legend then
      Exit(True);
    if N = AFieldset then
      Exit;
    N := N.Parent;
  end;
end;

function IsDisabledElement(const E: TGpElement): Boolean;
var
  P: TGpNode;
  Tag: string;
begin
  Result := False;
  if E = nil then
    Exit;
  if IsDisabledCandidate(E) and E.HasAttribute('disabled') then
    Exit(True);
  Tag := ElementTag(E);
  P := E.Parent;
  while P <> nil do
  begin
    if P.Kind = gpNodeElement then
    begin
      var Anc := TGpElement(P);
      var AncTag := ElementTag(Anc);
      if (Tag = 'option') and (AncTag = 'optgroup') and Anc.HasAttribute('disabled') then
        Exit(True);
      if (AncTag = 'fieldset') and Anc.HasAttribute('disabled') and not IsInFirstLegendOf(E, Anc) then
        Exit(True);
    end;
    P := P.Parent;
  end;
end;

// Nearest ancestor-or-self `lang`/`xml:lang` value ('' when none).
function ElementLanguage(const E: TGpElement): string;
var
  N: TGpNode;
  V: string;
begin
  Result := '';
  N := E;
  while N <> nil do
  begin
    if N.Kind = gpNodeElement then
    begin
      var El := TGpElement(N);
      if El.GetAttribute('lang', V) and (Trim(V) <> '') then
        Exit(Trim(V));
      if El.GetAttributeNS('http://www.w3.org/XML/1998/namespace', 'lang', V) and (Trim(V) <> '') then
        Exit(Trim(V));
      if El.GetAttribute('xml:lang', V) and (Trim(V) <> '') then
        Exit(Trim(V));
    end;
    N := N.Parent;
  end;
end;

function SplitArgList(const S: string): TArray<string>;
var
  Depth, I, Start: Integer;
  Quote: Char;
begin
  Result := nil;
  Depth := 0;
  Quote := #0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
  begin
    var Ch := #0;
    if I <= Length(S) then
      Ch := S[I];
    if Quote <> #0 then
    begin
      if (Ch = Quote) and (I >= 2) and (S[I - 1] <> '\') then
        Quote := #0;
    end
    else if (Ch = '"') or (Ch = '''') then
      Quote := Ch
    else if (Ch = '(') or (Ch = '[') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') then
    begin
      if Depth > 0 then
        Dec(Depth);
    end;
    if (I > Length(S)) or ((Ch = ',') and (Depth = 0) and (Quote = #0)) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(Copy(S, Start, I - Start));
      Start := I + 1;
    end;
  end;
end;

function StripArgQuotes(const S: string): string;
begin
  Result := Trim(S);
  if (Length(Result) >= 2) and (((Result[1] = '"') and (Result[High(Result)] = '"')) or
    ((Result[1] = '''') and (Result[High(Result)] = ''''))) then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function FirstStrongDirection(const S: string): string;
var
  I: Integer;
  O: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    O := Ord(S[I]);
    if ((O >= $0590) and (O <= $08FF)) or ((O >= $FB1D) and (O <= $FDFF)) or
      ((O >= $FE70) and (O <= $FEFC)) or ((O >= $0700) and (O <= $074F)) then
      Exit('rtl');
    if ((O >= Ord('A')) and (O <= Ord('Z'))) or ((O >= Ord('a')) and (O <= Ord('z'))) or
      ((O >= $00C0) and (O <= $024F)) or ((O >= $0370) and (O <= $167F)) then
      Exit('ltr');
  end;
end;

// Computed directionality for :dir() (31.c): nearest dir attribute
// (auto = first strong character of the element's text — staged subset
// without the full bidi algorithm); 'ltr' when nothing says otherwise.
function ElementDirection(const E: TGpElement): string;
var
  N: TGpNode;
  V: string;
begin
  Result := 'ltr';
  N := E;
  while N <> nil do
  begin
    if N.Kind = gpNodeElement then
    begin
      var El := TGpElement(N);
      if El.GetAttribute('dir', V) then
      begin
        V := AsciiLower(Trim(V));
        if (V = 'ltr') or (V = 'rtl') then
          Exit(V);
        if V = 'auto' then
        begin
          Result := FirstStrongDirection(El.TextContent);
          if Result = '' then
            Result := 'ltr';
          Exit;
        end;
        // invalid dir value: treated as absent here (staged)
      end;
    end;
    N := N.Parent;
  end;
end;

// :nth-child(An+B of S) filtered sibling indexing (31.c). Counts only
// siblings matching S; the element itself must match S.
function FilteredSiblingIndex(const E: TGpElement; const Sels: TGpCssSelectorList; const AFromEnd: Boolean; out AIndex, ACount: Integer): Boolean;
var
  Sibs: TArray<TGpElement>;
  I, N: Integer;
begin
  Result := False;
  AIndex := 0;
  ACount := 0;
  Sibs := ElementSiblings(E);
  N := 0;
  if not AFromEnd then
  begin
    for I := 0 to High(Sibs) do
      if TGpCss.MatchesListScope(Sibs[I], Sels, E) then
      begin
        Inc(N);
        Inc(ACount);
        if Sibs[I] = E then
        begin
          AIndex := N;
          Result := True;
        end;
      end;
  end
  else
  begin
    for I := High(Sibs) downto 0 do
      if TGpCss.MatchesListScope(Sibs[I], Sels, E) then
      begin
        Inc(N);
        Inc(ACount);
        if Sibs[I] = E then
        begin
          AIndex := N;
          Result := True;
        end;
      end;
  end;
end;

// :has(<relative-selector-list>): each relative selector is anchored at
// the :has element as :scope (31.c): an omitted leading combinator is
// the descendant combinator, an explicit :scope first compound is used
// as written.
function HasScopeSimple(const Sel: TGpCssComplexSelector): Boolean;
var
  I: Integer;
begin
  Result := False;
  if Length(Sel.Compounds) = 0 then
    Exit;
  for I := 0 to High(Sel.Compounds[0].Simples) do
    if (Sel.Compounds[0].Simples[I].Kind = gpCssSimplePseudoClass) and
      (Sel.Compounds[0].Simples[I].Name = 'scope') then
      Exit(True);
end;
function NextSiblingElement(const E: TGpElement): TGpElement;
var
  Sibs: TArray<TGpElement>;
  I: Integer;
begin
  Result := nil;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
    begin
      if I < High(Sibs) then
        Result := Sibs[I + 1];
      Exit;
    end;
end;

function SubsequentSiblingElements(const E: TGpElement): TArray<TGpElement>;
var
  Sibs: TArray<TGpElement>;
  I, J: Integer;
begin
  Result := nil;
  Sibs := ElementSiblings(E);
  for I := 0 to High(Sibs) do
    if Sibs[I] = E then
    begin
      SetLength(Result, Length(Sibs) - I - 1);
      for J := 0 to Length(Result) - 1 do
        Result[J] := Sibs[I + 1 + J];
      Exit;
    end;
end;

procedure CollectDescendantElements(const E: TGpElement; var Arr: TArray<TGpElement>);
var
  I: Integer;
  C: TGpNode;
  ChildEl: TGpElement;
begin
  for I := 0 to E.ChildCount - 1 do
  begin
    C := E.Child[I];
    if C.Kind <> gpNodeElement then
      Continue;
    ChildEl := TGpElement(C);
    SetLength(Arr, Length(Arr) + 1);
    Arr[High(Arr)] := ChildEl;
    CollectDescendantElements(ChildEl, Arr);
  end;
end;

function DirectChildElements(const E: TGpElement): TArray<TGpElement>;
var
  I: Integer;
  C: TGpNode;
begin
  Result := nil;
  for I := 0 to E.ChildCount - 1 do
  begin
    C := E.Child[I];
    if C.Kind = gpNodeElement then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := TGpElement(C);
    end;
  end;
end;

function AnyMatches(const Candidates: TArray<TGpElement>; const Sels: TGpCssSelectorList; const AScope: TGpElement): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Candidates) do
    if TGpCss.MatchesListScope(Candidates[I], Sels, AScope) then
      Exit(True);
end;

function MatchHas(const E: TGpElement; const ASelectors: TGpCssSelectorList): Boolean;
var
  Comb: TGpCssCombinator;
  Cands: TArray<TGpElement>;
  ScopeCompound: TGpCssCompoundSelector;
  ScopeSimple: TGpCssSimpleSelector;
begin
  ScopeCompound := Default(TGpCssCompoundSelector);
  ScopeSimple := Default(TGpCssSimpleSelector);
  ScopeSimple.Kind := gpCssSimplePseudoClass;
  ScopeSimple.Name := 'scope';
  ScopeCompound.Simples := [ScopeSimple];
  Result := False;
  for var Sel in ASelectors do
  begin
    var Anchored := Sel;
    Comb := Sel.Compounds[0].Combinator;
    if Comb = gpCssCombNone then
      Comb := gpCssCombDescendant;
    if HasScopeSimple(Sel) then
    begin
      if Length(Sel.Compounds) >= 2 then
        Comb := Sel.Compounds[1].Combinator;
    end
    else
    begin
      Anchored.Compounds := [ScopeCompound] + Sel.Compounds;
      Anchored.Compounds[1].Combinator := Comb;
    end;
    Cands := nil;
    case Comb of
      gpCssCombChild: Cands := DirectChildElements(E);
      gpCssCombNextSibling:
        begin
          var N := NextSiblingElement(E);
          if N <> nil then
            Cands := [N];
        end;
      gpCssCombSubsequentSibling: Cands := SubsequentSiblingElements(E);
    else
      CollectDescendantElements(E, Cands);
    end;
    if AnyMatches(Cands, [Anchored], E) then
      Exit(True);
  end;
end;

// Matches a functional-pseudo argument that must be a single compound
// selector (:host(...), :host-context(...), ::slotted(...)).
function MatchArgCompound(const E: TGpElement; const Nested: TGpCssSelectorList;
  const AScope: TGpElement): Boolean;
begin
  Result := False;
  if Length(Nested) <> 1 then
    Exit;
  if Length(Nested[0].Compounds) <> 1 then
    Exit;
  if Nested[0].Compounds[0].Combinator <> gpCssCombNone then
    Exit;
  Result := TGpCss.MatchesListScope(E, Nested, AScope);
end;

function MatchHostContext(const E: TGpElement; const ANested: TGpCssSelectorList;
  const AScope: TGpElement): Boolean;
var
  N: TGpNode;
begin
  Result := False;
  if Length(ANested) = 0 then
    Exit;
  N := E;
  while N <> nil do
  begin
    if (N.Kind = gpNodeElement) and MatchArgCompound(TGpElement(N), ANested, AScope) then
      Exit(True);
    N := N.Parent;
  end;
end;

function MatchAttributeValue(const S: TGpCssSimpleSelector; AttrVal: string): Boolean;
var
  WantVal: string;
  Parts: TArray<string>;
begin
  Result := False;
  WantVal := S.AttrValue;
  if S.AttrCaseInsensitive then
  begin
    AttrVal := AsciiLower(AttrVal);
    WantVal := AsciiLower(WantVal);
  end;
  case S.AttrOp of
    gpCssAttrExists:
      Result := True;
    gpCssAttrEquals:
      Result := AttrVal = WantVal;
    gpCssAttrIncludes:
      begin
        if WantVal = '' then
          Exit(False);
        Parts := AttrVal.Split([#9, #10, #12, #13, ' ']);
        for var Part in Parts do
          if Part = WantVal then
            Exit(True);
      end;
    gpCssAttrDashMatch:
      Result := (AttrVal = WantVal) or (Copy(AttrVal, 1, Length(WantVal) + 1) = WantVal + '-');
    gpCssAttrPrefix:
      Result := (WantVal <> '') and (Copy(AttrVal, 1, Length(WantVal)) = WantVal);
    gpCssAttrSuffix:
      Result := (WantVal <> '') and (Length(AttrVal) >= Length(WantVal)) and
        (Copy(AttrVal, Length(AttrVal) - Length(WantVal) + 1, Length(WantVal)) = WantVal);
    gpCssAttrSubstring:
      Result := (WantVal <> '') and AttrVal.Contains(WantVal);
  end;
end;

function MatchNamespace(const ANamespace: TGpCssNamespaceConstraint; const AURI: string): Boolean; inline;
begin
  Result := not ANamespace.Restricted or (ANamespace.URI = AURI);
end;

function MatchAttribute(const E: TGpElement; const S: TGpCssSimpleSelector): Boolean;
begin
  if S.Namespace.Restricted then
  begin
    var Name := S.AttrName;
    if S.Namespace.URI = '' then
    begin
      var LowerName := AsciiLower(Name);
      if (LowerName <> Name) and HtmlNameMatching(E) then
        Name := LowerName;
    end;
    var Value: string;
    Exit(E.GetAttributeNS(S.Namespace.URI, Name, Value) and MatchAttributeValue(S, Value));
  end;

  for var Attr in E.AttributeInits do
    if MatchNamespace(S.Namespace, Attr.NamespaceURI) and
      ((Attr.LocalName = S.AttrName) or
       ((Attr.NamespaceURI = '') and HtmlNameMatching(E) and AsciiEq(Attr.LocalName, S.AttrName))) and
      MatchAttributeValue(S, Attr.Value) then
      Exit(True);
  Result := False;
end;

function MatchSimple(const E: TGpElement; const S: TGpCssSimpleSelector;
  const AScope, AShadowHost: TGpElement; const ANamespaces: TArray<TGpCssNamespace>): Boolean;
begin
  Result := False;
  if E = nil then
    Exit;
  case S.Kind of
    gpCssSimpleUniversal:
      Result := MatchNamespace(S.Namespace, E.NamespaceURI);
    gpCssSimpleType:
      Result := MatchNamespace(S.Namespace, E.NamespaceURI) and
        ((E.LocalName = S.Name) or (HtmlNameMatching(E) and AsciiEq(E.LocalName, S.Name)));
    gpCssSimpleId:
      if QuirksInsensitiveMatch(E) then
        Result := AsciiEq(E.Id, S.Name)
      else
        Result := E.Id = S.Name; // CSS ids are case-sensitive (except quirks)
    gpCssSimpleClass:
      Result := HasClassToken(E, S.Name);
    gpCssSimplePseudoElement:
      if S.Name = 'slotted' then
        Result := E.HasAssignedSlot and MatchArgCompound(E, ParsePseudoSelectors(S, ANamespaces), AScope)
      else
        // 31.b: a pseudo-element selector matches its originating
        // element for query/matches purposes (the cascade filters by
        // requested pseudo-element instead — see GetComputedStyleCtxPseudo).
        Result := True;
    gpCssSimpleAttr:
      Result := MatchAttribute(E, S);
    gpCssSimplePseudoClass:
      begin
        if S.Name = 'root' then
          Result := IsRootElement(E)
        else if S.Name = 'empty' then
          Result := IsEmptyElement(E)
        else if S.Name = 'first-child' then
          Result := SiblingIndex(E) = 1
        else if S.Name = 'last-child' then
          Result := SiblingIndex(E) = SiblingCount(E)
        else if S.Name = 'only-child' then
          Result := SiblingCount(E) = 1
        else if S.Name = 'first-of-type' then
          Result := SiblingIndexOfType(E) = 1
        else if S.Name = 'last-of-type' then
          Result := SiblingIndexOfType(E) = SiblingCountOfType(E)
        else if S.Name = 'only-of-type' then
          Result := SiblingCountOfType(E) = 1
        else if S.Name = 'nth-child' then
        begin
          if S.NthOf <> '' then
          begin
            var Idx, Cnt: Integer;
            Result := FilteredSiblingIndex(E, ParsePseudoSelectors(S, ANamespaces), False, Idx, Cnt) and
              MatchesNth(Idx, Cnt, S.NthA, S.NthB);
          end
          else
            Result := MatchesNth(SiblingIndex(E), SiblingCount(E), S.NthA, S.NthB)
        end
        else if S.Name = 'nth-last-child' then
        begin
          if S.NthOf <> '' then
          begin
            var Idx2, Cnt2: Integer;
            Result := FilteredSiblingIndex(E, ParsePseudoSelectors(S, ANamespaces), True, Idx2, Cnt2) and
              MatchesNth(Idx2, Cnt2, S.NthA, S.NthB);
          end
          else
            Result := MatchesNth(SiblingIndexFromEnd(E), SiblingCount(E), S.NthA, S.NthB)
        end
        else if S.Name = 'nth-of-type' then
          Result := MatchesNth(SiblingIndexOfType(E), SiblingCountOfType(E), S.NthA, S.NthB)
        else if S.Name = 'nth-last-of-type' then
          Result := MatchesNth(SiblingIndexOfTypeFromEnd(E), SiblingCountOfType(E), S.NthA, S.NthB)
        else if S.Name = 'not' then
        begin
          var Nested := ParsePseudoSelectors(S, ANamespaces);
          Result := (Length(Nested) > 0) and not TGpCss.MatchesListScope(E, Nested, AScope, AShadowHost);
        end
        else if (S.Name = 'is') or (S.Name = 'where') then
          Result := TGpCss.MatchesListScope(E, ParsePseudoSelectors(S, ANamespaces), AScope, AShadowHost)
        else if S.Name = 'has' then
          Result := MatchHas(E, ParsePseudoSelectors(S, ANamespaces))
        else if S.Name = 'host' then
          Result := (E = AShadowHost) and ((S.Arg = '') or
            MatchArgCompound(E, ParsePseudoSelectors(S, ANamespaces), AScope))
        else if S.Name = 'host-context' then
          Result := (E = AShadowHost) and MatchHostContext(E, ParsePseudoSelectors(S, ANamespaces), AScope)
        // ---- element state (31.a) ----
        else if S.Name = 'scope' then
          Result := (AScope <> nil) and (E = AScope)
        else if S.Name = 'hover' then
          Result := SelfOrDescendantState(E, 0)
        else if S.Name = 'active' then
          Result := SelfOrDescendantState(E, 1)
        else if S.Name = 'focus' then
          Result := E.Focused
        else if S.Name = 'focus-visible' then
          Result := E.Focused and E.FocusVisible
        else if S.Name = 'focus-within' then
          Result := SelfOrDescendantState(E, 2)
        else if S.Name = 'checked' then
          Result := E.IsChecked
        else if S.Name = 'disabled' then
          Result := IsDisabledElement(E)
        else if S.Name = 'enabled' then
          Result := IsDisabledCandidate(E) and not IsDisabledElement(E)
        else if S.Name = 'target' then
        begin
          Result := False;
          var Doc := RootDocumentOf(E);
          if (Doc <> nil) and (E.Id <> '') then
          begin
            var FragPos := Pos('#', Doc.URL);
            if FragPos > 0 then
            begin
              var Frag := TGpPercent.Decode(Copy(Doc.URL, FragPos + 1, MaxInt));
              Result := Frag <> '';
              if Result then
                Result := Frag = E.Id;
            end;
          end;
        end
        else if S.Name = 'link' then
          Result := IsLinkElement(E) and not E.Visited
        else if S.Name = 'visited' then
          Result := IsLinkElement(E) and E.Visited
        else if S.Name = 'any-link' then
          Result := IsLinkElement(E)
        else if S.Name = 'placeholder-shown' then
        begin
          var Tag := ElementTag(E);
          Result := False;
          if (Tag = 'textarea') or ((Tag = 'input') and
            ((InputTypeAttr(E) = 'text') or (InputTypeAttr(E) = 'search') or
             (InputTypeAttr(E) = 'url') or (InputTypeAttr(E) = 'tel') or
             (InputTypeAttr(E) = 'email') or (InputTypeAttr(E) = 'password') or
             (InputTypeAttr(E) = 'number'))) then
            Result := E.HasAttribute('placeholder') and
              (E.GetAttributeOrDefault('placeholder', '') <> '') and
              (E.SelectorValue = '');
        end
        else if S.Name = 'required' then
        begin
          var Tag2 := ElementTag(E);
          Result := ((Tag2 = 'input') and (InputTypeAttr(E) <> 'hidden')) or
            (Tag2 = 'select') or (Tag2 = 'textarea');
          if Result then
            Result := E.HasAttribute('required');
        end
        else if S.Name = 'optional' then
        begin
          var Tag3 := ElementTag(E);
          Result := ((Tag3 = 'input') and (InputTypeAttr(E) <> 'hidden')) or
            (Tag3 = 'select') or (Tag3 = 'textarea');
          if Result then
            Result := not E.HasAttribute('required');
        end
        else if S.Name = 'valid' then
          Result := E.IsValidityCandidate and E.IsValid
        else if S.Name = 'invalid' then
          Result := E.IsValidityCandidate and not E.IsValid
        // ---- 31.c functional pseudos ----
        else if S.Name = 'lang' then
        begin
          Result := False;
          var Lang := ElementLanguage(E);
          if Lang <> '' then
          begin
            var Ranges := SplitArgList(S.Arg);
            for var RI := 0 to High(Ranges) do
            begin
              var R := StripArgQuotes(Ranges[RI]);
              if R = '*' then
                Exit(True);
              if (R <> '') and ((AsciiEq(Lang, R)) or
                (Copy(AsciiLower(Lang), 1, Length(R) + 1) = AsciiLower(R) + '-')) then
                Exit(True);
            end;
          end;
        end
        else if S.Name = 'dir' then
          Result := AsciiEq(ElementDirection(E), StripArgQuotes(S.Arg))
        else if S.Name = 'defined' then
        begin
          // Custom elements (hyphenated, HTML/no namespace) stay
          // undefined until the registry exists (W2/46); everything else
          // (known HTML, foreign, unknown plain) is defined.
          var Local := E.LocalName;
          if Local = '' then
            Local := E.TagName;
          Result := (Pos('-', Local) = 0) or
            ((E.NamespaceURI <> '') and (E.NamespaceURI <> 'http://www.w3.org/1999/xhtml'));
        end
        else
          Result := False; // unknown pseudo-class: not matched
      end;
  end;
end;

function MatchCompound(const E: TGpElement; const C: TGpCssCompoundSelector;
  const AScope, AShadowHost: TGpElement; const ANamespaces: TArray<TGpCssNamespace>): Boolean;
var
  I: Integer;
begin
  Result := False;
  if E = nil then
    Exit;
  if (E <> AShadowHost) and not MatchNamespace(C.ImplicitNamespace, E.NamespaceURI) then
    Exit;
  for I := 0 to High(C.Simples) do
  begin
    var S := C.Simples[I];
    if (E = AShadowHost) and ((S.Kind <> gpCssSimplePseudoClass) or
      ((S.Name <> 'host') and (S.Name <> 'host-context') and
       (S.Name <> 'is') and (S.Name <> 'where'))) then
      Exit;
    if not MatchSimple(E, S, AScope, AShadowHost, ANamespaces) then
      Exit;
  end;
  Result := True;
end;

function MatchComplexFrom(const E: TGpElement; const Sel: TGpCssComplexSelector;
  const Idx: Integer; const AScope, AShadowHost: TGpElement): Boolean;
var
  Comb: TGpCssCombinator;
  ParentEl, Prev: TGpElement;
  P: TGpNode;
  Prevs: TArray<TGpElement>;
  I: Integer;
begin
  Result := False;
  if E = nil then
    Exit;
  if (Idx < 0) or (Idx >= Length(Sel.Compounds)) then
    Exit;
  if not MatchCompound(E, Sel.Compounds[Idx], AScope, AShadowHost, Sel.Namespaces) then
    Exit;
  if Idx = 0 then
    Exit(True);
  if E = AShadowHost then
    Exit;
  Comb := Sel.Compounds[Idx].Combinator;
  case Comb of
    gpCssCombChild:
      begin
        ParentEl := nil;
        if (E.Parent <> nil) and (E.Parent.Kind = gpNodeElement) then
          ParentEl := TGpElement(E.Parent)
        else if (E.Parent is TGpShadowRoot) and (TGpShadowRoot(E.Parent).Host = AShadowHost) then
          ParentEl := AShadowHost;
        if ParentEl = nil then
          Exit;
        Exit(MatchComplexFrom(ParentEl, Sel, Idx - 1, AScope, AShadowHost));
      end;
    gpCssCombDescendant:
      begin
        P := E.Parent;
        while P <> nil do
        begin
          if P.Kind = gpNodeElement then
          begin
            if MatchComplexFrom(TGpElement(P), Sel, Idx - 1, AScope, AShadowHost) then
              Exit(True);
          end;
          if (P is TGpShadowRoot) and (TGpShadowRoot(P).Host = AShadowHost) then
            Exit(MatchComplexFrom(AShadowHost, Sel, Idx - 1, AScope, AShadowHost));
          P := P.Parent;
        end;
      end;
    gpCssCombNextSibling:
      begin
        Prev := PrevSiblingElement(E);
        if Prev = nil then
          Exit;
        Exit(MatchComplexFrom(Prev, Sel, Idx - 1, AScope, AShadowHost));
      end;
    gpCssCombSubsequentSibling:
      begin
        Prevs := PrevSiblingElements(E);
        for I := 0 to High(Prevs) do
          if MatchComplexFrom(Prevs[I], Sel, Idx - 1, AScope, AShadowHost) then
            Exit(True);
      end;
  end;
end;

class function TGpCss.MatchesComplexScope(const AElement: TGpElement; const Sel: TGpCssComplexSelector;
  const AScope, AShadowHost: TGpElement): Boolean;
begin
  if Length(Sel.Compounds) = 0 then
    Exit(False);
  Result := MatchComplexFrom(AElement, Sel, High(Sel.Compounds), AScope, AShadowHost);
end;

class function TGpCss.MatchesComplex(const AElement: TGpElement; const Sel: TGpCssComplexSelector): Boolean;
begin
  Result := MatchesComplexScope(AElement, Sel, AElement);
end;

class function TGpCss.MatchesListScope(const AElement: TGpElement; const Sels: TGpCssSelectorList;
  const AScope, AShadowHost: TGpElement): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Sels) do
    if MatchesComplexScope(AElement, Sels[I], AScope, AShadowHost) then
      Exit(True);
end;

class function TGpCss.MatchesList(const AElement: TGpElement; const Sels: TGpCssSelectorList): Boolean;
begin
  Result := MatchesListScope(AElement, Sels, AElement);
end;

class function TGpCss.MatchesScope(const AElement: TGpElement; const ASelectorText: string; const AScope: TGpElement): Boolean;
begin
  Result := MatchesListScope(AElement, ParseSelectorList(ASelectorText), AScope);
end;

class function TGpCss.Matches(const AElement: TGpElement; const ASelectorText: string): Boolean;
begin
  Result := MatchesList(AElement, ParseSelectorList(ASelectorText));
end;

class function TGpCss.NormalizePseudoElementName(const APseudo: string): string;
begin
  Result := AsciiLower(Trim(APseudo));
  if Copy(Result, 1, 2) = '::' then
    Result := Copy(Result, 3, MaxInt)
  else if Copy(Result, 1, 1) = ':' then
    Result := Copy(Result, 2, MaxInt);
end;

// ---- selector invalidation snapshot (31.d) ----
// Diff-based by construction: correct for every selector feature
// (:has, sibling combinators, :nth-*, state pseudos) because it compares
// actual match results. Cost is a full subtree re-match per check —
// a static selector analysis can replace it in step 58 if profiling
// demands; the API (snapshot -> changed set) is what caches consume.

procedure CollectSubtreeElements(const E: TGpElement; var Arr: TArray<TGpElement>);
var
  C: TGpNode;
begin
  if E = nil then
    Exit;
  SetLength(Arr, Length(Arr) + 1);
  Arr[High(Arr)] := E;
  for C in E.ChildNodes do
    if C.Kind = gpNodeElement then
      CollectSubtreeElements(TGpElement(C), Arr);
end;

class function TGpCss.SnapshotMatches(const ARoot: TGpElement; const Sels: TGpCssSelectorList): TGpCssInvalidationSnapshot;
var
  I: Integer;
begin
  Result := Default(TGpCssInvalidationSnapshot);
  CollectSubtreeElements(ARoot, Result.Elements);
  SetLength(Result.Matched, Length(Result.Elements));
  for I := 0 to High(Result.Elements) do
    Result.Matched[I] := MatchesListScope(Result.Elements[I], Sels, ARoot);
end;

class function TGpCss.InvalidatedElements(const ASnapshot: TGpCssInvalidationSnapshot; const ARoot: TGpElement; const Sels: TGpCssSelectorList): TArray<TGpElement>;
var
  Current: TArray<TGpElement>;
  I, J: Integer;
  WasMatched, NowMatched: Boolean;
begin
  Result := nil;
  CollectSubtreeElements(ARoot, Current);
  for I := 0 to High(Current) do
  begin
    WasMatched := False;
    for J := 0 to High(ASnapshot.Elements) do
      if ASnapshot.Elements[J] = Current[I] then
      begin
        WasMatched := (J <= High(ASnapshot.Matched)) and ASnapshot.Matched[J];
        Break;
      end;
    NowMatched := MatchesListScope(Current[I], Sels, ARoot);
    if WasMatched <> NowMatched then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Current[I];
    end;
  end;
end;

// ---------- staged computed style ----------

class function TGpCssComputedStyle.Create(const AItems: TGpCssDeclarationList): TGpCssComputedStyle;
begin
  Result := Default(TGpCssComputedStyle);
  Result.FItems := AItems;
end;

function TGpCssComputedStyle.Count: Integer;
begin
  Result := Length(FItems);
end;

function PropKey(const Name: string): string; inline;
begin
  if IsCustomProperty(Name) then
    Result := Name
  else
    Result := AsciiLower(Name);
end;

// Allocation-free equivalent of PropKey(A) = PropKey(B): custom
// properties compare case-sensitively, others ASCII case-insensitively.
function PropNameEquals(const A, B: string): Boolean; inline;
var
  I, N: Integer;
  Ca, Cb: Char;
begin
  if IsCustomProperty(A) or IsCustomProperty(B) then
    Exit(A = B);
  N := Length(A);
  if N <> Length(B) then
    Exit(False);
  for I := 1 to N do
  begin
    Ca := A[I];
    Cb := B[I];
    if Ca = Cb then
      Continue;
    if (Ca >= 'A') and (Ca <= 'Z') then
      Ca := Char(Ord(Ca) + 32);
    if (Cb >= 'A') and (Cb <= 'Z') then
      Cb := Char(Ord(Cb) + 32);
    if Ca <> Cb then
      Exit(False);
  end;
  Result := True;
end;

function TGpCssComputedStyle.TryGetPropertyValue(const AName: string; out AValue: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FItems) do
    if PropNameEquals(FItems[I].Name, AName) then
    begin
      AValue := FItems[I].Value;
      Exit(True);
    end;
  AValue := '';
  Result := False;
end;

function TGpCssComputedStyle.HasProperty(const AName: string): Boolean;
var
  V: string;
begin
  Result := TryGetPropertyValue(AName, V);
end;

function TGpCssComputedStyle.GetPropertyValue(const AName: string): string;
begin
  if not TryGetPropertyValue(AName, Result) then
    Result := '';
end;

function AllShorthandPropertyNames: TArray<string>; forward;

// Split a declaration value on top-level whitespace (parens/strings
// held together) for shorthand expansion (32.a follow-up).
function SplitValueTopLevelSpace(const S: string): TArray<string>;
var
  Depth, I, N: Integer;
  Cur: string;
  InStr: Char;
begin
  Result := nil;
  Depth := 0;
  Cur := '';
  InStr := #0;
  N := Length(S);
  I := 1;
  while I <= N do
  begin
    var Ch := S[I];
    if InStr <> #0 then
    begin
      Cur := Cur + Ch;
      if Ch = InStr then
        InStr := #0;
      Inc(I);
      Continue;
    end;
    if (Ch = '"') or (Ch = '''') then
    begin
      InStr := Ch;
      Cur := Cur + Ch;
      Inc(I);
      Continue;
    end;
    if (Ch = '(') or (Ch = '[') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') then
    begin
      if Depth > 0 then
        Dec(Depth);
    end;
    if (Depth = 0) and (Ch <= ' ') then
    begin
      if Cur <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
        Cur := '';
      end;
    end
    else
      Cur := Cur + Ch;
    Inc(I);
  end;
  if Cur <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
  end;
end;

function IsBorderStyleKeyword(const L: string): Boolean;
begin
  Result := (L = 'none') or (L = 'hidden') or (L = 'dotted') or (L = 'dashed') or
    (L = 'solid') or (L = 'double') or (L = 'groove') or (L = 'ridge') or
    (L = 'inset') or (L = 'outset');
end;

function IsBorderWidthValue(const L: string): Boolean;
begin
  Result := (L = 'thin') or (L = 'medium') or (L = 'thick');
  if Result then
    Exit;
  Result := (L <> '') and ((L[1] >= '0') and (L[1] <= '9') or (L[1] = '.') or (L[1] = '+') or (L[1] = '-'));
end;

function IsTimeValueToken(const AToken: string): Boolean;
var
  U: string;
  Num: Double;
begin
  Result := SplitNumberUnit(AToken, U) and ((U = 's') or (U = 'ms') or
    ((U = '') and TryParseDotFloat(AToken, Num) and (Num = 0)));
end;

function IsTimingFunctionToken(const AToken: string): Boolean;
var
  L: string;
begin
  L := AsciiLower(Trim(AToken));
  Result := (L = 'ease') or (L = 'ease-in') or (L = 'ease-out') or (L = 'ease-in-out') or
    (L = 'linear') or (L = 'step-start') or (L = 'step-end') or
    (Copy(L, 1, 13) = 'cubic-bezier(') or (Copy(L, 1, 6) = 'steps(');
end;

function IsColorValueToken(const AToken: string): Boolean;
var
  Col: TGpColor;
begin
  // precise parse for shorthand classification (bare idents like
  // 'center'/'no-repeat' must not classify as colors here)
  Result := (AsciiLower(Trim(AToken)) = 'transparent') or
    (AsciiLower(Trim(AToken)) = 'currentcolor') or
    TGpColor.TryParseCssColor(Trim(AToken), Col);
end;

// Longhands set by each shorthand (33.a), for css-wide keyword values
// (`background: inherit` sets every longhand to inherit).
function ShorthandLonghandNames(const APropKey: string): TArray<string>;
const
  BgNames: array[0..7] of string = ('background-color', 'background-image',
    'background-position', 'background-size', 'background-repeat',
    'background-attachment', 'background-origin', 'background-clip');
  FontNames: array[0..6] of string = ('font-style', 'font-variant',
    'font-weight', 'font-stretch', 'font-size', 'line-height', 'font-family');
  RadiusNames: array[0..3] of string = ('border-top-left-radius',
    'border-top-right-radius', 'border-bottom-right-radius', 'border-bottom-left-radius');
  InsetNames: array[0..3] of string = ('top', 'right', 'bottom', 'left');
  ListNames: array[0..2] of string = ('list-style-type', 'list-style-position', 'list-style-image');
  OutlineNames: array[0..2] of string = ('outline-width', 'outline-style', 'outline-color');
  FlexNames: array[0..2] of string = ('flex-grow', 'flex-shrink', 'flex-basis');
  FlexFlowNames: array[0..1] of string = ('flex-direction', 'flex-wrap');
  GapNames: array[0..1] of string = ('row-gap', 'column-gap');
  PlaceContentNames: array[0..1] of string = ('align-content', 'justify-content');
  PlaceItemsNames: array[0..1] of string = ('align-items', 'justify-items');
  PlaceSelfNames: array[0..1] of string = ('align-self', 'justify-self');
  TextDecNames: array[0..3] of string = ('text-decoration-line',
    'text-decoration-style', 'text-decoration-color', 'text-decoration-thickness');
  TransNames: array[0..3] of string = ('transition-property',
    'transition-duration', 'transition-timing-function', 'transition-delay');
  AnimNames: array[0..7] of string = ('animation-name', 'animation-duration',
    'animation-timing-function', 'animation-delay', 'animation-iteration-count',
    'animation-direction', 'animation-fill-mode', 'animation-play-state');
  ColumnsNames: array[0..1] of string = ('column-width', 'column-count');
  ContainerNames: array[0..1] of string = ('container-name', 'container-type');
  ColumnRuleNames: array[0..2] of string = ('column-rule-width', 'column-rule-style', 'column-rule-color');

  procedure CopyNames(const AArr: array of string);
  var
    I: Integer;
  begin
    SetLength(Result, Length(AArr));
    for I := 0 to High(AArr) do
      Result[I] := AArr[I];
  end;

var
  Side: string;
begin
  Result := nil;
  if APropKey = 'background' then
    CopyNames(BgNames)
  else if APropKey = 'font' then
    CopyNames(FontNames)
  else if APropKey = 'marker' then
    Result := ['marker-start', 'marker-mid', 'marker-end']
  else if APropKey = 'mask' then
    Result := ['mask-image', 'mask-mode']
  else if (APropKey = 'border-top') or (APropKey = 'border-right') or
    (APropKey = 'border-bottom') or (APropKey = 'border-left') then
  begin
    Side := Copy(APropKey, 8, MaxInt);
    Result := ['border-' + Side + '-width', 'border-' + Side + '-style', 'border-' + Side + '-color'];
  end
  else if APropKey = 'border-radius' then
    CopyNames(RadiusNames)
  else if APropKey = 'inset' then
    CopyNames(InsetNames)
  else if APropKey = 'list-style' then
    CopyNames(ListNames)
  else if APropKey = 'outline' then
    CopyNames(OutlineNames)
  else if APropKey = 'flex' then
    CopyNames(FlexNames)
  else if APropKey = 'flex-flow' then
    CopyNames(FlexFlowNames)
  else if APropKey = 'gap' then
    CopyNames(GapNames)
  else if APropKey = 'place-content' then
    CopyNames(PlaceContentNames)
  else if APropKey = 'place-items' then
    CopyNames(PlaceItemsNames)
  else if APropKey = 'place-self' then
    CopyNames(PlaceSelfNames)
  else if APropKey = 'text-decoration' then
    CopyNames(TextDecNames)
  else if APropKey = 'transition' then
    CopyNames(TransNames)
  else if APropKey = 'animation' then
    CopyNames(AnimNames)
  else if APropKey = 'columns' then
    CopyNames(ColumnsNames)
  else if APropKey = 'container' then
    CopyNames(ContainerNames)
  else if (APropKey = 'grid-row') or (APropKey = 'grid-column') then
    Result := [APropKey + '-start', APropKey + '-end']
  else if APropKey = 'grid-area' then
    Result := ['grid-row-start', 'grid-column-start', 'grid-row-end', 'grid-column-end']
  else if APropKey = 'grid-template' then
    Result := ['grid-template-areas', 'grid-template-rows', 'grid-template-columns']
  else if APropKey = 'column-rule' then
    CopyNames(ColumnRuleNames);
end;

// Expands the staged shorthands (margin/padding, border-width/style/
// color, overflow, border) into longhand name/value pairs. Returns
// False for non-shorthands and for invalid component counts (the
// declaration then stays unexpanded — invalid shorthands are dropped
// by the caller keeping only the shorthand candidate itself).
function ValueHasVarRef(const AValue: string): Boolean; forward;

function ExpandStagedShorthand(const APropKey, AValue: string; out ANames, AValues: TArray<string>): Boolean;
const
  Sides: array[0..3] of string = ('top', 'right', 'bottom', 'left');
var
  Parts: TArray<string>;
  V: array[0..3] of string;
  Kind, BW, BSt, BCol: string;
  I: Integer;

  procedure FourValues;
  begin
    case Length(Parts) of
      1: begin V[0] := Parts[0]; V[1] := Parts[0]; V[2] := Parts[0]; V[3] := Parts[0]; end;
      2: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[0]; V[3] := Parts[1]; end;
      3: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[1]; end;
      4: begin V[0] := Parts[0]; V[1] := Parts[1]; V[2] := Parts[2]; V[3] := Parts[3]; end;
    end;
  end;

  procedure AddPair(const AName, AVal: string);
  begin
    SetLength(ANames, Length(ANames) + 1);
    SetLength(AValues, Length(AValues) + 1);
    ANames[High(ANames)] := AName;
    AValues[High(AValues)] := AVal;
  end;

begin
  Result := False;
  ANames := nil;
  AValues := nil;
  Parts := SplitValueTopLevelSpace(Trim(AValue));
  // css-wide keyword on a 33.a shorthand sets every longhand to it
  if IsCssWideKeywordText(AValue) then
  begin
    var WideNames := ShorthandLonghandNames(APropKey);
    if Length(WideNames) > 0 then
    begin
      for I := 0 to High(WideNames) do
        AddPair(WideNames[I], Trim(AValue));
      Exit(True);
    end;
  end;
  if (APropKey = 'margin') or (APropKey = 'padding') then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 4) then
      Exit;
    FourValues;
    for I := 0 to 3 do
      AddPair(APropKey + '-' + Sides[I], V[I]);
    Result := True;
  end
  else if (APropKey = 'border-width') or (APropKey = 'border-style') or (APropKey = 'border-color') then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 4) then
      Exit;
    if APropKey = 'border-width' then Kind := 'width'
    else if APropKey = 'border-style' then Kind := 'style'
    else Kind := 'color';
    FourValues;
    for I := 0 to 3 do
      AddPair('border-' + Sides[I] + '-' + Kind, V[I]);
    Result := True;
  end
  else if APropKey = 'marker' then
  begin
    if Length(Parts) <> 1 then
      Exit;
    for var Name in ShorthandLonghandNames(APropKey) do
      AddPair(Name, Parts[0]);
    Result := True;
  end
  else if APropKey = 'mask' then
  begin
    var Image := '';
    var Mode := '';
    for var Part in Parts do
      if SameText(Part, 'alpha') or SameText(Part, 'luminance') or SameText(Part, 'match-source') then
      begin
        if Mode <> '' then
          Exit;
        Mode := Part;
      end
      else if (Image = '') and (SameText(Part, 'none') or ValueHasVarRef(Part) or
        (SameText(Copy(Part, 1, 4), 'url(') and Part.EndsWith(')'))) then
        Image := Part
      else
        Exit;
    if Image = '' then
      Image := 'none';
    if Mode = '' then
      Mode := 'match-source';
    AddPair('mask-image', Image);
    AddPair('mask-mode', Mode);
    Result := True;
  end
  else if APropKey = 'overflow' then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 2) then
      Exit;
    AddPair('overflow-x', Parts[0]);
    if Length(Parts) = 2 then
      AddPair('overflow-y', Parts[1])
    else
      AddPair('overflow-y', Parts[0]);
    Result := True;
  end
  else if APropKey = 'background' then
  begin
    // Tokens with top-level '/' split out (position/size separator);
    // url(...) slashes sit inside parens and are preserved.
    var Toks: TArray<string>;
    for var PI := 0 to High(Parts) do
    begin
      var Part := Parts[PI];
      var Depth2 := 0;
      var Last := 1;
      for var J := 1 to Length(Part) + 1 do
      begin
        var Ch := #0;
        if J <= Length(Part) then
          Ch := Part[J];
        if (J > Length(Part)) or ((Ch = '/') and (Depth2 = 0)) then
        begin
          var Seg := Copy(Part, Last, J - Last);
          if Seg <> '' then
          begin
            SetLength(Toks, Length(Toks) + 1);
            Toks[High(Toks)] := Seg;
          end;
          if J <= Length(Part) then
          begin
            SetLength(Toks, Length(Toks) + 1);
            Toks[High(Toks)] := '/';
          end;
          Last := J + 1;
          Continue;
        end;
        if Ch = '(' then
          Inc(Depth2)
        else if Ch = ')' then
        begin
          if Depth2 > 0 then
            Dec(Depth2);
        end;
      end;
    end;
    var BgColor: string := 'transparent';
    var BgImage: string := 'none';
    var BgPos: string := '';
    var BgSize: string := '';
    var BgRepeat: string := '';
    var BgAttach: string := 'scroll';
    var BgOrigin: string := 'padding-box';
    var BgClip: string := 'border-box';
    var SeenColor, SeenImage, InSize: Boolean;
    var BoxCount: Integer;
    SeenColor := False;
    SeenImage := False;
    InSize := False;
    BoxCount := 0;
    for var TI := 0 to High(Toks) do
    begin
      var Tok := Toks[TI];
      var L := AsciiLower(Tok);
      if Tok = '/' then
      begin
        if InSize then
          Exit;
        InSize := True;
        Continue;
      end;
      if InSize then
      begin
        // the final layer's color may follow position/size
        if IsColorValueToken(Tok) and not SeenColor then
        begin
          SeenColor := True;
          BgColor := Tok;
          Continue;
        end;
        if BgSize <> '' then
          BgSize := BgSize + ' ';
        BgSize := BgSize + Tok;
        Continue;
      end;
      if IsColorValueToken(Tok) then
      begin
        if SeenColor then
          Exit;
        SeenColor := True;
        BgColor := Tok;
      end
      else if (Copy(L, 1, 4) = 'url(') or (Pos('gradient(', L) > 0) or (L = 'none') then
      begin
        if SeenImage then
          Exit;
        SeenImage := True;
        BgImage := Tok;
      end
      else if (L = 'repeat') or (L = 'repeat-x') or (L = 'repeat-y') or (L = 'no-repeat') or (L = 'space') or (L = 'round') then
      begin
        if BgRepeat <> '' then
          BgRepeat := BgRepeat + ' ';
        BgRepeat := BgRepeat + Tok;
      end
      else if (L = 'scroll') or (L = 'fixed') or (L = 'local') then
        BgAttach := Tok
      else if (L = 'border-box') or (L = 'padding-box') or (L = 'content-box') or (L = 'text') then
      begin
        if BoxCount = 0 then
          BgOrigin := Tok
        else if BoxCount = 1 then
          BgClip := Tok
        else
          Exit;
        Inc(BoxCount);
      end
      else if (L = 'left') or (L = 'right') or (L = 'center') or (L = 'top') or (L = 'bottom') or
        IsLengthToken(Tok) or (SplitNumberUnit(Tok, Kind) and (Kind = '%')) then
      begin
        if BgPos <> '' then
          BgPos := BgPos + ' ';
        BgPos := BgPos + Tok;
      end
      else
        Exit; // unclassifiable token: invalid shorthand
    end;
    if BgPos = '' then
      BgPos := '0% 0%';
    if BgSize = '' then
      BgSize := 'auto';
    if BgRepeat = '' then
      BgRepeat := 'repeat';
    AddPair('background-color', BgColor);
    AddPair('background-image', BgImage);
    AddPair('background-position', BgPos);
    AddPair('background-size', BgSize);
    AddPair('background-repeat', BgRepeat);
    AddPair('background-attachment', BgAttach);
    AddPair('background-origin', BgOrigin);
    AddPair('background-clip', BgClip);
    Result := True;
  end
  else if APropKey = 'font' then
  begin
    var FStyle: string := 'normal';
    var FVariant: string := 'normal';
    var FWeight: string := 'normal';
    var FStretch: string := 'normal';
    var FSize: string := '';
    var FLineHeight: string := 'normal';
    var FFamily: string := '';
    var Idx2: Integer;
    var SizeIdx: Integer;
    var Tok2, Low2: string;
    SizeIdx := -1;
    for Idx2 := 0 to High(Parts) do
    begin
      Tok2 := Parts[Idx2];
      var SlashPos := Pos('/', Tok2);
      var SizePart := Tok2;
      if SlashPos > 0 then
        SizePart := Copy(Tok2, 1, SlashPos - 1);
      Low2 := AsciiLower(SizePart);
      if (Low2 = 'xx-small') or (Low2 = 'x-small') or (Low2 = 'small') or (Low2 = 'medium') or
        (Low2 = 'large') or (Low2 = 'x-large') or (Low2 = 'xx-large') or (Low2 = 'xxx-large') or
        (Low2 = 'smaller') or (Low2 = 'larger') or IsLengthToken(SizePart) or
        (SplitNumberUnit(SizePart, Kind) and (Kind = '%')) then
      begin
        SizeIdx := Idx2;
        FSize := SizePart;
        if SlashPos > 0 then
          FLineHeight := Copy(Tok2, SlashPos + 1, MaxInt);
        Break;
      end;
    end;
    if SizeIdx < 0 then
      Exit;
    for Idx2 := 0 to SizeIdx - 1 do
    begin
      Tok2 := Parts[Idx2];
      Low2 := AsciiLower(Tok2);
      if (Low2 = 'normal') or (Low2 = '400') then
        Continue
      else if (Low2 = 'italic') or (Low2 = 'oblique') then
        FStyle := Tok2
      else if (Low2 = 'small-caps') or (Low2 = 'all-small-caps') or (Low2 = 'petite-caps') or
        (Low2 = 'all-petite-caps') or (Low2 = 'unicase') or (Low2 = 'titling-caps') then
        FVariant := Tok2
      else if (Low2 = 'bold') or (Low2 = 'bolder') or (Low2 = 'lighter') or
        ((Low2 >= '100') and (Low2 <= '900')) then
        FWeight := Tok2
      else if (Low2 = 'ultra-condensed') or (Low2 = 'extra-condensed') or (Low2 = 'condensed') or
        (Low2 = 'semi-condensed') or (Low2 = 'semi-expanded') or (Low2 = 'expanded') or
        (Low2 = 'extra-expanded') or (Low2 = 'ultra-expanded') or
        (SplitNumberUnit(Tok2, Kind) and (Kind = '%')) then
        FStretch := Tok2
      else
        Exit;
    end;
    Idx2 := SizeIdx + 1;
    if (FLineHeight = 'normal') and (Idx2 <= High(Parts)) then
    begin
      if Parts[Idx2] = '/' then
      begin
        Inc(Idx2);
        if Idx2 > High(Parts) then
          Exit;
        FLineHeight := Parts[Idx2];
        Inc(Idx2);
      end
      else if Copy(Parts[Idx2], 1, 1) = '/' then
      begin
        FLineHeight := Copy(Parts[Idx2], 2, MaxInt);
        Inc(Idx2);
      end;
    end;
    while Idx2 <= High(Parts) do
    begin
      if FFamily <> '' then
        FFamily := FFamily + ' ';
      FFamily := FFamily + Parts[Idx2];
      Inc(Idx2);
    end;
    if FFamily = '' then
      Exit;
    AddPair('font-style', FStyle);
    AddPair('font-variant', FVariant);
    AddPair('font-weight', FWeight);
    AddPair('font-stretch', FStretch);
    AddPair('font-size', FSize);
    AddPair('line-height', FLineHeight);
    AddPair('font-family', FFamily);
    Result := True;
  end
  else if APropKey = 'inset' then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 4) then
      Exit;
    FourValues;
    for I := 0 to 3 do
      AddPair(Sides[I], V[I]);
    Result := True;
  end
  else if APropKey = 'border-radius' then
  begin
    var RadiusParts := SplitTopLevelChar(Trim(AValue), '/');
    if (Length(RadiusParts) < 1) or (Length(RadiusParts) > 2) then
      Exit;
    var HParts := SplitValueTopLevelSpace(Trim(RadiusParts[0]));
    var VParts: TArray<string>;
    if Length(RadiusParts) = 2 then
      VParts := SplitValueTopLevelSpace(Trim(RadiusParts[1]))
    else
      VParts := HParts;
    if (Length(HParts) < 1) or (Length(HParts) > 4) or (Length(VParts) < 1) or (Length(VParts) > 4) then
      Exit;
    var HV: array[0..3] of string;
    var VV: array[0..3] of string;
    case Length(HParts) of
      1: begin HV[0] := HParts[0]; HV[1] := HParts[0]; HV[2] := HParts[0]; HV[3] := HParts[0]; end;
      2: begin HV[0] := HParts[0]; HV[1] := HParts[1]; HV[2] := HParts[0]; HV[3] := HParts[1]; end;
      3: begin HV[0] := HParts[0]; HV[1] := HParts[1]; HV[2] := HParts[2]; HV[3] := HParts[1]; end;
      4: begin HV[0] := HParts[0]; HV[1] := HParts[1]; HV[2] := HParts[2]; HV[3] := HParts[3]; end;
    end;
    case Length(VParts) of
      1: begin VV[0] := VParts[0]; VV[1] := VParts[0]; VV[2] := VParts[0]; VV[3] := VParts[0]; end;
      2: begin VV[0] := VParts[0]; VV[1] := VParts[1]; VV[2] := VParts[0]; VV[3] := VParts[1]; end;
      3: begin VV[0] := VParts[0]; VV[1] := VParts[1]; VV[2] := VParts[2]; VV[3] := VParts[1]; end;
      4: begin VV[0] := VParts[0]; VV[1] := VParts[1]; VV[2] := VParts[2]; VV[3] := VParts[3]; end;
    end;
    var CornerVal := HV[0];
    if VV[0] <> HV[0] then
      CornerVal := CornerVal + ' ' + VV[0];
    AddPair('border-top-left-radius', CornerVal);
    CornerVal := HV[1];
    if VV[1] <> HV[1] then
      CornerVal := CornerVal + ' ' + VV[1];
    AddPair('border-top-right-radius', CornerVal);
    CornerVal := HV[2];
    if VV[2] <> HV[2] then
      CornerVal := CornerVal + ' ' + VV[2];
    AddPair('border-bottom-right-radius', CornerVal);
    CornerVal := HV[3];
    if VV[3] <> HV[3] then
      CornerVal := CornerVal + ' ' + VV[3];
    AddPair('border-bottom-left-radius', CornerVal);
    Result := True;
  end
  else if APropKey = 'list-style' then
  begin
    var LsType: string := 'disc';
    var LsPos: string := 'outside';
    var LsImage: string := 'none';
    var SeenType: Boolean := False;
    for I := 0 to High(Parts) do
    begin
      var Tok3 := Parts[I];
      var L3 := AsciiLower(Tok3);
      if (Copy(L3, 1, 4) = 'url(') or (Pos('gradient(', L3) > 0) then
        LsImage := Tok3
      else if (L3 = 'inside') or (L3 = 'outside') then
        LsPos := Tok3
      else if L3 = 'none' then
      begin
        LsType := 'none';
        SeenType := True;
      end
      else if (Tok3[1] = '"') or (Tok3[1] = '''') or (Copy(L3, 1, 8) = 'counter(') or IsIdentTokenText(Tok3) then
      begin
        LsType := Tok3;
        SeenType := True;
      end
      else
        Exit;
    end;
    if not SeenType then
      LsType := 'disc';
    AddPair('list-style-type', LsType);
    AddPair('list-style-position', LsPos);
    AddPair('list-style-image', LsImage);
    Result := True;
  end
  else if APropKey = 'outline' then
  begin
    BW := 'medium';
    BSt := 'none';
    BCol := 'invert';
    if Length(Parts) = 0 then
      Exit;
    for I := 0 to High(Parts) do
    begin
      var LP := AsciiLower(Parts[I]);
      if IsBorderStyleKeyword(LP) then
        BSt := Parts[I]
      else if IsBorderWidthValue(LP) then
        BW := Parts[I]
      else
        BCol := Parts[I];
    end;
    AddPair('outline-width', BW);
    AddPair('outline-style', BSt);
    AddPair('outline-color', BCol);
    Result := True;
  end
  else if APropKey = 'flex' then
  begin
    var LV := AsciiLower(Trim(AValue));
    if LV = 'none' then
    begin
      AddPair('flex-grow', '0');
      AddPair('flex-shrink', '0');
      AddPair('flex-basis', 'auto');
      Result := True;
    end
    else if LV = 'auto' then
    begin
      AddPair('flex-grow', '1');
      AddPair('flex-shrink', '1');
      AddPair('flex-basis', 'auto');
      Result := True;
    end
    else
    begin
      var GrowVal: string := '';
      var ShrinkVal: string := '';
      var BasisVal: string := '';
      var NumDummy: Double;
      for I := 0 to High(Parts) do
      begin
        var Tok4 := Parts[I];
        var L4 := AsciiLower(Tok4);
        if SplitNumberUnit(Tok4, Kind) and (Kind = '') and TryParseDotFloat(Tok4, NumDummy) then
        begin
          if GrowVal = '' then
            GrowVal := Tok4
          else if ShrinkVal = '' then
            ShrinkVal := Tok4
          else
            Exit;
        end
        else if (BasisVal = '') and (IsLengthToken(Tok4) or (SplitNumberUnit(Tok4, Kind) and (Kind = '%')) or
          (L4 = 'auto') or (L4 = 'content') or (L4 = 'min-content') or (L4 = 'max-content') or
          (Copy(L4, 1, 12) = 'fit-content(')) then
          BasisVal := Tok4
        else
          Exit;
      end;
      if (GrowVal = '') and (BasisVal = '') then
        Exit;
      if GrowVal = '' then
        GrowVal := '1';
      if ShrinkVal = '' then
        ShrinkVal := '1';
      if BasisVal = '' then
        BasisVal := '0%';
      AddPair('flex-grow', GrowVal);
      AddPair('flex-shrink', ShrinkVal);
      AddPair('flex-basis', BasisVal);
      Result := True;
    end;
  end
  else if APropKey = 'flex-flow' then
  begin
    var FDir: string := 'row';
    var FWrap: string := 'nowrap';
    for I := 0 to High(Parts) do
    begin
      var L5 := AsciiLower(Parts[I]);
      if (L5 = 'row') or (L5 = 'row-reverse') or (L5 = 'column') or (L5 = 'column-reverse') then
        FDir := Parts[I]
      else if (L5 = 'nowrap') or (L5 = 'wrap') or (L5 = 'wrap-reverse') then
        FWrap := Parts[I]
      else
        Exit;
    end;
    AddPair('flex-direction', FDir);
    AddPair('flex-wrap', FWrap);
    Result := True;
  end
  else if APropKey = 'gap' then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 2) then
      Exit;
    AddPair('row-gap', Parts[0]);
    if Length(Parts) = 2 then
      AddPair('column-gap', Parts[1])
    else
      AddPair('column-gap', Parts[0]);
    Result := True;
  end
  else if (APropKey = 'place-content') or (APropKey = 'place-items') or (APropKey = 'place-self') then
  begin
    if (Length(Parts) < 1) or (Length(Parts) > 2) then
      Exit;
    var Pfx: string;
    if APropKey = 'place-content' then
      Pfx := '-content'
    else if APropKey = 'place-items' then
      Pfx := '-items'
    else
      Pfx := '-self';
    AddPair('align' + Pfx, Parts[0]);
    if Length(Parts) = 2 then
      AddPair('justify' + Pfx, Parts[1])
    else
      AddPair('justify' + Pfx, Parts[0]);
    Result := True;
  end
  else if APropKey = 'text-decoration' then
  begin
    var TdLine: string := '';
    var TdStyle: string := 'solid';
    var TdColor: string := 'currentcolor';
    var TdThick: string := 'auto';
    for I := 0 to High(Parts) do
    begin
      var Tok6 := Parts[I];
      var L6 := AsciiLower(Tok6);
      if (L6 = 'none') or (L6 = 'underline') or (L6 = 'overline') or (L6 = 'line-through') or (L6 = 'blink') then
      begin
        if TdLine <> '' then
          TdLine := TdLine + ' ';
        TdLine := TdLine + Tok6;
      end
      else if (L6 = 'solid') or (L6 = 'double') or (L6 = 'dotted') or (L6 = 'dashed') or (L6 = 'wavy') then
        TdStyle := Tok6
      else if (L6 = 'auto') or (L6 = 'from-font') or IsLengthToken(Tok6) or
        (SplitNumberUnit(Tok6, Kind) and (Kind = '%')) then
        TdThick := Tok6
      else if IsColorValueToken(Tok6) then
        TdColor := Tok6
      else
        Exit;
    end;
    if TdLine = '' then
      TdLine := 'none';
    AddPair('text-decoration-line', TdLine);
    AddPair('text-decoration-style', TdStyle);
    AddPair('text-decoration-color', TdColor);
    AddPair('text-decoration-thickness', TdThick);
    Result := True;
  end
  else if APropKey = 'transition' then
  begin
    var Items2 := SplitTopLevelChar(Trim(AValue), ',');
    if Length(Items2) = 0 then
      Exit;
    var TrProps: TArray<string>;
    TrProps := SplitValueTopLevelSpace(Trim(Items2[0])); // staged: first transition only
    var TrProp: string := 'all';
    var TrDur: string := '0s';
    var TrTim: string := 'ease';
    var TrDelay: string := '0s';
    var TimeCount: Integer := 0;
    var PropSeen: Boolean := False;
    for I := 0 to High(TrProps) do
    begin
      var Tok7 := TrProps[I];
      if IsTimeValueToken(Tok7) then
      begin
        if TimeCount = 0 then
          TrDur := Tok7
        else if TimeCount = 1 then
          TrDelay := Tok7
        else
          Exit;
        Inc(TimeCount);
      end
      else if IsTimingFunctionToken(Tok7) then
        TrTim := Tok7
      else if (Tok7 <> '') and IsIdentTokenText(Tok7) and not PropSeen then
      begin
        TrProp := Tok7;
        PropSeen := True;
      end
      else if IsIdentTokenText(Tok7) then
        Continue // staged: extra idents in first item ignored
      else
        Exit;
    end;
    AddPair('transition-property', TrProp);
    AddPair('transition-duration', TrDur);
    AddPair('transition-timing-function', TrTim);
    AddPair('transition-delay', TrDelay);
    Result := True;
  end
  else if APropKey = 'animation' then
  begin
    var Items3 := SplitTopLevelChar(Trim(AValue), ',');
    if Length(Items3) = 0 then
      Exit;
    var AnToks: TArray<string>;
    AnToks := SplitValueTopLevelSpace(Trim(Items3[0])); // staged: first animation only
    var AnName: string := 'none';
    var AnDur: string := '0s';
    var AnTim: string := 'ease';
    var AnDelay: string := '0s';
    var AnIter: string := '1';
    var AnDir: string := 'normal';
    var AnFill: string := 'none';
    var AnPlay: string := 'running';
    var TimeCount2: Integer := 0;
    var NameSeen: Boolean := False;
    var NumDummy2: Double;
    for I := 0 to High(AnToks) do
    begin
      var Tok8 := AnToks[I];
      var L8 := AsciiLower(Tok8);
      if IsTimeValueToken(Tok8) then
      begin
        if TimeCount2 = 0 then
          AnDur := Tok8
        else if TimeCount2 = 1 then
          AnDelay := Tok8
        else
          Exit;
        Inc(TimeCount2);
      end
      else if IsTimingFunctionToken(Tok8) then
        AnTim := Tok8
      else if (L8 = 'infinite') or (SplitNumberUnit(Tok8, Kind) and (Kind = '') and TryParseDotFloat(Tok8, NumDummy2)) then
        AnIter := Tok8
      else if (L8 = 'normal') or (L8 = 'reverse') or (L8 = 'alternate') or (L8 = 'alternate-reverse') then
        AnDir := Tok8
      else if (L8 = 'forwards') or (L8 = 'backwards') or (L8 = 'both') then
        AnFill := Tok8
      else if (L8 = 'running') or (L8 = 'paused') then
        AnPlay := Tok8
      else if (L8 = 'none') and not NameSeen then
      begin
        AnName := 'none';
        NameSeen := True;
      end
      else if ((Tok8[1] = '"') or (Tok8[1] = '''') or IsIdentTokenText(Tok8)) and not NameSeen then
      begin
        AnName := Tok8;
        NameSeen := True;
      end
      else
        Exit;
    end;
    AddPair('animation-name', AnName);
    AddPair('animation-duration', AnDur);
    AddPair('animation-timing-function', AnTim);
    AddPair('animation-delay', AnDelay);
    AddPair('animation-iteration-count', AnIter);
    AddPair('animation-direction', AnDir);
    AddPair('animation-fill-mode', AnFill);
    AddPair('animation-play-state', AnPlay);
    Result := True;
  end
  else if (APropKey = 'grid-row') or (APropKey = 'grid-column') or (APropKey = 'grid-area') then
  begin
    var Lines := SplitTopLevelChar(AValue, '/');
    var Names := ShorthandLonghandNames(APropKey);
    if (Length(Lines) = 0) or (Length(Lines) > Length(Names)) then
      Exit;
    for I := 0 to High(Lines) do
      Lines[I] := Trim(Lines[I]);
    for I := 0 to High(Names) do
    begin
      var Line := 'auto';
      if I <= High(Lines) then
        Line := Lines[I]
      else
      begin
        var Source := 0;
        if (I = 3) and (Length(Lines) > 1) then
          Source := 1;
        var First := Lines[Source];
        if (First <> '') and (Pos(' ', First) = 0) and
          not CharInSet(First[1], ['0'..'9', '+', '-']) then
          Line := First;
      end;
      AddPair(Names[I], Line);
    end;
    Result := True;
  end
  else if APropKey = 'grid-template' then
  begin
    var Axes := SplitTopLevelChar(AValue, '/');
    if (Length(Axes) = 0) or (Length(Axes) > 2) then
      Exit;
    var Rows := '';
    var Areas := '';
    var Columns := 'none';
    var PendingRow := False;
    if Length(Axes) = 2 then
      Columns := Trim(Axes[1]);
    for var Token in SplitValueTopLevelSpace(Trim(Axes[0])) do
      if (Token <> '') and CharInSet(Token[1], ['"', '''']) then
      begin
        if PendingRow then
          Rows := Rows + ' auto';
        Areas := Areas + ' ' + Token;
        PendingRow := True;
      end
      else
      begin
        Rows := Rows + ' ' + Token;
        if (Token <> '') and (Token[1] <> '[') then
          PendingRow := False;
      end;
    if PendingRow then
      Rows := Rows + ' auto';
    if Areas = '' then
      Areas := 'none';
    AddPair('grid-template-areas', Trim(Areas));
    AddPair('grid-template-rows', Trim(Rows));
    AddPair('grid-template-columns', Columns);
    Result := True;
  end
  else if APropKey = 'columns' then
  begin
    var ColW: string := 'auto';
    var ColN: string := 'auto';
    var ColNum: Double;
    if Length(Parts) = 0 then
      Exit;
    for I := 0 to High(Parts) do
    begin
      if TryParseDotFloat(Parts[I], ColNum) and (ColNum = Round(ColNum)) and (Pos('.', Parts[I]) = 0) then
        ColN := Parts[I]
      else if (AsciiLower(Parts[I]) = 'auto') or IsLengthToken(Parts[I]) then
      begin
        if AsciiLower(Parts[I]) = 'auto' then
        begin
          // `auto` fills whichever slot is still unset (width first on a lone auto)
          if ColN <> 'auto' then
            ColW := 'auto'
          else if ColW = 'auto' then
            ColW := 'auto'
          else
            ColN := 'auto';
        end
        else
          ColW := Parts[I];
      end
      else
        Exit;
    end;
    AddPair('column-width', ColW);
    AddPair('column-count', ColN);
    Result := True;
  end
  else if APropKey = 'container' then
  begin
    var SlashParts := SplitTopLevelChar(Trim(AValue), '/');
    var CName: string := 'none';
    var CType: string := 'normal';
    if Length(SlashParts) = 2 then
    begin
      CName := Trim(SlashParts[0]);
      if CName = '' then
        CName := 'none';
      CType := AsciiLower(Trim(SlashParts[1]));
      if (CType <> 'normal') and (CType <> 'size') and (CType <> 'inline-size') then
        Exit;
    end
    else if Length(SlashParts) = 1 then
    begin
      var CTok := AsciiLower(Trim(SlashParts[0]));
      if (CTok = 'normal') or (CTok = 'size') or (CTok = 'inline-size') then
        CType := CTok
      else
        CName := Trim(SlashParts[0]);
    end
    else
      Exit;
    AddPair('container-name', CName);
    AddPair('container-type', CType);
    Result := True;
  end
  else if APropKey = 'column-rule' then
  begin
    var CRW: string := 'medium';
    var CRS: string := 'none';
    var CRC: string := 'currentcolor';
    if Length(Parts) = 0 then
      Exit;
    for I := 0 to High(Parts) do
    begin
      var LCR := AsciiLower(Parts[I]);
      if IsBorderStyleKeyword(LCR) then
        CRS := Parts[I]
      else if IsBorderWidthValue(LCR) then
        CRW := Parts[I]
      else
        CRC := Parts[I];
    end;
    AddPair('column-rule-width', CRW);
    AddPair('column-rule-style', CRS);
    AddPair('column-rule-color', CRC);
    Result := True;
  end
  else if (APropKey = 'border') or (APropKey = 'border-top') or (APropKey = 'border-right') or
    (APropKey = 'border-bottom') or (APropKey = 'border-left') then
  begin
    if Length(Parts) = 0 then
      Exit;
    BW := 'medium';
    BSt := 'none';
    BCol := 'currentcolor';
    for I := 0 to High(Parts) do
    begin
      var LP := AsciiLower(Parts[I]);
      if IsBorderStyleKeyword(LP) then
        BSt := Parts[I]
      else if IsBorderWidthValue(LP) then
        BW := Parts[I]
      else
        BCol := Parts[I];
    end;
    var SideFrom: Integer := 0;
    var SideTo: Integer := 3;
    if APropKey <> 'border' then
    begin
      var SN := Copy(APropKey, 8, MaxInt);
      SideFrom := 0;
      while (SideFrom < 4) and (Sides[SideFrom] <> SN) do
        Inc(SideFrom);
      SideTo := SideFrom;
    end;
    for I := SideFrom to SideTo do
    begin
      AddPair('border-' + Sides[I] + '-width', BW);
      AddPair('border-' + Sides[I] + '-style', BSt);
      AddPair('border-' + Sides[I] + '-color', BCol);
    end;
    Result := True;
  end;
end;

type
  TGpCssCandidate = record
    PropKey, PropName, Value: string;
    Important, IsInline: Boolean;
    Origin: TGpCssOrigin;
    Specificity: TGpCssSpecificity;
    Order: Integer;
    Layered: Boolean;    // inside a named/anonymous @layer (not style attribute)
    LayerPath: string;   // per-origin dotted layer path ('' when unlayered)
    Proximity: Integer;  // @scope distance to scoping root; High(Integer) when unscoped (32.d)
  end;

// Cascade level (32.a), ascending weakest→strongest: UA normal 0, user
// normal 1, author normal 2, author !important 3, user !important 4,
// UA !important 5 (origins reverse within !important).
function CascadeLevel(const C: TGpCssCandidate): Integer;
begin
  if C.Important then
    case C.Origin of
      gpCssOriginUA: Result := 5;
      gpCssOriginUser: Result := 4;
    else
      Result := 3;
    end
  else
    case C.Origin of
      gpCssOriginUA: Result := 0;
      gpCssOriginUser: Result := 1;
    else
      Result := 2;
    end;
end;

// Recursive layer ordering (32.f): compares two per-origin layer paths
// segment by segment; siblings order by first registration under their
// common parent; a prefix layer sorts before its sublayers (preorder
// flattening). Returns <0 when A is the weaker (earlier) layer.
function CompareLayerPaths(const A, B: string; const ANames: TArray<string>): Integer; forward;

function CompareCandidate(const A, B: TGpCssCandidate; const ALayerNames: TArray<string>): Integer;
var
  LevelDiff: Integer;
begin
  // ascending; last applied wins
  LevelDiff := CascadeLevel(A) - CascadeLevel(B);
  if LevelDiff <> 0 then
    Exit(LevelDiff);
  // same origin+importance: style attribute beats sheet rules
  if A.IsInline <> B.IsInline then
  begin
    if A.IsInline then
      Result := 1
    else
      Result := -1;
    Exit;
  end;
  // @layer ordering (CSS Cascade 5) sorts before specificity; style attribute exempt.
  // Unlayered sorts last for normal declarations, first for !important;
  // layer order reversed for !important. A.Important = B.Important here.
  if (not A.IsInline) and (not B.IsInline) then
  begin
    if A.Layered <> B.Layered then
    begin
      if A.Important then
        Result := Ord(A.Layered) - Ord(B.Layered)
      else
        Result := Ord(B.Layered) - Ord(A.Layered);
      Exit;
    end;
    if A.Layered and B.Layered and (A.LayerPath <> B.LayerPath) then
    begin
      Result := CompareLayerPaths(A.LayerPath, B.LayerPath, ALayerNames);
      if Result <> 0 then
      begin
        if A.Important then
          Result := -Result;
        Exit;
      end;
    end;
  end;
  Result := A.Specificity.Compare(B.Specificity);
  if Result <> 0 then
    Exit;
  // @scope proximity (32.d): nearer scoping root wins; unscoped is furthest
  if A.Proximity <> B.Proximity then
  begin
    Result := Ord(A.Proximity < B.Proximity) - Ord(A.Proximity > B.Proximity);
    Exit;
  end;
  Result := Ord(A.Order > B.Order) - Ord(A.Order < B.Order);
end;

class function TGpCss.DefaultMediaContext: TGpMediaContext;
begin
  Result := Default(TGpMediaContext);
  Result.MediaType := 'screen';
  Result.Width := 1024;
  Result.Height := 768;
  Result.Orientation := 'landscape';
  Result.ColorScheme := 'light';
  Result.HoverCapable := True;
  Result.FinePointer := True;
  Result.ResolutionDpi := 96;
  Result.PrefersContrast := 'no-preference';
  Result.ForcedColors := 'none';
  Result.Pointer := 'fine';
  Result.AnyHover := 'hover';
  Result.AnyPointer := 'fine';
end;

class function TGpCss.MatchMedia(const AQuery: string; const AContext: TGpMediaContext): TGpMediaQueryList;
begin
  Result := Default(TGpMediaQueryList);
  Result.Media := Trim(AQuery);
  Result.Matches := MediaMatches(AQuery, AContext);
end;

class function TGpCss.GetComputedStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpCssComputedStyle;
begin
  Result := GetComputedStyleCtx(AElement, ASheets, DefaultMediaContext);
end;

type
  // One @scope context (32.d): start selectors find the scoping root
  // (StartIsDocumentRoot = default top-level start), end selectors are
  // the scope boundary (nil = none).
  TGpCssScopeContext = record
    StartSels: TGpCssSelectorList;
    StartIsDocumentRoot: Boolean;
    EndSels: TGpCssSelectorList;
  end;

  TGpCssFlatRule = record
    Rule: TGpCssStyleRule; // nil for synthetic at-rule-declaration entries (30.c)
    Decls: TGpCssDeclarationList; // assigned only for synthetic entries
    Selectors: TGpCssSelectorList; // assigned when HasSelectors (nesting-resolved)
    HasSelectors: Boolean;
    Layered: Boolean;    // inside a named/anonymous @layer
    LayerPath: string;   // per-origin dotted layer path ('' when unlayered)
    Origin: TGpCssOrigin;
    ScopeContexts: TArray<TGpCssScopeContext>; // enclosing @scope contexts, outer first
    ContainerPreludes: TArray<string>; // enclosing @container preludes (35.c), outer first
    IsStarting: Boolean; // inside @starting-style (35.f): excluded from normal cascade
  end;

  TGpCssPreparedCascade = class
  private
    FSheets: TArray<TGpCssStyleSheet>;
    FMedia: TGpMediaContext;
    FCssSerial: UInt64;
    FIndex: TObjectDictionary<string, TList<Integer>>;
    procedure AddToIndex(const AKey: string; ARule: Integer);
  public
    Rules: TArray<TGpCssFlatRule>;
    LayerNames: TArray<string>;
    constructor Create(const ASheets: TArray<TGpCssStyleSheet>; const AMedia: TGpMediaContext);
    destructor Destroy; override;
    function AppliesTo(const ASheets: TArray<TGpCssStyleSheet>; const AMedia: TGpMediaContext): Boolean;
    function CandidateRules(AElement: TGpElement): TArray<Integer>;
  end;

threadvar
  GPreparedCascade: TGpCssPreparedCascade;

function IndexOfLayerName(const Names: TArray<string>; const Name: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Names) do
    if Names[I] = Name then
      Exit(I);
  Result := -1;
end;

function SplitLayerPath(const APath: string): TArray<string>;
var
  Start, I: Integer;
begin
  Result := nil;
  if APath = '' then
    Exit;
  Start := 1;
  for I := 1 to Length(APath) + 1 do
    if (I > Length(APath)) or (APath[I] = '.') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(APath, Start, I - Start);
      Start := I + 1;
    end;
end;

function CompareLayerPaths(const A, B: string; const ANames: TArray<string>): Integer;
var
  ASegs, BSegs: TArray<string>;
  I, MinLen, IdxA, IdxB: Integer;
  Prefix: string;
begin
  Result := 0;
  if A = B then
    Exit;
  ASegs := SplitLayerPath(A);
  BSegs := SplitLayerPath(B);
  MinLen := Length(ASegs);
  if Length(BSegs) < MinLen then
    MinLen := Length(BSegs);
  Prefix := '';
  for I := 0 to MinLen - 1 do
  begin
    if ASegs[I] <> BSegs[I] then
    begin
      if Prefix = '' then
      begin
        IdxA := IndexOfLayerName(ANames, ASegs[I]);
        IdxB := IndexOfLayerName(ANames, BSegs[I]);
      end
      else
      begin
        IdxA := IndexOfLayerName(ANames, Prefix + '.' + ASegs[I]);
        IdxB := IndexOfLayerName(ANames, Prefix + '.' + BSegs[I]);
      end;
      if IdxA < 0 then IdxA := High(ANames) + 1;
      if IdxB < 0 then IdxB := High(ANames) + 1;
      Result := Ord(IdxA > IdxB) - Ord(IdxA < IdxB);
      Exit;
    end;
    if Prefix <> '' then
      Prefix := Prefix + '.';
    Prefix := Prefix + ASegs[I];
  end;
  // one path is a prefix of the other: the ancestor sorts first
  // (weaker), sublayers after it (preorder flattening, 32.f)
  Result := Ord(Length(ASegs) > Length(BSegs)) - Ord(Length(ASegs) < Length(BSegs));
end;

procedure RegisterLayer(var Names: TArray<string>; const Name: string);
begin
  if Name = '' then
    Exit;
  if IndexOfLayerName(Names, Name) >= 0 then
    Exit;
  SetLength(Names, Length(Names) + 1);
  Names[High(Names)] := Name;
end;

// `a.b.c` registers `a`, `a.b`, `a.b.c` in order (CSS Cascade 5 nested layers)
procedure RegisterLayerPath(var Names: TArray<string>; const Name: string);
var
  P: Integer;
begin
  if Name = '' then
    Exit;
  for P := 1 to Length(Name) - 1 do
    if Name[P] = '.' then
      RegisterLayer(Names, Copy(Name, 1, P - 1));
  RegisterLayer(Names, Name);
end;

function NormalizeLayerName(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] > ' ' then
      Result := Result + S[I];
end;

function SplitLayerNames(const S: string): TArray<string>;
var
  I: Integer;
  Cur, Part: string;
begin
  Result := nil;
  Cur := '';
  for I := 1 to Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = ',') then
    begin
      Part := NormalizeLayerName(Cur);
      if Part <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Part;
      end;
      Cur := '';
    end
    else
      Cur := Cur + S[I];
  end;
end;

function ChildLayerName(const Parent, Child: string): string;
begin
  if Parent = '' then
    Result := Child
  else
    Result := Parent + '.' + Child;
end;

function SplitSelectorListTop(const S: string): TArray<string>;
var
  Depth, Start: Integer;
begin
  Result := nil;
  Depth := 0;
  Start := 1;
  var Source := TGpCss.Preprocess(S);
  for var T in TGpCss.Tokenize(Source) do
  begin
    case T.Kind of
      gpCssFunction, gpCssOpenParen, gpCssOpenSquare, gpCssOpenBrace:
        Inc(Depth);
      gpCssCloseParen, gpCssCloseSquare, gpCssCloseBrace:
        if Depth > 0 then
          Dec(Depth);
    end;
    if (T.Kind = gpCssEof) or ((T.Kind = gpCssComma) and (Depth = 0)) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(Source, Start, T.StartPos - Start);
      Start := T.EndPos;
    end;
  end;
end;

// CSS Nesting desugaring (30.c): `&` becomes `:is(parent)`, a selector
// without `&` is a descendant selector, and a leading combinator anchors
// to the parent the same way.
function ResolveNestedSelectorText(const AParent, ANested: string): string;
var
  Parts: TArray<string>;
  Part, OutPart, Anchor: string;
  I, BracketDepth: Integer;
  C, Quote: Char;
  HasAmp: Boolean;
begin
  Anchor := ':is(' + Trim(AParent) + ')';
  Parts := SplitSelectorListTop(ANested);
  Result := '';
  for Part in Parts do
  begin
    if Trim(Part) = '' then
      Continue;
    HasAmp := False;
    BracketDepth := 0;
    Quote := #0;
    for I := 1 to Length(Part) do
    begin
      C := Part[I];
      if Quote <> #0 then
      begin
        if (C = Quote) and (I >= 2) and (Part[I - 1] <> '\') then
          Quote := #0;
      end
      else if (C = '"') or (C = '''') then
        Quote := C
      else if C = '[' then
        Inc(BracketDepth)
      else if C = ']' then
      begin
        if BracketDepth > 0 then
          Dec(BracketDepth);
      end
      else if (C = '&') and (BracketDepth = 0) then
        HasAmp := True;
    end;
    if HasAmp then
    begin
      OutPart := '';
      BracketDepth := 0;
      Quote := #0;
      for I := 1 to Length(Part) do
      begin
        C := Part[I];
        if Quote <> #0 then
        begin
          if (C = Quote) and (I >= 2) and (Part[I - 1] <> '\') then
            Quote := #0;
          OutPart := OutPart + C;
        end
        else if (C = '"') or (C = '''') then
        begin
          Quote := C;
          OutPart := OutPart + C;
        end
        else if C = '[' then
        begin
          Inc(BracketDepth);
          OutPart := OutPart + C;
        end
        else if C = ']' then
        begin
          if BracketDepth > 0 then
            Dec(BracketDepth);
          OutPart := OutPart + C;
        end
        else if (C = '&') and (BracketDepth = 0) then
          OutPart := OutPart + Anchor
        else
          OutPart := OutPart + C;
      end;
    end
    else
      OutPart := Anchor + ' ' + Part;
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + OutPart;
  end;
end;

// ---------- @scope (32.d) ----------

procedure ScopeSkipWs(const AToks: TGpCssTokenList; var AIdx: Integer);
begin
  while (AIdx < Length(AToks)) and (AToks[AIdx].Kind = gpCssWhitespace) do
    Inc(AIdx);
end;

function ScopeCollectParen(const AToks: TGpCssTokenList; var AIdx: Integer; out AText: string): Boolean;
var
  Depth, Start: Integer;
  Slice: TGpCssTokenList;
  I: Integer;
begin
  Result := False;
  AText := '';
  ScopeSkipWs(AToks, AIdx);
  if (AIdx >= Length(AToks)) or (AToks[AIdx].Kind <> gpCssOpenParen) then
    Exit;
  Inc(AIdx); // past '('
  Start := AIdx;
  Depth := 1;
  while AIdx < Length(AToks) do
  begin
    if (AToks[AIdx].Kind = gpCssOpenParen) or (AToks[AIdx].Kind = gpCssFunction) then
      Inc(Depth)
    else if AToks[AIdx].Kind = gpCssCloseParen then
    begin
      Dec(Depth);
      if Depth = 0 then
        Break;
    end;
    Inc(AIdx);
  end;
  if Depth <> 0 then
    Exit;
  SetLength(Slice, AIdx - Start);
  for I := Start to AIdx - 1 do
    Slice[I - Start] := AToks[I];
  AText := TGpCss.SerializeTokens(Slice);
  Inc(AIdx); // past ')'
  Result := True;
end;

function ScopeAtKeyword(const AToks: TGpCssTokenList; var AIdx: Integer; const AKw: string): Boolean;
begin
  ScopeSkipWs(AToks, AIdx);
  Result := (AIdx < Length(AToks)) and (AToks[AIdx].Kind = gpCssIdent) and
    AsciiEqCI(AToks[AIdx].Value, AKw);
  if Result then
    Inc(AIdx);
end;

// Parses an @scope prelude: `(<start-list>) [to (<end-list>)]`, with
// either part optional (missing start = nested parent text, or the
// document root at top level). Lenient staged fallback: an
// unparenthesized prelude is treated as the start selector list.
function ParseScopePrelude(const APrelude, AParentText: string; out AStartText, AEndText: string; out AIsDocRoot: Boolean): Boolean;
var
  Toks: TGpCssTokenList;
  Idx: Integer;
begin
  Result := True;
  AStartText := Trim(AParentText);
  AIsDocRoot := AStartText = '';
  AEndText := '';
  Toks := TGpCss.Tokenize(APrelude);
  Idx := 0;
  ScopeSkipWs(Toks, Idx);
  if (Idx >= Length(Toks)) or (Toks[Idx].Kind = gpCssEof) then
    Exit; // empty prelude: defaults above
  if (Toks[Idx].Kind = gpCssIdent) and AsciiEqCI(Toks[Idx].Value, 'to') then
  begin
    Inc(Idx);
    if not ScopeCollectParen(Toks, Idx, AEndText) then
      Exit(False);
    Exit;
  end;
  if Toks[Idx].Kind = gpCssOpenParen then
  begin
    if not ScopeCollectParen(Toks, Idx, AStartText) then
      Exit(False);
    AIsDocRoot := False;
    if ScopeAtKeyword(Toks, Idx, 'to') then
    begin
      if not ScopeCollectParen(Toks, Idx, AEndText) then
        Exit(False);
    end;
    Exit;
  end;
  // unparenthesized (invalid per spec; lenient staged)
  AStartText := Trim(APrelude);
  AIsDocRoot := False;
end;

function ElementInScope(const E: TGpElement; const AContexts: TArray<TGpCssScopeContext>;
  out ARoot: TGpElement; out AProximity: Integer): Boolean;
var
  Doc: TGpDocument;
  DocEl, CurRoot, R, N: TGpElement;
  Idx, Dist: Integer;
  P: TGpNode;
  Matched: Boolean;
begin
  Result := False;
  ARoot := nil;
  AProximity := 0;
  if E = nil then
    Exit;
  Doc := RootDocumentOf(E);
  if Doc <> nil then
    DocEl := Doc.DocumentElement
  else
    DocEl := nil;
  CurRoot := DocEl; // :scope for the outermost start selectors
  for Idx := 0 to High(AContexts) do
  begin
    R := nil;
    N := E;
    while N <> nil do
    begin
      if AContexts[Idx].StartIsDocumentRoot then
        Matched := N = DocEl
      else
        Matched := TGpCss.MatchesListScope(N, AContexts[Idx].StartSels, CurRoot);
      if Matched then
      begin
        R := N;
        Break;
      end;
      if N = CurRoot then
        Break; // never ascend above the enclosing scope root
      P := N.Parent;
      if (P = nil) or (P.Kind <> gpNodeElement) then
        Break;
      N := TGpElement(P);
    end;
    if R = nil then
      Exit;
    // scope-end boundary: E up to (excluding) R must not match the end list
    if Length(AContexts[Idx].EndSels) > 0 then
    begin
      N := E;
      while (N <> nil) and (N <> R) do
      begin
        if TGpCss.MatchesListScope(N, AContexts[Idx].EndSels, R) then
          Exit;
        P := N.Parent;
        if (P = nil) or (P.Kind <> gpNodeElement) then
          Break;
        N := TGpElement(P);
      end;
    end;
    Dist := 0;
    N := E;
    while N <> R do
    begin
      P := N.Parent;
      if P = nil then
        Break;
      N := TGpElement(P);
      Inc(Dist);
    end;
    CurRoot := R;
    AProximity := Dist;
  end;
  ARoot := CurRoot;
  Result := True;
end;

procedure AddStyleRules(const Rules: TGpCssRuleList; const Ctx: TGpMediaContext; const CurrentLayer: string;
  const AParentText: string; const AOrigin: TGpCssOrigin; const AScopeContexts: TArray<TGpCssScopeContext>;
  const AContainers: TArray<string>; const AInStarting: Boolean;
  var Flat: TArray<TGpCssFlatRule>; var FlatCount: Integer;
  var LayerNames: TArray<string>; var AnonCounter: Integer);
var
  R: TGpCssRule;
  AR: TGpCssAtRule;
  I: Integer;
  LName, ChildLayer, PreludeName, ResolvedText: string;
  Names: TArray<string>;
  Recurse: Boolean;
  CurrContexts: TArray<TGpCssScopeContext>;
  CurrContainers: TArray<string>;
  ChildStarting: Boolean;

  // Layers are per-origin (32.a): registry keys carry the origin prefix.
  function LayerKeyOf(const AName: string): string;
  begin
    if AName = '' then
      Result := ''
    else
      Result := IntToStr(Ord(AOrigin)) + '|' + AName;
  end;

  function AppendRule: Integer;
  begin
    if FlatCount = Length(Flat) then
      SetLength(Flat, Length(Flat) * 2 + 16);
    Result := FlatCount;
    Inc(FlatCount);
  end;

begin
  if Rules = nil then
    Exit;
  for I := 0 to Rules.Count - 1 do
  begin
    R := Rules[I];
    if R = nil then
      Continue;
    var Namespaces := R.SelectorNamespaces;
    if R.Kind = gpCssRuleStyle then
    begin
      var StyleRule := TGpCssStyleRule(R);
      ResolvedText := StyleRule.SelectorText;
      var RuleIndex := AppendRule;
      Flat[RuleIndex].Rule := StyleRule;
      Flat[RuleIndex].Layered := CurrentLayer <> '';
      Flat[RuleIndex].LayerPath := LayerKeyOf(CurrentLayer);
      Flat[RuleIndex].Origin := AOrigin;
      Flat[RuleIndex].ScopeContexts := AScopeContexts;
      Flat[RuleIndex].ContainerPreludes := AContainers;
      Flat[RuleIndex].IsStarting := AInStarting;
      if AParentText <> '' then
      begin
        ResolvedText := ResolveNestedSelectorText(AParentText, ResolvedText);
        Flat[RuleIndex].HasSelectors := True;
        Flat[RuleIndex].Selectors := ParseSelectors(ResolvedText, Namespaces);
      end;
      if ((AParentText = '') and StyleRule.InvalidSelector) or
        ((AParentText <> '') and (Length(Flat[RuleIndex].Selectors) = 0)) then
        Continue;
      // nested rules resolve against this rule's resolved selector (30.c)
      AddStyleRules(StyleRule.NestedRules, Ctx, CurrentLayer, ResolvedText, AOrigin, AScopeContexts, AContainers, AInStarting, Flat, FlatCount, LayerNames, AnonCounter);
      Continue;
    end;
    // at-rule contexts
    AR := TGpCssAtRule(R);
    LName := AsciiLower(AR.Name);
    ChildLayer := CurrentLayer;
    CurrContexts := AScopeContexts;
    CurrContainers := AContainers;
    ChildStarting := AInStarting;
    Recurse := False;
    if (LName = 'scope') then
    begin
      var SText, EText: string;
      var IsDocRoot: Boolean;
      if ParseScopePrelude(AR.Prelude, AParentText, SText, EText, IsDocRoot) then
      begin
        var NewCtx: TGpCssScopeContext;
          NewCtx := Default(TGpCssScopeContext);
        NewCtx.StartIsDocumentRoot := IsDocRoot;
        if IsDocRoot then
          NewCtx.StartSels := nil
        else
          NewCtx.StartSels := ParseSelectors(SText, Namespaces);
        if EText <> '' then
          NewCtx.EndSels := ParseSelectors(EText, Namespaces)
        else
          NewCtx.EndSels := nil;
        if (not IsDocRoot and (Length(NewCtx.StartSels) = 0)) or
          ((EText <> '') and (Length(NewCtx.EndSels) = 0)) then
          Recurse := False // invalid scope selectors: drop the block
        else
        begin
          SetLength(CurrContexts, Length(CurrContexts) + 1);
          CurrContexts[High(CurrContexts)] := NewCtx;
          Recurse := AR.HasBlock;
        end;
      end;
    end
    else if (LName = 'supports') then
      Recurse := SupportsEval(AR.Prelude, Namespaces)
    else if (LName = 'media') then
      Recurse := TGpCss.MediaMatches(AR.Prelude, Ctx)
    else if (LName = 'layer') then
    begin
      if AR.HasBlock then
      begin
        PreludeName := NormalizeLayerName(AR.Prelude);
        if PreludeName = '' then
        begin
          Inc(AnonCounter);
          PreludeName := '#' + IntToStr(AnonCounter); // anonymous: distinct, unrepeatable
        end;
        ChildLayer := ChildLayerName(CurrentLayer, PreludeName);
        RegisterLayerPath(LayerNames, LayerKeyOf(ChildLayer));
        Recurse := True;
      end
      else
      begin
        // statement form `@layer a, b;`: register order only (nested under current layer)
        Names := SplitLayerNames(AR.Prelude);
        for var J := 0 to High(Names) do
          RegisterLayerPath(LayerNames, LayerKeyOf(ChildLayerName(CurrentLayer, Names[J])));
      end;
    end
    else if (LName = 'container') then
    begin
      // 35.c: collect the prelude; evaluated per element at match time
      // (the query container depends on the element's ancestors).
      SetLength(CurrContainers, Length(CurrContainers) + 1);
      CurrContainers[High(CurrContainers)] := Trim(AR.Prelude);
      Recurse := AR.HasBlock;
    end
    else if (LName = 'starting-style') then
    begin
      // 35.f: rules inside are starting-style rules, not normal cascade.
      ChildStarting := True;
      Recurse := AR.HasBlock;
    end
    else if (LName = 'page') then
    begin
      // 30.b: @page is explicitly ignored in the document cascade.
      Recurse := False;
    end;
    // other at-rules (@import handled at resolve time, @font-face /
    // @keyframes / @property descriptors consumed later): no cascade.
    if Recurse then
    begin
      // Declarations directly inside an at-rule nested in a style rule
      // apply to the parent selector (CSS Nesting).
      if (AParentText <> '') and AR.HasBlock and (Length(AR.Declarations) > 0) then
      begin
        var RuleIndex := AppendRule;
        Flat[RuleIndex].Decls := AR.Declarations;
        Flat[RuleIndex].HasSelectors := True;
        Flat[RuleIndex].Selectors := ParseSelectors(AParentText, Namespaces);
        Flat[RuleIndex].Layered := ChildLayer <> '';
        Flat[RuleIndex].LayerPath := LayerKeyOf(ChildLayer);
        Flat[RuleIndex].Origin := AOrigin;
        Flat[RuleIndex].ScopeContexts := CurrContexts;
        Flat[RuleIndex].ContainerPreludes := CurrContainers;
        Flat[RuleIndex].IsStarting := ChildStarting;
      end;
      AddStyleRules(AR.NestedRules, Ctx, ChildLayer, AParentText, AOrigin, CurrContexts, CurrContainers, ChildStarting, Flat, FlatCount, LayerNames, AnonCounter);
    end;
  end;
end;

procedure FlattenCascade(const ASheets: TArray<TGpCssStyleSheet>; const AMedia: TGpMediaContext;
  out ARules: TArray<TGpCssFlatRule>; out ALayers: TArray<string>);
var
  Count, AnonCounter: Integer;
begin
  Count := 0;
  AnonCounter := 0;
  for var Sheet in ASheets do
    if Sheet <> nil then
      AddStyleRules(Sheet.Rules, AMedia, '', '', Sheet.Origin, nil, nil, False,
        ARules, Count, ALayers, AnonCounter);
  SetLength(ARules, Count);
end;

function FlatRuleSelectors(const ARule: TGpCssFlatRule): TGpCssSelectorList;
begin
  if ARule.HasSelectors then
    Result := ARule.Selectors
  else if (ARule.Rule <> nil) and not ARule.Rule.InvalidSelector then
    Result := ARule.Rule.Selectors
  else
    Result := nil;
end;

function SelectorIndexKey(const ASelector: TGpCssComplexSelector): string;
var
  TagKey, ClassKey: string;
begin
  // ASCII folding makes the index conservative for quirks-mode IDs and
  // classes; the full matcher still checks case and selector specificity.
  if Length(ASelector.Compounds) > 0 then
    for var Simple in ASelector.Compounds[High(ASelector.Compounds)].Simples do
      case Simple.Kind of
        gpCssSimpleId: Exit('#' + AsciiLower(Simple.Name));
        gpCssSimpleClass: ClassKey := '.' + AsciiLower(Simple.Name);
        gpCssSimpleType: TagKey := AsciiLower(Simple.Name);
      end;
  Result := ClassKey;
  if Result = '' then
    Result := TagKey;
end;

constructor TGpCssPreparedCascade.Create(const ASheets: TArray<TGpCssStyleSheet>;
  const AMedia: TGpMediaContext);
begin
  inherited Create;
  FSheets := ASheets;
  FMedia := AMedia;
  FCssSerial := TGpCssMutationSerial;
  FlattenCascade(ASheets, AMedia, Rules, LayerNames);
  FIndex := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  for var I := 0 to High(Rules) do
    for var Selector in FlatRuleSelectors(Rules[I]) do
      AddToIndex(SelectorIndexKey(Selector), I);
end;

destructor TGpCssPreparedCascade.Destroy;
begin
  FIndex.Free;
  inherited;
end;

procedure TGpCssPreparedCascade.AddToIndex(const AKey: string; ARule: Integer);
var
  Bucket: TList<Integer>;
begin
  if not FIndex.TryGetValue(AKey, Bucket) then
  begin
    Bucket := TList<Integer>.Create;
    FIndex.Add(AKey, Bucket);
  end;
  if (Bucket.Count = 0) or (Bucket.Last <> ARule) then
    Bucket.Add(ARule);
end;

function TGpCssPreparedCascade.AppliesTo(const ASheets: TArray<TGpCssStyleSheet>;
  const AMedia: TGpMediaContext): Boolean;
begin
  Result := (Pointer(FSheets) = Pointer(ASheets)) and (FCssSerial = TGpCssMutationSerial) and
    (FMedia.MediaType = AMedia.MediaType) and (FMedia.Width = AMedia.Width) and
    (FMedia.Height = AMedia.Height) and (FMedia.Orientation = AMedia.Orientation) and
    (FMedia.ColorScheme = AMedia.ColorScheme) and (FMedia.ReducedMotion = AMedia.ReducedMotion) and
    (FMedia.HoverCapable = AMedia.HoverCapable) and (FMedia.FinePointer = AMedia.FinePointer) and
    (FMedia.ResolutionDpi = AMedia.ResolutionDpi) and (FMedia.PrefersContrast = AMedia.PrefersContrast) and
    (FMedia.ForcedColors = AMedia.ForcedColors) and (FMedia.Pointer = AMedia.Pointer) and
    (FMedia.AnyHover = AMedia.AnyHover) and (FMedia.AnyPointer = AMedia.AnyPointer);
end;

function TGpCssPreparedCascade.CandidateRules(AElement: TGpElement): TArray<Integer>;
var
  Candidates: TList<Integer>;

  procedure IncludeBucket(const AKey: string);
  var
    Bucket: TList<Integer>;
  begin
    if FIndex.TryGetValue(AKey, Bucket) then
      Candidates.AddRange(Bucket);
  end;

begin
  Candidates := TList<Integer>.Create;
  try
    IncludeBucket('');
    if AElement <> nil then
    begin
      IncludeBucket('#' + AsciiLower(AElement.Id));
      IncludeBucket(AsciiLower(AElement.LocalName));
      for var Token in AElement.ClassTokens do
        IncludeBucket('.' + AsciiLower(Token));
    end;
    Candidates.Sort;
    Result := Candidates.ToArray;
  finally
    Candidates.Free;
  end;
end;

class procedure TGpCss.WithPreparedCascade(const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const ARun: TProc);
var
  Previous, Prepared: TGpCssPreparedCascade;
begin
  Previous := GPreparedCascade;
  Prepared := TGpCssPreparedCascade.Create(ASheets, AMediaContext);
  try
    GPreparedCascade := Prepared;
    ARun();
  finally
    GPreparedCascade := Previous;
    Prepared.Free;
  end;
end;

function ContainsStr(const A: TArray<string>; const S: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(A) do
    if A[I] = S then
      Exit(True);
  Result := False;
end;

function IsRevertLayer(const V: string): Boolean;
begin
  Result := AsciiLower(Trim(V)) = 'revert-layer';
end;

// same cascade layer (origin + layered flag + inline flag + order index)
function LayerExcluded(const Excl: TArray<TGpCssCandidate>; const C: TGpCssCandidate): Boolean;
var
  E: Integer;
begin
  for E := 0 to High(Excl) do
    if (Excl[E].Origin = C.Origin) and (Excl[E].Layered = C.Layered) and (Excl[E].IsInline = C.IsInline) and (Excl[E].LayerPath = C.LayerPath) then
      Exit(True);
  Result := False;
end;

function IsRevertKeyword(const V: string): Boolean;
begin
  Result := AsciiLower(Trim(V)) = 'revert';
end;

function OriginExcluded(const ExclOrigins: TArray<TGpCssOrigin>; const AOrigin: TGpCssOrigin): Boolean;
var
  E: Integer;
begin
  for E := 0 to High(ExclOrigins) do
    if ExclOrigins[E] = AOrigin then
      Exit(True);
  Result := False;
end;

// True when the selector carries a generated pseudo-element (anything
// except ::slotted, which styles the slotted element itself). AName is
// that pseudo-element's name when there is exactly one and it sits in
// the final compound; '@bad' otherwise (misplaced/duplicated).
function SelectorPseudoElement(const Sel: TGpCssComplexSelector; out AName: string): Boolean;
var
  I, J: Integer;
  Count: Integer;
begin
  Result := False;
  AName := '';
  Count := 0;
  for I := 0 to High(Sel.Compounds) do
    for J := 0 to High(Sel.Compounds[I].Simples) do
      if (Sel.Compounds[I].Simples[J].Kind = gpCssSimplePseudoElement) and
        (Sel.Compounds[I].Simples[J].Name <> 'slotted') then
      begin
        Result := True;
        Inc(Count);
        if I <> High(Sel.Compounds) then
          AName := '@bad'
        else if Count = 1 then
          AName := Sel.Compounds[I].Simples[J].Name
        else
          AName := '@bad';
      end;
end;

// ---------- container queries ----------

threadvar
  GQueryStyles: TDictionary<TGpElement, TGpCssComputedStyle>;

function QueryStyle(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const ACtx: TGpMediaContext; const AStyleProvider: TGpQueryStyleProvider): TGpCssComputedStyle;
begin
  if not GQueryStyles.TryGetValue(AElement, Result) then
  begin
    if Assigned(AStyleProvider) then
    begin
      var Parent := AElement.Parent;
      var HasParent := (Parent <> nil) and (Parent.Kind = gpNodeElement);
      var ParentStyle := TGpCssComputedStyle.Create(nil);
      if HasParent then
        ParentStyle := QueryStyle(TGpElement(Parent), ASheets, ACtx, AStyleProvider);
      Result := AStyleProvider(AElement, ASheets, ACtx, ParentStyle, HasParent);
    end
    else
      Result := TGpCss.GetComputedStyleCtx(AElement, ASheets, ACtx);
    GQueryStyles.Add(AElement, Result);
  end;
end;

procedure ParseContainerPrelude(const APrelude: string; out AName, AQuery: string);
var
  S: string;
  I: Integer;
begin
  S := Trim(APrelude);
  AName := '';
  AQuery := S;
  if (S = '') or (S[1] = '(') then
    Exit;
  if Copy(AsciiLower(S), 1, 6) = 'style(' then
    Exit; // style query without a container name
  I := 1;
  while (I <= Length(S)) and (S[I] <> ' ') and (S[I] <> #9) and (S[I] <> '(') do
    Inc(I);
  AName := Copy(S, 1, I - 1);
  AQuery := Trim(Copy(S, I, MaxInt));
end;

function ParseLengthPx(const S: string; out Val: Double): Boolean; forward;

function ContainerLength(const AValue: string; const ABasis, AFont: Double;
  const ACtx: TGpMediaContext; out ASize: Double): Boolean;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  V := AsciiLower(Trim(AValue));
  ASize := 0;
  if (Length(V) >= 2) and (V[Length(V)] = '%') then
  begin
    Val(Trim(Copy(V, 1, Length(V) - 1)), N, Code);
    Result := (Code = 0) and (ABasis >= 0);
    if Result then
      ASize := N * ABasis / 100;
    Exit;
  end;
  var UnitName := Copy(V, Length(V) - 1, 2);
  if (UnitName = 'vw') or (UnitName = 'vh') then
  begin
    Val(Copy(V, 1, Length(V) - 2), N, Code);
    if Code = 0 then
      if UnitName = 'vw' then
        ASize := N * ACtx.Width / 100
      else
        ASize := N * ACtx.Height / 100;
    Result := Code = 0;
    Exit;
  end;
  Result := ParseLengthPx(V, ASize);
  if Result and (UnitName = 'em') and (Copy(V, Length(V) - 2, 3) <> 'rem') then
    ASize := ASize * AFont / 16;
end;

function CascadedContainerSize(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const ACtx: TGpMediaContext; const AAxis: string; const AStyleProvider: TGpQueryStyleProvider): Double;
var
  Basis, Size, Font, Edge, Edges: Double;
  S: TGpCssComputedStyle;
  Sides: TArray<string>;
begin
  S := QueryStyle(AElement, ASheets, ACtx, AStyleProvider);
  var Horizontal := AAxis = 'width';
  Basis := -1;
  if Horizontal then
    Basis := ACtx.Width;
  var SizeValue := Trim(S.GetPropertyValue(AAxis));
  var Parent := AElement.Parent;
  if (Parent <> nil) and (Parent.Kind = gpNodeElement) and
    (Horizontal or (Pos('%', SizeValue) > 0) or (SizeValue = 'inherit')) then
    Basis := CascadedContainerSize(TGpElement(Parent), ASheets, ACtx, AAxis, AStyleProvider);
  if not ParseLengthPx(S.GetPropertyValue('font-size'), Font) then
    Font := 16;
  var Definite := ContainerLength(SizeValue, Basis, Font, ACtx, Size);
  if SizeValue = 'inherit' then
  begin
    Definite := Basis >= 0;
    Size := Basis;
  end;
  if not Definite then
  begin
    if Horizontal then
      Size := Basis
    else if SameText(S.GetPropertyValue('container-type'), 'size') then
      Size := 0
    else
      Exit(-1);
  end;
  var Limit: Double;
  if ContainerLength(S.GetPropertyValue('max-' + AAxis), Basis, Font, ACtx, Limit) then
    Size := Min(Size, Limit);
  if ContainerLength(S.GetPropertyValue('min-' + AAxis), Basis, Font, ACtx, Limit) then
    Size := Max(Size, Limit);
  if (Horizontal and not Definite) or SameText(S.GetPropertyValue('box-sizing'), 'border-box') then
  begin
    Edges := 0;
    if Horizontal then Sides := ['left', 'right'] else Sides := ['top', 'bottom'];
    for var Side in Sides do
    begin
      if ContainerLength(S.GetPropertyValue('padding-' + Side), Basis, Font, ACtx, Edge) then
        Edges := Edges + Edge;
      var BorderStyle := S.GetPropertyValue('border-' + Side + '-style');
      if (BorderStyle <> '') and (BorderStyle <> 'none') and (BorderStyle <> 'hidden') then
      begin
        var BorderWidth := S.GetPropertyValue('border-' + Side + '-width');
        if BorderWidth = 'thin' then Edge := 1
        else if BorderWidth = 'thick' then Edge := 5
        else if not ContainerLength(BorderWidth, Basis, Font, ACtx, Edge) then Edge := 3;
        Edges := Edges + Edge;
      end;
      if Horizontal and not Definite and
        ContainerLength(S.GetPropertyValue('margin-' + Side), Basis, Font, ACtx, Edge) then
        Edges := Edges + Edge;
    end;
    Size := Size - Edges;
  end;
  Result := Max(0, Size);
end;

function FindQueryContainer(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const AName: string;
  const AIncludeSelf, ANeedsWidth, ANeedsHeight: Boolean;
  out AStyle: TGpCssComputedStyle; out AWidth, AHeight: Double; out AType: string;
  const AStyleProvider: TGpQueryStyleProvider): Boolean;
var
  P: TGpNode;
  Anc: TGpElement;
  AncStyle: TGpCssComputedStyle;
  CType, CNames: string;
  NameParts: TArray<string>;
  I: Integer;
  Matched, OwnCache: Boolean;
begin
  Result := False;
  AStyle := TGpCssComputedStyle.Create(nil);
  AWidth := 0;
  AHeight := 0;
  AType := '';
  if AElement = nil then
    Exit;
  OwnCache := GQueryStyles = nil;
  if OwnCache then
    GQueryStyles := TDictionary<TGpElement, TGpCssComputedStyle>.Create;
  try
    // A pseudo-element is a child of its originating element for this search.
    P := AElement;
    if not AIncludeSelf then
      P := P.Parent;
    while (P <> nil) and (P.Kind = gpNodeElement) do
    begin
      Anc := TGpElement(P);
      AncStyle := QueryStyle(Anc, ASheets, AMediaContext, AStyleProvider);
      CType := AsciiLower(Trim(AncStyle.GetPropertyValue('container-type')));
      if (CType = 'size') or ((CType = 'inline-size') and not ANeedsHeight) or
        (not ANeedsWidth and not ANeedsHeight) then
      begin
        Matched := AName = '';
        if not Matched then
        begin
          CNames := Trim(AncStyle.GetPropertyValue('container-name'));
          NameParts := SplitValueTopLevelSpace(CNames);
          for I := 0 to High(NameParts) do
            if NameParts[I] = AName then
              Matched := True;
        end;
        if Matched then
        begin
          AStyle := AncStyle;
          AType := CType;
          if ANeedsWidth then
            AWidth := CascadedContainerSize(Anc, ASheets, AMediaContext, 'width', AStyleProvider);
          if (CType = 'size') and (ANeedsWidth or ANeedsHeight) then
            AHeight := CascadedContainerSize(Anc, ASheets, AMediaContext, 'height', AStyleProvider);
          Exit(True);
        end;
      end;
      P := P.Parent;
    end;
  finally
    if OwnCache then
      FreeAndNil(GQueryStyles);
  end;
end;

function EvalContainerPrelude(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const APrelude: string; const AIncludeSelf: Boolean;
  const AStyleProvider: TGpQueryStyleProvider): Boolean;
var
  QName, Query, Part, PartLower: string;
  CStyle: TGpCssComputedStyle;
  CW, CH: Double;
  CType: string;
  Ctx: TGpMediaContext;
  Alts, AndParts: TArray<string>;
  AI, PI2: Integer;
  AltOk, NeedsWidth, NeedsHeight: Boolean;
  Inner, DeclName, DeclValue, Actual: string;
  Decls: TGpCssDeclarationList;
  DI: Integer;
begin
  Result := False;
  ParseContainerPrelude(APrelude, QName, Query);
  if Query = '' then
    Exit(False);
  Alts := SplitTopLevelChar(Query, ',');
  NeedsWidth := False;
  NeedsHeight := False;
  for var Alt in Alts do
    for var Feature in SplitTopLevel(Trim(Alt), 'and') do
    begin
      PartLower := AsciiLower(Trim(Feature));
      if (Pos('style(', PartLower) = 1) or (Pos('(style(', PartLower) = 1) then
        Continue;
      NeedsWidth := True;
      NeedsHeight := NeedsHeight or (Pos('height', PartLower) > 0) or
        (Pos('aspect-ratio', PartLower) > 0) or (Pos('orientation', PartLower) > 0) or
        (Pos('block-size', PartLower) > 0);
    end;
  if not FindQueryContainer(AElement, ASheets, AMediaContext, QName, AIncludeSelf,
    NeedsWidth, NeedsHeight, CStyle, CW, CH, CType, AStyleProvider) then
    Exit(False);
  Ctx := AMediaContext;
  Ctx.Width := CW;
  Ctx.Height := CH;
  if CW >= CH then
    Ctx.Orientation := 'landscape'
  else
    Ctx.Orientation := 'portrait';
  for AI := 0 to High(Alts) do
  begin
    AltOk := True;
    AndParts := SplitTopLevel(Trim(Alts[AI]), 'and');
    for PI2 := 0 to High(AndParts) do
    begin
      Part := Trim(AndParts[PI2]);
      PartLower := AsciiLower(Part);
      if Part = '' then
      begin
        AltOk := False;
        Break;
      end;
      if (Copy(PartLower, 1, 7) = '(style(') or (Copy(PartLower, 1, 6) = 'style(') then
      begin
        // style query (with or without outer parens): declarations
        // inside style(...) against container's computed custom
        // properties (staged: exact trimmed value match)
        var StyleOpen := Pos('style(', PartLower);
        Inner := Trim(Copy(Part, StyleOpen + 6, MaxInt));
        // strip the closing paren of style( and of the outer feature paren
        while (Length(Inner) > 0) and (Inner[Length(Inner)] = ')') do
          Inner := Trim(Copy(Inner, 1, Length(Inner) - 1));
        Decls := TGpCss.ParseDeclarations(Inner);
        for DI := 0 to High(Decls) do
        begin
          DeclName := Decls[DI].Name;
          DeclValue := Trim(Decls[DI].Value);
          Actual := Trim(CStyle.GetPropertyValue(DeclName));
          if DeclValue = '' then
          begin
            if Actual = '' then
              AltOk := False;
          end
          else if Actual <> DeclValue then
            AltOk := False;
        end;
        if Length(Decls) = 0 then
          AltOk := False;
      end
      else
      begin
        PartLower := StringReplace(PartLower, 'inline-size', 'width', [rfReplaceAll]);
        PartLower := StringReplace(PartLower, 'block-size', 'height', [rfReplaceAll]);
        if not TGpCss.MediaMatches(PartLower, Ctx) then
          AltOk := False;
      end;
      if not AltOk then
        Break;
    end;
    if AltOk and (Length(AndParts) > 0) then
      Exit(True);
  end;
end;

class function TGpCss.ContainerMatches(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const APrelude: string; const AIncludeSelf: Boolean): Boolean;
begin
  Result := EvalContainerPrelude(AElement, ASheets, AMediaContext, APrelude, AIncludeSelf, nil);
end;

class function TGpCss.ContainerSizeFor(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; out AWidth, AHeight: Double; const AIncludeSelf: Boolean;
  const AStyleProvider: TGpQueryStyleProvider): Boolean;
var
  CStyle: TGpCssComputedStyle;
  CType: string;
  Unused, BlockSize: Double;
begin
  Result := FindQueryContainer(AElement, ASheets, AMediaContext, '', AIncludeSelf, True, False,
    CStyle, AWidth, AHeight, CType, AStyleProvider);
  if not Result then
    AWidth := AMediaContext.Width;
  if CType <> 'size' then
  begin
    if FindQueryContainer(AElement, ASheets, AMediaContext, '', AIncludeSelf, False, True,
      CStyle, Unused, BlockSize, CType, AStyleProvider) then
      AHeight := BlockSize
    else
      AHeight := AMediaContext.Height;
  end;
end;

class function TGpCss.GetComputedStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>; const AMediaContext: TGpMediaContext): TGpCssComputedStyle;
begin
  Result := GetComputedStyleCtxPseudo(AElement, ASheets, AMediaContext, '');
end;

class function TGpCss.GetComputedStyleCtxPseudo(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const APseudo: string; const AStyleProvider: TGpQueryStyleProvider): TGpCssComputedStyle;
begin
  Result := GetComputedStyleCtxPseudoMode(AElement, ASheets, AMediaContext, APseudo, False, AStyleProvider);
end;

class function TGpCss.GetStartingStyleCtx(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const AStyleProvider: TGpQueryStyleProvider): TGpCssComputedStyle;
begin
  Result := GetComputedStyleCtxPseudoMode(AElement, ASheets, AMediaContext, '', True, AStyleProvider);
end;

class function TGpCss.GetComputedStyleCtxPseudoMode(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const APseudo: string; const AStartingOnly: Boolean;
  const AStyleProvider: TGpQueryStyleProvider): TGpCssComputedStyle;
var
  Cands: TArray<TGpCssCandidate>;
  CandCount: Integer;
  Order: Integer;
  InlineStyle: string;
  InlineDecls: TGpCssDeclarationList;
  StyleRule: TGpCssStyleRule;
  Flat: TArray<TGpCssFlatRule>;
  RuleIndices: TArray<Integer>;
  RuleCount, PreviousRule: Integer;
  UsePrepared: Boolean;
  Sel: TGpCssComplexSelector;
  Spec: TGpCssSpecificity;
  Decl: TGpCssDeclaration;
  I, J: Integer;
  LayerNames: TArray<string>;
  // sorted result accumulation
  ResultItems: TGpCssDeclarationList;
  Key: string;
  PseudoName: string;
  DocumentScope: TGpElement;

  procedure AddCandidateOne(const AProp, AValue: string; const AImportant, AInline: Boolean; const ASpec: TGpCssSpecificity; const AOrder: Integer;
    const ALayered: Boolean; const ALayerPath: string; const AOrigin: TGpCssOrigin; const AProximity: Integer);
  begin
    SetLength(Cands, CandCount + 1);
    Cands[CandCount].PropKey := PropKey(AProp);
    Cands[CandCount].PropName := AProp;
    Cands[CandCount].Value := AValue;
    Cands[CandCount].Important := AImportant;
    Cands[CandCount].IsInline := AInline;
    Cands[CandCount].Origin := AOrigin;
    Cands[CandCount].Specificity := ASpec;
    Cands[CandCount].Order := AOrder;
    Cands[CandCount].Layered := ALayered;
    Cands[CandCount].LayerPath := ALayerPath;
    Cands[CandCount].Proximity := AProximity;
    Inc(CandCount);
  end;

  // `all` shorthand (32.c): a cascade-keyword value expands to one
  // candidate per supported property (direction/unicode-bidi and custom
  // properties excluded by AllShorthandPropertyNames); any other value
  // (incl. var()) makes the declaration invalid here — dropped.
  procedure AddCandidate(const AProp, AValue: string; const AImportant, AInline: Boolean; const ASpec: TGpCssSpecificity; const AOrder: Integer;
    const ALayered: Boolean; const ALayerPath: string; const AOrigin: TGpCssOrigin; const AProximity: Integer);
  var
    Kw: string;
    AllProps: TArray<string>;
    PI: Integer;
  begin
    if PropKey(AProp) = 'all' then
    begin
      Kw := AsciiLower(Trim(AValue));
      if (Kw <> 'initial') and (Kw <> 'inherit') and (Kw <> 'unset') and
        (Kw <> 'revert') and (Kw <> 'revert-layer') then
        Exit;
      AllProps := AllShorthandPropertyNames;
      for PI := 0 to High(AllProps) do
        AddCandidateOne(AllProps[PI], AValue, AImportant, AInline, ASpec, AOrder, ALayered, ALayerPath, AOrigin, AProximity);
      Exit;
    end;
    // Grammar validation (33.b): invalid values for known properties
    // are dropped here (var()/calc()/env() values pass through to
    // computed-value handling in Gp.Style)
    if not IsCustomProperty(AProp) then
    begin
      var VInfo: TGpCssPropertyInfo;
      if FindProperty(PropKey(AProp), VInfo) and (VInfo.Kind <> gpCssPropAny) and (VInfo.Kind <> gpCssPropString) then
      begin
        var VLower := AsciiLower(AValue);
        if (Pos('var(', VLower) = 0) and (Pos('calc(', VLower) = 0) and
          (Pos('min(', VLower) = 0) and (Pos('max(', VLower) = 0) and
          (Pos('clamp(', VLower) = 0) and (Pos('env(', VLower) = 0) then
          if not ValidatePropertyValue(VInfo, AValue) then
            Exit;
      end;
    end;
    AddCandidateOne(AProp, AValue, AImportant, AInline, ASpec, AOrder, ALayered, ALayerPath, AOrigin, AProximity);
    // Staged shorthand expansion (32.a): longhands cascade at the same
    // priority/order so origin/specificity/order apply per longhand
    // (the shorthand candidate itself is kept for staged reads).
    if not IsCustomProperty(AProp) then
    begin
      var ExpNames, ExpValues: TArray<string>;
      if ExpandStagedShorthand(PropKey(AProp), AValue, ExpNames, ExpValues) then
        for PI := 0 to High(ExpNames) do
          AddCandidateOne(ExpNames[PI], ExpValues[PI], AImportant, AInline, ASpec, AOrder, ALayered, ALayerPath, AOrigin, AProximity);
    end;
  end;

begin
  PseudoName := NormalizePseudoElementName(APseudo);
  Cands := nil;
  CandCount := 0;
  Order := 0;
  // For document stylesheets :scope defaults to the document element.
  DocumentScope := AElement;
  var CascadeDoc := RootDocumentOf(AElement);
  if (CascadeDoc <> nil) and (CascadeDoc.DocumentElement <> nil) then
    DocumentScope := CascadeDoc.DocumentElement;

  UsePrepared := (GPreparedCascade <> nil) and GPreparedCascade.AppliesTo(ASheets, AMediaContext);
  if UsePrepared then
  begin
    Flat := GPreparedCascade.Rules;
    LayerNames := GPreparedCascade.LayerNames;
    RuleIndices := GPreparedCascade.CandidateRules(AElement);
    RuleCount := Length(RuleIndices);
  end
  else
  begin
    FlattenCascade(ASheets, AMediaContext, Flat, LayerNames);
    RuleCount := Length(Flat);
  end;
  PreviousRule := -1;
  for var RulePosition := 0 to RuleCount - 1 do
  begin
    I := RulePosition;
    if UsePrepared then
      I := RuleIndices[RulePosition];
    if I = PreviousRule then
      Continue;
    PreviousRule := I;
    if Flat[I].IsStarting <> AStartingOnly then
      Continue;
    StyleRule := Flat[I].Rule;
    var FlatSelectors := FlatRuleSelectors(Flat[I]);
    if Length(FlatSelectors) = 0 then
      Continue;
    var FlatDecls: TGpCssDeclarationList;
    if StyleRule = nil then
      FlatDecls := Flat[I].Decls
    else
      FlatDecls := StyleRule.Declarations;
    // @scope (32.d): out-of-scope rules never apply; in-scope rules
    // carry their proximity and use the scoping root as :scope
    var RuleScopeRoot: TGpElement := nil;
    var RuleProximity: Integer := High(Integer);
    if Length(Flat[I].ScopeContexts) > 0 then
    begin
      if not ElementInScope(AElement, Flat[I].ScopeContexts, RuleScopeRoot, RuleProximity) then
        Continue;
    end;
    var CascadeScope := DocumentScope;
    if RuleScopeRoot <> nil then
      CascadeScope := RuleScopeRoot;
    // find specificity of matching selector in list
    for J := 0 to High(FlatSelectors) do
    begin
      Sel := FlatSelectors[J];
      // Pseudo-element filter (31.b): element style (PseudoName='') takes
      // no generated-pseudo rules; a pseudo style takes only its own, with
      // the pseudo-element in the final compound. ::slotted rules style
      // the element itself and are unaffected.
      var SelPseudo: string;
      var HasPseudo := SelectorPseudoElement(Sel, SelPseudo);
      if (HasPseudo and ((SelPseudo = '@bad') or (SelPseudo <> PseudoName))) or
        ((not HasPseudo) and (PseudoName <> '')) then
        Continue;
      if TGpCss.MatchesComplexScope(AElement, Sel, CascadeScope) then
      begin
        var ContainerOk := True;
        for var Prelude in Flat[I].ContainerPreludes do
          if not EvalContainerPrelude(AElement, ASheets, AMediaContext, Prelude, PseudoName <> '', AStyleProvider) then
          begin
            ContainerOk := False;
            Break;
          end;
        if not ContainerOk then
          Break;
        Spec := TGpCss.SpecificityOf(Sel);
        for var D := 0 to High(FlatDecls) do
        begin
          Decl := FlatDecls[D];
          AddCandidate(Decl.Name, Decl.Value, Decl.Important, False, Spec, Order, Flat[I].Layered, Flat[I].LayerPath, Flat[I].Origin, RuleProximity);
          Inc(Order);
        end;
        Break; // one match per rule; source order preserved
      end;
    end;
  end;
  // inline style attribute (never applies to a pseudo-element, 31.b)
  InlineStyle := '';
  if (PseudoName = '') and (AElement <> nil) then
    if AElement.GetAttribute('style', InlineStyle) then
    begin
      InlineDecls := TGpCss.ParseDeclarations(InlineStyle);
      for I := 0 to High(InlineDecls) do
      begin
        AddCandidate(InlineDecls[I].Name, InlineDecls[I].Value, InlineDecls[I].Important, True, TGpCssSpecificity.Create(1, 0, 0), Order, False, '', gpCssOriginAuthor, High(Integer));
        Inc(Order);
      end;
    end;

  // stable insertion sort ascending
  for I := 1 to CandCount - 1 do
  begin
    var Tmp := Cands[I];
    J := I - 1;
    while (J >= 0) and (CompareCandidate(Cands[J], Tmp, LayerNames) > 0) do
    begin
      Cands[J + 1] := Cands[J];
      Dec(J);
    end;
    Cands[J + 1] := Tmp;
  end;

  // highest-priority per property key; `revert-layer` rolls back the
  // current layer, `revert` (32.b) rolls back the winner's whole origin
  var Keys: TArray<string> := nil;
  for I := 0 to CandCount - 1 do
    if not ContainsStr(Keys, Cands[I].PropKey) then
    begin
      SetLength(Keys, Length(Keys) + 1);
      Keys[High(Keys)] := Cands[I].PropKey;
    end;
  ResultItems := nil;
  for var KI := 0 to High(Keys) do
  begin
    Key := Keys[KI];
    var Excl: TArray<TGpCssCandidate> := nil;
    var ExclOrigins: TArray<TGpCssOrigin> := nil;
    while True do
    begin
      J := -1;
      for I := CandCount - 1 downto 0 do
        if (Cands[I].PropKey = Key) and not LayerExcluded(Excl, Cands[I]) and
          not OriginExcluded(ExclOrigins, Cands[I].Origin) then
        begin
          J := I;
          Break;
        end;
      if J < 0 then
        Break; // no remaining candidate: property undeclared
      if IsRevertLayer(Cands[J].Value) then
      begin
        // `revert-layer`: remove current layer's declarations for this property
        SetLength(Excl, Length(Excl) + 1);
        Excl[High(Excl)] := Cands[J];
        Continue;
      end;
      if IsRevertKeyword(Cands[J].Value) then
      begin
        // `revert` (32.b): roll back to the previous origin — exclude
        // every candidate from the winner's origin (inline counts as
        // author) and re-pick; no lower-origin declaration means the
        // property is undeclared here (inherit/initial in Gp.Style).
        var RO: TGpCssOrigin := Cands[J].Origin;
        var Seen := False;
        for var OI := 0 to High(ExclOrigins) do
          if ExclOrigins[OI] = RO then
            Seen := True;
        if not Seen then
        begin
          SetLength(ExclOrigins, Length(ExclOrigins) + 1);
          ExclOrigins[High(ExclOrigins)] := RO;
        end;
        Continue;
      end;
      SetLength(ResultItems, Length(ResultItems) + 1);
      ResultItems[High(ResultItems)].Name := Cands[J].PropName;
      ResultItems[High(ResultItems)].Value := Cands[J].Value;
      ResultItems[High(ResultItems)].Important := Cands[J].Important;
      Break;
    end;
  end;

  Result := TGpCssComputedStyle.Create(ResultItems);
end;

// ---------- `@supports` ----------

function SplitTopLevel(const S: string; const Keyword: string): TArray<string>;
var
  Depth: Integer;
  I, N, KLen: Integer;
  Lower: string;
  Cur: string;
  InStr: Char;
begin
  Result := nil;
  Depth := 0;
  Cur := '';
  Lower := AsciiLower(S);
  KLen := Length(Keyword);
  N := Length(S);
  I := 1;
  InStr := #0;
  while I <= N do
  begin
    var Ch := S[I];
    if InStr <> #0 then
    begin
      Cur := Cur + Ch;
      if Ch = InStr then
        InStr := #0;
      Inc(I);
      Continue;
    end;
    if (Ch = '"') or (Ch = '''') then
    begin
      InStr := Ch;
      Cur := Cur + Ch;
      Inc(I);
      Continue;
    end;
    if (Ch = '(') or (Ch = '[') then
      Inc(Depth)
    else if (Ch = ')') or (Ch = ']') then
      Dec(Depth);
    if (Depth = 0) and (I + KLen - 1 <= N) and (Copy(Lower, I, KLen) = Keyword) then
    begin
      var BeforeOk := (I = 1) or not (IsNameChar(S[I - 1]));
      var AfterOk := (I + KLen > N) or not (IsNameChar(S[I + KLen]));
      if BeforeOk and AfterOk then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
        Cur := '';
        Inc(I, KLen);
        Continue;
      end;
    end;
    Cur := Cur + Ch;
    Inc(I);
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := Cur;
end;

function FindMatchingParen(const S: string; Open: Integer): Integer;
var
  Depth, I: Integer;
  InStr: Char;
begin
  Depth := 0;
  I := Open;
  InStr := #0;
  while I <= Length(S) do
  begin
    var Ch := S[I];
    if InStr <> #0 then
    begin
      if Ch = InStr then
        InStr := #0;
      Inc(I);
      Continue;
    end;
    if (Ch = '"') or (Ch = '''') then
      InStr := Ch
    else if Ch = '(' then
      Inc(Depth)
    else if Ch = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
    Inc(I);
  end;
  Result := 0;
end;

function IsSupportedPropertyName(const AName: string): Boolean;
var
  Info: TGpCssPropertyInfo;
  Key: string;
begin
  Key := Trim(AName);
  if (Length(Key) > 2) and (Key[1] = '-') and (Key[2] = '-') then
    Exit(True);
  Result := TGpCss.FindProperty(Key, Info);
end;

function ValueHasVarRef(const AValue: string): Boolean;
begin
  Result := Pos('var(', AsciiLower(AValue)) > 0;
end;

var
  GAllShorthandNamesCache: TArray<string> = nil;

// Properties the `all` shorthand sets (32.c/33.c): the registry minus
// direction/unicode-bidi (spec-excluded) and `all` itself. Custom
// properties are never set by `all`.
function AllShorthandPropertyNames: TArray<string>;
var
  Reg: TGpCssPropertyInfoList;
  I, N: Integer;
  Name: string;
begin
  if GAllShorthandNamesCache <> nil then
    Exit(GAllShorthandNamesCache);
  Reg := TGpCss.PropertyRegistry;
  N := 0;
  for I := 0 to High(Reg) do
  begin
    Name := Reg[I].Name;
    if (Name = 'direction') or (Name = 'unicode-bidi') or (Name = 'all') then
      Continue;
    Inc(N);
  end;
  SetLength(Result, N);
  N := 0;
  for I := 0 to High(Reg) do
  begin
    Name := Reg[I].Name;
    if (Name = 'direction') or (Name = 'unicode-bidi') or (Name = 'all') then
      Continue;
    Result[N] := Name;
    Inc(N);
  end;
  GAllShorthandNamesCache := Result;
end;

// ---------- property registry (33.c) ----------

var
  GPropertyRegistryCache: TGpCssPropertyInfoList = nil;
  // lowercased name -> registry index; built lazily with the registry so
  // FindProperty is O(1) instead of a linear scan on every call.
  GPropertyIndex: TDictionary<string, Integer> = nil;

class function TGpCss.PropertyRegistry: TGpCssPropertyInfoList;
var
  I: Integer;
  procedure Add(const AName, AInitial: string; const AKind: TGpCssPropertyKind;
    const AInherited, AAnimatable, ALayout, AStaged: Boolean; const AKeywords: string = '');
  var
    Info: TGpCssPropertyInfo;
  begin
    Info := Default(TGpCssPropertyInfo);
    Info.Name := AName;
    Info.Kind := AKind;
    Info.IsInherited := AInherited;
    Info.Initial := AInitial;
    Info.Animatable := AAnimatable;
    Info.LayoutImplemented := ALayout;
    Info.Staged := AStaged;
    if AKeywords <> '' then
      Info.Keywords := SplitTopLevelChar(AKeywords, ',')
    else
      Info.Keywords := nil;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Info;
  end;

const
  BorderStyleKw = 'none,hidden,dotted,dashed,solid,double,groove,ridge,inset,outset';
  OverflowKw = 'visible,hidden,scroll,auto,clip';
  AlignKw = 'normal,stretch,baseline,first baseline,last baseline,center,start,end,flex-start,flex-end,space-between,space-around,space-evenly,self-start,self-end';
  BoxKw = 'border-box,padding-box,content-box';

begin
  if GPropertyRegistryCache <> nil then
    Exit(GPropertyRegistryCache);
  Result := nil;
  // inherited subset (order matches the pre-registry Gp.Style staged list)
  Add('color', 'canvastext', gpCssPropColor, True, True, False, True);
  Add('font-family', 'sans-serif', gpCssPropString, True, False, False, True);
  Add('font-size', 'medium', gpCssPropLengthPct, True, True, True, True, 'xx-small,x-small,small,medium,large,x-large,xx-large,xxx-large,smaller,larger');
  Add('font-weight', 'normal', gpCssPropKeyword, True, True, False, True, 'normal,bold,bolder,lighter');
  Add('font-style', 'normal', gpCssPropKeyword, True, False, False, True, 'normal,italic,oblique');
  Add('font-variant', 'normal', gpCssPropAny, True, False, False, True);
  Add('line-height', 'normal', gpCssPropLengthPct, True, True, False, True, 'normal');
  Add('letter-spacing', 'normal', gpCssPropLengthPct, True, True, False, True, 'normal');
  Add('word-spacing', 'normal', gpCssPropLengthPct, True, True, False, True, 'normal');
  Add('text-align', 'start', gpCssPropKeyword, True, False, False, True, 'left,right,center,justify,start,end,match-parent');
  Add('text-indent', '0', gpCssPropLengthPct, True, True, False, True);
  Add('text-transform', 'none', gpCssPropKeyword, True, False, False, True, 'none,capitalize,uppercase,lowercase,full-width');
  Add('white-space', 'normal', gpCssPropKeyword, True, False, True, True, 'normal,pre,nowrap,pre-wrap,pre-line,break-spaces');
  Add('word-break', 'normal', gpCssPropKeyword, True, False, False, True, 'normal,break-all,keep-all,break-word');
  Add('overflow-wrap', 'normal', gpCssPropKeyword, True, False, False, True, 'normal,break-word,anywhere');
  Add('direction', 'ltr', gpCssPropKeyword, True, False, False, True, 'ltr,rtl');
  Add('writing-mode', 'horizontal-tb', gpCssPropKeyword, True, False, False, True, 'horizontal-tb,vertical-rl,vertical-lr,sideways-rl,sideways-lr');
  Add('list-style-type', 'disc', gpCssPropAny, True, False, False, True);
  Add('list-style-position', 'outside', gpCssPropKeyword, True, False, False, True, 'inside,outside');
  Add('list-style-image', 'none', gpCssPropString, True, False, False, True);
  Add('visibility', 'visible', gpCssPropKeyword, True, True, False, True, 'visible,hidden,collapse');
  Add('cursor', 'auto', gpCssPropAny, True, True, False, True);
  Add('border-collapse', 'separate', gpCssPropKeyword, True, False, False, True, 'separate,collapse');
  Add('caption-side', 'top', gpCssPropKeyword, True, False, False, True, 'top,bottom,left,right');
  Add('empty-cells', 'show', gpCssPropKeyword, True, False, False, True, 'show,hide');
  // non-inherited subset (same order as the pre-registry staged list)
  Add('display', 'inline', gpCssPropKeyword, False, False, True, True,
    'inline,block,inline-block,none,flex,grid,inline-flex,inline-grid,table,inline-table,table-row,table-cell,table-caption,table-column,table-column-group,table-row-group,table-header-group,table-footer-group,list-item,contents,flow-root,run-in,ruby,ruby-base,ruby-text,math');
  Add('position', 'static', gpCssPropKeyword, False, False, True, True, 'static,relative,absolute,fixed,sticky');
  Add('top', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('right', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('bottom', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('left', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('float', 'none', gpCssPropKeyword, False, False, False, True, 'none,left,right,inline-start,inline-end');
  Add('clear', 'none', gpCssPropKeyword, False, False, False, True, 'none,left,right,both,inline-start,inline-end');
  Add('width', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto,min-content,max-content,fit-content');
  Add('height', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('min-width', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('max-width', 'none', gpCssPropLengthPctAuto, False, True, True, True, 'none,auto');
  Add('min-height', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('max-height', 'none', gpCssPropLengthPctAuto, False, True, True, True, 'none,auto');
  Add('margin-top', '0', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('margin-right', '0', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('margin-bottom', '0', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('margin-left', '0', gpCssPropLengthPctAuto, False, True, True, True, 'auto');
  Add('margin', '0', gpCssPropAny, False, True, True, True);
  Add('padding-top', '0', gpCssPropLengthPct, False, True, True, True);
  Add('padding-right', '0', gpCssPropLengthPct, False, True, True, True);
  Add('padding-bottom', '0', gpCssPropLengthPct, False, True, True, True);
  Add('padding-left', '0', gpCssPropLengthPct, False, True, True, True);
  Add('padding', '0', gpCssPropAny, False, True, True, True);
  Add('border-top-width', 'medium', gpCssPropLength, False, True, True, True, 'thin,medium,thick');
  Add('border-right-width', 'medium', gpCssPropLength, False, True, True, True, 'thin,medium,thick');
  Add('border-bottom-width', 'medium', gpCssPropLength, False, True, True, True, 'thin,medium,thick');
  Add('border-left-width', 'medium', gpCssPropLength, False, True, True, True, 'thin,medium,thick');
  Add('border-width', 'medium', gpCssPropAny, False, True, True, True);
  Add('border-top-style', 'none', gpCssPropKeyword, False, False, True, True, BorderStyleKw);
  Add('border-right-style', 'none', gpCssPropKeyword, False, False, True, True, BorderStyleKw);
  Add('border-bottom-style', 'none', gpCssPropKeyword, False, False, True, True, BorderStyleKw);
  Add('border-left-style', 'none', gpCssPropKeyword, False, False, True, True, BorderStyleKw);
  Add('border-style', 'none', gpCssPropAny, False, False, True, True);
  Add('border-top-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('border-right-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('border-bottom-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('border-left-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('border-color', 'currentcolor', gpCssPropAny, False, True, False, True);
  Add('background-color', 'transparent', gpCssPropColor, False, True, False, True);
  Add('background-image', 'none', gpCssPropString, False, True, False, True);
  Add('background-position', '0% 0%', gpCssPropAny, False, True, False, True);
  Add('background-repeat', 'repeat', gpCssPropKeyword, False, False, False, True, 'repeat,repeat-x,repeat-y,no-repeat,space,round');
  Add('background-size', 'auto', gpCssPropAny, False, True, False, True);
  Add('opacity', '1', gpCssPropNumber, False, True, False, True);
  Add('z-index', 'auto', gpCssPropInteger, False, True, False, True, 'auto');
  Add('overflow', 'visible', gpCssPropAny, False, False, True, True);
  Add('overflow-x', 'visible', gpCssPropKeyword, False, False, True, True, OverflowKw);
  Add('overflow-y', 'visible', gpCssPropKeyword, False, False, True, True, OverflowKw);
  Add('vertical-align', 'baseline', gpCssPropLengthPct, False, True, False, True, 'baseline,sub,super,text-top,text-bottom,middle,top,bottom');
  Add('text-decoration-line', 'none', gpCssPropKeyword, False, False, False, True, 'none,underline,overline,line-through,blink');
  Add('text-decoration-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('text-decoration-style', 'solid', gpCssPropKeyword, False, False, False, True, 'solid,double,dotted,dashed,wavy');
  Add('box-sizing', 'content-box', gpCssPropKeyword, False, False, True, True, 'content-box,border-box');
  Add('clip-path', 'none', gpCssPropSvg, False, True, False, True, 'none');
  Add('transform', 'none', gpCssPropAny, False, True, False, True);
  Add('pointer-events', 'auto', gpCssPropKeyword, True, False, False, True,
    'auto,none,visiblepainted,visiblefill,visiblestroke,visible,fill,stroke,painted,all,bounding-box');
  Add('user-select', 'auto', gpCssPropKeyword, False, False, False, True, 'auto,none,text,contain,all');
  Add('content', 'normal', gpCssPropAny, False, False, False, True);
  // 33.a additions: longhands emitted by Gp.Style (Staged) […]
  Add('background-attachment', 'scroll', gpCssPropKeyword, False, False, False, True, 'scroll,fixed,local');
  Add('background-origin', 'padding-box', gpCssPropKeyword, False, False, False, True, BoxKw);
  Add('background-clip', 'border-box', gpCssPropKeyword, False, False, False, True, BoxKw + ',text');
  Add('font-stretch', 'normal', gpCssPropAny, True, False, False, True);
  Add('font-variant-caps', 'normal', gpCssPropKeyword, True, False, False, True, 'normal,small-caps,all-small-caps,petite-caps,all-petite-caps,unicase,titling-caps');
  Add('border-top-left-radius', '0', gpCssPropLengthPct, False, True, False, True);
  Add('border-top-right-radius', '0', gpCssPropLengthPct, False, True, False, True);
  Add('border-bottom-right-radius', '0', gpCssPropLengthPct, False, True, False, True);
  Add('border-bottom-left-radius', '0', gpCssPropLengthPct, False, True, False, True);
  Add('outline-width', 'medium', gpCssPropLength, False, True, False, True, 'thin,medium,thick');
  Add('outline-style', 'none', gpCssPropKeyword, False, False, False, True, BorderStyleKw);
  Add('outline-color', 'invert', gpCssPropColor, False, True, False, True, 'invert,auto');
  Add('outline-offset', '0', gpCssPropLength, False, True, False, True);
  Add('flex-grow', '0', gpCssPropNumber, False, True, True, True);
  Add('flex-shrink', '1', gpCssPropNumber, False, True, True, True);
  Add('flex-basis', 'auto', gpCssPropLengthPctAuto, False, True, True, True, 'auto,content,min-content,max-content,fit-content');
  Add('flex-direction', 'row', gpCssPropKeyword, False, False, True, True, 'row,row-reverse,column,column-reverse');
  Add('flex-wrap', 'nowrap', gpCssPropKeyword, False, False, True, True, 'nowrap,wrap,wrap-reverse');
  Add('row-gap', 'normal', gpCssPropLengthPct, False, True, True, True, 'normal');
  Add('column-gap', 'normal', gpCssPropLengthPct, False, True, True, True, 'normal');
  Add('align-content', 'normal', gpCssPropKeyword, False, False, True, True, AlignKw);
  Add('justify-content', 'normal', gpCssPropKeyword, False, False, True, True, AlignKw);
  Add('align-items', 'normal', gpCssPropKeyword, False, False, True, True, AlignKw);
  Add('justify-items', 'normal', gpCssPropKeyword, False, False, True, True, AlignKw);
  Add('align-self', 'auto', gpCssPropKeyword, False, False, True, True, AlignKw + ',auto');
  Add('justify-self', 'auto', gpCssPropKeyword, False, False, True, True, AlignKw + ',auto');
  Add('text-decoration-thickness', 'auto', gpCssPropLengthPct, False, True, False, True, 'auto,from-font');
  Add('transition-property', 'all', gpCssPropAny, False, False, False, True);
  Add('transition-duration', '0s', gpCssPropTime, False, True, False, True);
  Add('transition-timing-function', 'ease', gpCssPropAny, False, True, False, True);
  Add('transition-delay', '0s', gpCssPropTime, False, False, False, True);
  Add('animation-name', 'none', gpCssPropString, False, False, False, True);
  Add('animation-duration', '0s', gpCssPropTime, False, True, False, True);
  Add('animation-timing-function', 'ease', gpCssPropAny, False, True, False, True);
  Add('animation-delay', '0s', gpCssPropTime, False, False, False, True);
  Add('animation-iteration-count', '1', gpCssPropNumber, False, False, False, True, 'infinite');
  Add('animation-direction', 'normal', gpCssPropKeyword, False, False, False, True, 'normal,reverse,alternate,alternate-reverse');
  Add('animation-fill-mode', 'none', gpCssPropKeyword, False, False, False, True, 'none,forwards,backwards,both');
  Add('animation-play-state', 'running', gpCssPropKeyword, False, False, False, True, 'running,paused');
  // shorthands (registry entries for validation/support; not emitted)
  Add('background', '', gpCssPropAny, False, True, False, False);
  Add('font', '', gpCssPropAny, False, True, False, False);
  Add('border-top', '', gpCssPropAny, False, True, False, False);
  Add('border-right', '', gpCssPropAny, False, True, False, False);
  Add('border-bottom', '', gpCssPropAny, False, True, False, False);
  Add('border-left', '', gpCssPropAny, False, True, False, False);
  Add('border-radius', '', gpCssPropAny, False, True, False, False);
  Add('inset', '', gpCssPropAny, False, True, False, False);
  Add('list-style', '', gpCssPropAny, False, False, False, False);
  Add('outline', '', gpCssPropAny, False, True, False, False);
  Add('flex', '', gpCssPropAny, False, True, False, False);
  Add('flex-flow', '', gpCssPropAny, False, False, False, False);
  Add('gap', '', gpCssPropAny, False, True, False, False);
  Add('place-content', '', gpCssPropAny, False, False, False, False);
  Add('place-items', '', gpCssPropAny, False, False, False, False);
  Add('place-self', '', gpCssPropAny, False, False, False, False);
  Add('text-decoration', '', gpCssPropAny, False, False, False, False);
  Add('transition', '', gpCssPropAny, False, True, False, False);
  Add('animation', '', gpCssPropAny, False, True, False, False);
  Add('border', '', gpCssPropAny, False, True, False, False);
  Add('all', '', gpCssPropAny, False, False, False, False);
  // registry-only extras (validation/support; not emitted by Gp.Style)
  Add('aspect-ratio', 'auto', gpCssPropAny, False, True, False, False);
  Add('object-fit', 'fill', gpCssPropKeyword, False, False, False, False, 'fill,contain,cover,none,scale-down');
  Add('object-position', '50% 50%', gpCssPropAny, False, True, False, False);
  Add('resize', 'none', gpCssPropKeyword, False, False, False, False, 'none,both,horizontal,vertical');
  Add('table-layout', 'auto', gpCssPropKeyword, False, False, False, False, 'auto,fixed');
  Add('border-spacing', '0', gpCssPropLength, True, True, False, True);
  Add('text-overflow', 'clip', gpCssPropKeyword, False, False, False, False, 'clip,ellipsis');
  Add('unicode-bidi', 'normal', gpCssPropKeyword, False, False, False, False, 'normal,embed,isolate,bidi-override,isolate-override,plaintext');
  Add('mix-blend-mode', 'normal', gpCssPropKeyword, False, False, False, False, 'normal,multiply,screen,overlay,darken,lighten,color-dodge,color-burn,hard-light,soft-light,difference,exclusion,hue,saturation,color,luminosity');
  Add('isolation', 'auto', gpCssPropKeyword, False, False, False, False, 'auto,isolate');
  Add('filter', 'none', gpCssPropSvg, False, True, False, False, 'none');
  Add('fill', 'black', gpCssPropSvg, True, True, False, False, 'none,context-fill,context-stroke');
  Add('stroke', 'none', gpCssPropSvg, True, True, False, False, 'none,context-fill,context-stroke');
  Add('fill-rule', 'nonzero', gpCssPropSvg, True, False, False, False, 'nonzero,evenodd');
  Add('clip-rule', 'nonzero', gpCssPropSvg, True, False, False, False, 'nonzero,evenodd');
  for var Name in ['fill-opacity', 'stroke-opacity', 'stop-opacity', 'flood-opacity'] do
    Add(Name, '1', gpCssPropSvg, (Name = 'fill-opacity') or (Name = 'stroke-opacity'), True, False, False);
  for var Name in ['stop-color', 'flood-color'] do
    Add(Name, 'black', gpCssPropSvg, False, True, False, False);
  Add('stroke-width', '1', gpCssPropSvg, True, True, True, False);
  Add('stroke-dashoffset', '0', gpCssPropSvg, True, True, False, False);
  Add('stroke-dasharray', 'none', gpCssPropSvg, True, True, False, False, 'none');
  Add('stroke-linecap', 'butt', gpCssPropSvg, True, False, False, False, 'butt,round,square');
  Add('stroke-linejoin', 'miter', gpCssPropSvg, True, False, False, False, 'miter,round,bevel,miter-clip,arcs');
  Add('stroke-miterlimit', '4', gpCssPropSvg, True, True, False, False);
  Add('vector-effect', 'none', gpCssPropSvg, False, False, False, False, 'none,non-scaling-stroke');
  for var Name in ['marker', 'marker-start', 'marker-mid', 'marker-end'] do
    Add(Name, 'none', gpCssPropSvg, True, False, False, False, 'none');
  Add('mask', 'none', gpCssPropSvg, False, False, False, False);
  Add('mask-image', 'none', gpCssPropSvg, False, False, False, False, 'none');
  Add('mask-type', 'luminance', gpCssPropSvg, False, False, False, False, 'alpha,luminance');
  Add('mask-mode', 'match-source', gpCssPropSvg, False, False, False, False, 'alpha,luminance,match-source');
  Add('color-interpolation', 'sRGB', gpCssPropSvg, True, False, False, False, 'auto,srgb,linearrgb');
  Add('color-interpolation-filters', 'linearRGB', gpCssPropSvg, True, False, False, False, 'auto,srgb,linearrgb');
  Add('box-shadow', 'none', gpCssPropAny, False, True, False, False);
  Add('transform-origin', '50% 50%', gpCssPropAny, False, True, False, False);
  Add('order', '0', gpCssPropInteger, False, True, True, True);
  Add('quotes', 'auto', gpCssPropAny, True, False, False, False);
  Add('counter-increment', 'none', gpCssPropAny, False, False, False, False);
  Add('counter-reset', 'none', gpCssPropAny, False, False, False, False);
  Add('counter-set', 'none', gpCssPropAny, False, False, False, False);
  Add('contain', 'none', gpCssPropAny, False, False, False, False);
  Add('will-change', 'auto', gpCssPropAny, False, False, False, False);
  Add('appearance', 'none', gpCssPropAny, False, False, False, False);
  Add('scroll-behavior', 'auto', gpCssPropKeyword, False, False, False, False, 'auto,smooth');
  Add('overscroll-behavior', 'auto', gpCssPropAny, False, False, False, False);
  Add('grid', '', gpCssPropAny, False, False, False, False);
  Add('grid-template-columns', 'none', gpCssPropAny, False, True, True, True);
  Add('grid-template-rows', 'none', gpCssPropAny, False, True, True, True);
  Add('grid-template-areas', 'none', gpCssPropAny, False, False, True, True);
  Add('grid-auto-columns', 'auto', gpCssPropAny, False, True, True, True);
  Add('grid-auto-rows', 'auto', gpCssPropAny, False, True, True, True);
  Add('grid-column', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-row', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-area', 'auto', gpCssPropAny, False, False, False, False);
  Add('grid-template', '', gpCssPropAny, False, False, False, False);
  Add('grid-row-start', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-row-end', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-column-start', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-column-end', 'auto', gpCssPropAny, False, False, True, True);
  Add('grid-auto-flow', 'row', gpCssPropKeyword, False, False, True, True, 'row,column,row dense,column dense,dense,dense row,dense column');
  // container queries (35.c)
  Add('container-type', 'normal', gpCssPropKeyword, False, False, False, True, 'normal,size,inline-size');
  Add('container-name', 'none', gpCssPropString, False, False, False, True);
  Add('container', '', gpCssPropAny, False, False, False, False);
  // anchor positioning (35.d, staged sibling anchors in Gp.Layout)
  Add('anchor-name', 'none', gpCssPropString, False, False, True, True);
  Add('position-anchor', 'auto', gpCssPropString, False, False, True, True);
  Add('anchor-scope', 'none', gpCssPropAny, False, False, False, True);
  // multi-column (35.e)
  Add('columns', '', gpCssPropAny, False, False, False, False);
  Add('column-count', 'auto', gpCssPropInteger, False, False, True, True, 'auto');
  Add('column-width', 'auto', gpCssPropLength, False, False, True, True, 'auto');
  Add('column-span', 'none', gpCssPropKeyword, False, False, False, True, 'none,all');
  Add('column-fill', 'balance', gpCssPropKeyword, False, False, True, True, 'auto,balance,balance-all');
  Add('break-before', 'auto', gpCssPropKeyword, False, False, True, True, 'auto,avoid,column,avoid-column');
  Add('break-after', 'auto', gpCssPropKeyword, False, False, True, True, 'auto,avoid,column,avoid-column');
  Add('break-inside', 'auto', gpCssPropKeyword, False, False, True, True, 'auto,avoid,avoid-column');
  Add('column-rule-width', 'medium', gpCssPropLength, False, True, False, True, 'thin,medium,thick');
  Add('column-rule-style', 'none', gpCssPropKeyword, False, False, False, True, BorderStyleKw);
  Add('column-rule-color', 'currentcolor', gpCssPropColor, False, True, False, True, 'currentcolor');
  Add('column-rule', '', gpCssPropAny, False, True, False, False);
  GPropertyRegistryCache := Result;
  GPropertyIndex := TDictionary<string, Integer>.Create(Length(Result));
  for I := 0 to High(Result) do
    if not GPropertyIndex.ContainsKey(Result[I].Name) then
      GPropertyIndex.Add(Result[I].Name, I);
end;

class function TGpCss.FindProperty(const AName: string; out AInfo: TGpCssPropertyInfo): Boolean;
var
  Reg: TGpCssPropertyInfoList;
  Idx: Integer;
  Key: string;
begin
  Result := False;
  AInfo := Default(TGpCssPropertyInfo);
  if (AName = '') or ((Length(AName) >= 2) and (AName[1] = '-') and (AName[2] = '-')) then
    Exit;
  Reg := PropertyRegistry; // also builds GPropertyIndex on first call
  if GPropertyIndex = nil then
    Exit; // defensive: index unavailable (registry changed concurrently)
  // Fast path: canonical (already trimmed/lowercase) names hit directly,
  // avoiding the Trim+Lower allocations of the general path.
  if GPropertyIndex.TryGetValue(AName, Idx) then
  begin
    AInfo := Reg[Idx];
    Exit(True);
  end;
  Key := AsciiLower(Trim(AName));
  if (Key = '') or ((Length(Key) >= 2) and (Key[1] = '-') and (Key[2] = '-')) then
    Exit;
  if GPropertyIndex.TryGetValue(Key, Idx) then
  begin
    AInfo := Reg[Idx];
    Exit(True);
  end;
end;

class function TGpCss.TryReadUrl(const AValue: string; out AUrl, ARemainder: string): Boolean;
begin
  Result := False;
  AUrl := '';
  ARemainder := '';
  var Source := Trim(Preprocess(AValue));
  if not SameText(Copy(Source, 1, 4), 'url(') then
    Exit;
  var Toks := Tokenize(Source);
  var Last := 0;
  if Toks[0].Kind = gpCssUrl then
  begin
    if (Toks[0].EndPos <= 4) or (Source[Toks[0].EndPos - 1] <> ')') then
      Exit;
    AUrl := Toks[0].Value;
  end
  else if Toks[0].Kind = gpCssFunction then
  begin
    var I := 1;
    while Toks[I].Kind = gpCssWhitespace do
      Inc(I);
    if Toks[I].Kind <> gpCssString then
      Exit;
    var Value := Toks[I].Value;
    Inc(I);
    while Toks[I].Kind = gpCssWhitespace do
      Inc(I);
    if Toks[I].Kind <> gpCssCloseParen then
      Exit;
    Last := I;
    AUrl := Value;
  end
  else
    Exit;
  ARemainder := Trim(Copy(Source, Toks[Last].EndPos, MaxInt));
  Result := True;
end;

function IsSvgColor(const S: string): Boolean;
begin
  var Color: TGpRgba;
  Result := SameText(S, 'currentcolor') or SameText(S, 'canvastext') or
    TGpColor.TryParseCssColorRgba(S, Color);
end;

function ValidateSvgProperty(const AName, AValue: string): Boolean;
begin
  var Url, Rest: string;
  if (AName = 'fill') or (AName = 'stroke') then
  begin
    if TGpCss.TryReadUrl(AValue, Url, Rest) then
      Exit((Rest = '') or SameText(Rest, 'none') or IsSvgColor(Rest));
    Exit(IsSvgColor(AValue));
  end;
  if (AName = 'stop-color') or (AName = 'flood-color') then
    Exit(IsSvgColor(AValue));
  if AName = 'mask' then
  begin
    var Names, Values: TArray<string>;
    Exit(ExpandStagedShorthand(AName, AValue, Names, Values) and
      TGpCss.SupportsPropertyValue('mask-image', Values[0]));
  end;
  if (AName = 'clip-path') or (AName = 'filter') or (AName = 'mask-image') or
    AName.StartsWith('marker') then
    Exit(TGpCss.TryReadUrl(AValue, Url, Rest) and (Rest = ''));
  if AName.EndsWith('-opacity') then
  begin
    var Tokens := TGpCss.Tokenize(AValue);
    Exit((Length(Tokens) = 2) and (Tokens[0].Kind in [gpCssNumber, gpCssPercentage]));
  end;
  if AName = 'stroke-miterlimit' then
  begin
    var Number: Double;
    Exit(TryParseDotFloat(AValue, Number) and (Number >= 1));
  end;
  if (AName = 'stroke-width') or (AName = 'stroke-dashoffset') or (AName = 'stroke-dasharray') then
  begin
    var Count := 0;
    var AfterComma := False;
    var Separated := True;
    for var Tok in TGpCss.Tokenize(AValue) do
      case Tok.Kind of
        gpCssWhitespace: Separated := True;
        gpCssEof: ;
        gpCssComma:
          begin
            if (AName <> 'stroke-dasharray') or (Count = 0) or AfterComma then
              Exit(False);
            AfterComma := True;
            Separated := True;
          end;
        gpCssNumber, gpCssPercentage, gpCssDimension:
          begin
            if not Separated or ((Tok.Kind = gpCssDimension) and not IsLengthToken(Tok.Repr + Tok.UnitName)) or
              ((Tok.Number < 0) and (AName <> 'stroke-dashoffset')) then
              Exit(False);
            Inc(Count);
            AfterComma := False;
            Separated := False;
          end;
      else
        Exit(False);
      end;
    Exit(not AfterComma and ((Count = 1) or ((Count > 1) and (AName = 'stroke-dasharray'))));
  end;
  Result := False;
end;

class function TGpCss.ValidatePropertyValue(const AInfo: TGpCssPropertyInfo; const AValue: string): Boolean;
var
  V, L: string;
  Tokens: TArray<string>;
  I: Integer;
  U: string;
  Num: Double;

  function InKeywords(const AToken: string): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := 0 to High(AInfo.Keywords) do
      if AInfo.Keywords[J] = AsciiLower(AToken) then
        Exit(True);
  end;

  function IsPercentageToken(const AToken: string): Boolean;
  begin
    Result := SplitNumberUnit(AToken, U) and (U = '%');
  end;

begin
  Result := False;
  V := Trim(AValue);
  L := AsciiLower(V);
  if V = '' then
    Exit;
  if IsCssWideKeywordText(V) then
    Exit(True);
  if (AInfo.Kind = gpCssPropAny) or (AInfo.Kind = gpCssPropString) then
    Exit(True);
  if InKeywords(V) then
    Exit(True);
  if AInfo.Kind = gpCssPropSvg then
    Exit(ValidateSvgProperty(AInfo.Name, V));
  Tokens := SplitValueTopLevelSpace(V);
  if Length(Tokens) = 0 then
    Exit;
  case AInfo.Kind of
    gpCssPropKeyword:
      begin
        if (AInfo.Name = 'display') and (Length(Tokens) > 1) and MatchStr('math', Tokens) then
          Exit((Length(Tokens) = 2) and
            (MatchStr(Tokens[0], ['inline', 'block']) or MatchStr(Tokens[1], ['inline', 'block'])));
        // font-weight also accepts a number in 1..1000
        if (AInfo.Name = 'font-weight') and (Length(Tokens) = 1) and
          TryParseDotFloat(Tokens[0], Num) and (Num >= 1) and (Num <= 1000) then
          Exit(True);
        for I := 0 to High(Tokens) do
          if not InKeywords(Tokens[I]) then
            Exit(False);
        Result := True;
      end;
    gpCssPropLength:
      begin
        if (AInfo.Name = 'border-spacing') and (Length(Tokens) > 2) then
          Exit(False);
        for I := 0 to High(Tokens) do
          if not IsLengthToken(Tokens[I]) or
            ((AInfo.Name = 'border-spacing') and Tokens[I].StartsWith('-')) then
            Exit(False);
        Result := True;
      end;
    gpCssPropLengthPct:
      begin
        // line-height also accepts a plain number
        if (AInfo.Name = 'line-height') and (Length(Tokens) = 1) and TryParseDotFloat(Tokens[0], Num) then
          Exit(True);
        for I := 0 to High(Tokens) do
          if not (IsLengthToken(Tokens[I]) or IsPercentageToken(Tokens[I])) then
            Exit(False);
        Result := True;
      end;
    gpCssPropLengthPctAuto:
      begin
        for I := 0 to High(Tokens) do
          if not (IsLengthToken(Tokens[I]) or IsPercentageToken(Tokens[I]) or InKeywords(Tokens[I])) then
            Exit(False);
        Result := True;
      end;
    gpCssPropNumber:
      begin
        for I := 0 to High(Tokens) do
        begin
          if InKeywords(Tokens[I]) then
            Continue;
          if (AInfo.Name = 'opacity') and IsPercentageToken(Tokens[I]) then
            Continue;
          if not TryParseDotFloat(Tokens[I], Num) then
            Exit(False);
        end;
        Result := True;
      end;
    gpCssPropInteger:
      begin
        for I := 0 to High(Tokens) do
        begin
          if InKeywords(Tokens[I]) then
            Continue;
          if not (TryParseDotFloat(Tokens[I], Num) and (Num = Round(Num)) and (Pos('.', Trim(Tokens[I])) = 0)) then
            Exit(False);
        end;
        Result := True;
      end;
    gpCssPropColor:
      // staged token check (same as @property syntax validation): hex
      // forms, rgb/hsl-family functions, or a bare ident keyword
      Result := IsColorToken(V);
    gpCssPropTime:
      begin
        for I := 0 to High(Tokens) do
        begin
          if InKeywords(Tokens[I]) then
            Continue;
          if not SplitNumberUnit(Tokens[I], U) then
            Exit(False);
          if not ((U = 's') or (U = 'ms') or ((U = '') and TryParseDotFloat(Tokens[I], Num) and (Num = 0))) then
            Exit(False);
        end;
        Result := True;
      end;
  else
    Result := True;
  end;
end;

class function TGpCss.IsSupportedProperty(const AName: string): Boolean;
begin
  Result := IsSupportedPropertyName(AName);
end;

function SupportsEval(const Cond: string; const ANamespaces: TArray<TGpCssNamespace>): Boolean;
var
  S, Inner, Prop, Value, FuncArg: string;
  Parts: TArray<string>;
  Lower: string;
  CloseP, ColonP, I: Integer;
begin
  S := Trim(Cond);
  if S = '' then
    Exit(False);
  Lower := AsciiLower(S);
  if (Copy(Lower, 1, 3) = 'not') and ((Length(S) = 3) or not IsNameChar(S[4])) then
    Exit(not SupportsEval(Trim(Copy(S, 4, MaxInt)), ANamespaces));
  Parts := SplitTopLevel(S, 'or');
  if Length(Parts) > 1 then
  begin
    for I := 0 to High(Parts) do
      if SupportsEval(Parts[I], ANamespaces) then
        Exit(True);
    Exit(False);
  end;
  Parts := SplitTopLevel(S, 'and');
  if Length(Parts) > 1 then
  begin
    for I := 0 to High(Parts) do
      if not SupportsEval(Parts[I], ANamespaces) then
        Exit(False);
    Exit(True);
  end;
  if Copy(Lower, 1, 9) = 'selector(' then
  begin
    CloseP := FindMatchingParen(S, 9);
    if CloseP = 0 then
      Exit(False);
    FuncArg := Trim(Copy(S, 10, CloseP - 10));
    Exit(Length(ParseSelectors(FuncArg, ANamespaces)) > 0);
  end;
  if S[1] = '(' then
  begin
    CloseP := FindMatchingParen(S, 1);
    if CloseP = 0 then
      Exit(False);
    Inner := Trim(Copy(S, 2, CloseP - 2));
    var InnerLower := AsciiLower(Inner);
    if (Copy(InnerLower, 1, 3) = 'not') and ((Length(Inner) = 3) or not IsNameChar(Inner[4])) then
      Exit(not SupportsEval(Trim(Copy(Inner, 4, MaxInt)), ANamespaces));
    if (Inner <> '') and ((Inner[1] = '(') or (Copy(InnerLower, 1, 9) = 'selector(')) then
      Exit(SupportsEval(Inner, ANamespaces)); // nested group
    ColonP := Pos(':', Inner);
    if ColonP > 0 then
    begin
      Prop := Trim(Copy(Inner, 1, ColonP - 1));
      Value := Trim(Copy(Inner, ColonP + 1, MaxInt));
      if Value = '' then
        Exit(False);
      // 34.a: validate the value against the registry grammar kind, so
      // `(width: banana)` does not report support. Custom properties
      // accept any non-empty value; var() values cannot be validated
      // until computed-value time (known property -> True, staged).
      if (Length(Prop) > 2) and (Prop[1] = '-') and (Prop[2] = '-') then
        Exit(True);
      var Info: TGpCssPropertyInfo;
      if not TGpCss.FindProperty(Prop, Info) then
        Exit(False);
      if ValueHasVarRef(Value) then
        Exit(True);
      Exit(TGpCss.ValidatePropertyValue(Info, Value));
    end;
    Exit(SupportsEval(Inner, ANamespaces));
  end;
  Result := False;
end;

class function TGpCss.Supports(const ACondition: string): Boolean;
begin
  Result := SupportsEval(Trim(ACondition), nil);
end;

class function TGpCss.SupportsPropertyValue(const AProperty, AValue: string): Boolean;
// CSS.supports(property, value): single-declaration test (34.a).
// Registry properties validate against their grammar kind; custom
// properties accept any non-empty value; anything else is unsupported.
var
  Info: TGpCssPropertyInfo;
  Prop: string;
begin
  Prop := Trim(AProperty);
  if Prop = '' then
    Exit(False);
  if (Length(Prop) > 2) and (Prop[1] = '-') and (Prop[2] = '-') then
    Exit(Trim(AValue) <> '');
  if not FindProperty(Prop, Info) then
    Exit(False);
  if ValueHasVarRef(AValue) then
    Exit(True);
  Result := ValidatePropertyValue(Info, AValue);
end;

// ---------- `@media` ----------

function ParseLengthPx(const S: string; out Val: Double): Boolean;
var
  NumStr, UnitName, T: string;
  N, I: Integer;
begin
  T := Trim(S);
  N := Length(T);
  NumStr := '';
  UnitName := '';
  I := 1;
  while (I <= N) and (((T[I] >= '0') and (T[I] <= '9')) or (T[I] = '.') or (T[I] = '+') or (T[I] = '-')) do
  begin
    NumStr := NumStr + T[I];
    Inc(I);
  end;
  UnitName := Trim(Copy(T, I, N - I + 1));
  if NumStr = '' then
    Exit(False);
  if not TryStrToFloat(NumStr, Val, GCssNumberFormat) then
    Exit(False);
  UnitName := AsciiLower(UnitName);
  if (UnitName = '') or (UnitName = 'px') then
    Exit(True);
  if UnitName = 'em' then
  begin
    Val := Val * 16;
    Exit(True);
  end;
  if UnitName = 'rem' then
  begin
    Val := Val * 16;
    Exit(True);
  end;
  // absolute units at CSS reference-pixel conversions (96px = 1in)
  if UnitName = 'in' then
  begin
    Val := Val * 96;
    Exit(True);
  end;
  if UnitName = 'cm' then
  begin
    Val := Val * 96 / 2.54;
    Exit(True);
  end;
  if UnitName = 'mm' then
  begin
    Val := Val * 96 / 25.4;
    Exit(True);
  end;
  if UnitName = 'pt' then
  begin
    Val := Val * 96 / 72;
    Exit(True);
  end;
  if UnitName = 'pc' then
  begin
    Val := Val * 16;
    Exit(True);
  end;
  if UnitName = 'q' then
  begin
    Val := Val * 96 / 101.6;
    Exit(True);
  end;
  Result := False;
end;

function MediaNumericValue(const AName: string; const Ctx: TGpMediaContext; out AValue: Double): Boolean;
begin
  AValue := 0;
  if AName = 'width' then
  begin
    AValue := Ctx.Width;
    Exit(True);
  end;
  if AName = 'height' then
  begin
    AValue := Ctx.Height;
    Exit(True);
  end;
  if AName = 'resolution' then
  begin
    AValue := Ctx.ResolutionDpi;
    Exit(Ctx.ResolutionDpi > 0);
  end;
  if AName = 'aspect-ratio' then
  begin
    if (Ctx.Width <= 0) or (Ctx.Height <= 0) then
      Exit(False);
    AValue := Ctx.Width / Ctx.Height;
    Exit(True);
  end;
  Result := False;
end;

function ParseResolutionDpi(const S: string; out AValue: Double): Boolean;
var
  T, U: string;
  I, N: Integer;
  Num: Double;
begin
  Result := False;
  T := Trim(S);
  if not SplitNumberUnit(T, U) then
    Exit;
  N := Length(T);
  I := 1;
  while (I <= N) and (((T[I] >= '0') and (T[I] <= '9')) or (T[I] = '.') or (T[I] = '+') or (T[I] = '-')) do
    Inc(I);
  if not TryParseDotFloat(Copy(T, 1, I - 1), Num) then
    Exit;
  if U = 'dpi' then
    AValue := Num
  else if U = 'dpcm' then
    AValue := Num * 2.54
  else if (U = 'dppx') or (U = 'x') then
    AValue := Num * 96
  else if (U = '') and (Num = 0) then
    AValue := 0
  else
    Exit;
  Result := True;
end;

function ParseMediaRatio(const S: string; out AValue: Double): Boolean;
var
  T: string;
  SlashP: Integer;
  Num, Den: Double;
begin
  Result := False;
  T := Trim(S);
  SlashP := Pos('/', T);
  if SlashP > 0 then
  begin
    if not TryParseDotFloat(Trim(Copy(T, 1, SlashP - 1)), Num) then
      Exit;
    if not TryParseDotFloat(Trim(Copy(T, SlashP + 1, MaxInt)), Den) then
      Exit;
    if (Num <= 0) or (Den <= 0) then
      Exit;
    AValue := Num / Den;
    Exit(True);
  end;
  if not TryParseDotFloat(T, Num) then
    Exit;
  if Num <= 0 then
    Exit;
  AValue := Num;
  Result := True;
end;

function MediaNumericParse(const AName, S: string; out AValue: Double): Boolean;
begin
  if AName = 'resolution' then
    Exit(ParseResolutionDpi(S, AValue));
  if AName = 'aspect-ratio' then
    Exit(ParseMediaRatio(S, AValue));
  Result := ParseLengthPx(S, AValue);
end;

function MediaCompare(const ALeft: Double; const AOp: string; const ARight: Double): Boolean;
var
  Diff: Double;
begin
  Diff := ALeft - ARight;
  if AOp = '<' then
    Result := Diff < -1e-9
  else if AOp = '<=' then
    Result := Diff <= 1e-9
  else if AOp = '>' then
    Result := Diff > 1e-9
  else if AOp = '>=' then
    Result := Diff >= -1e-9
  else if AOp = '=' then
    Result := Abs(Diff) <= 1e-9
  else
    Result := False;
end;

function MediaPointerKind(const Ctx: TGpMediaContext): string;
begin
  Result := AsciiLower(Trim(Ctx.Pointer));
  if Result = '' then
  begin
    if Ctx.FinePointer then
      Result := 'fine'
    else
      Result := 'coarse';
  end;
end;

function MediaDiscreteMatches(const ACtxValue, AValue: string; const AAllowed: string): Boolean;
// AAllowed is a comma list of valid values; the context value is
// normalized by the caller ('' already resolved to its default).
var
 LV: string;
begin
  LV := AsciiLower(Trim(AValue));
  if LV = '' then
    Exit(False); // boolean-context handled by callers
  if Pos(',' + LV + ',', ',' + AAllowed + ',') = 0 then
    Exit(False);
  Result := ACtxValue = LV;
end;

function MediaFeatureMatches(const Feature: string; const Ctx: TGpMediaContext): Boolean;
var
  F, Name, Value, LowerValue: string;
  CP, ColonP, I, J, FeatIdx, OpStart: Integer;
  Limit, CurValue: Double;
  BaseName, CurDiscrete: string;
  IsMin, IsMax: Boolean;
  RangeOps, RangeOperands: TArray<string>;
  OpLen: Integer;
  AllOk, LeftIsFeature, RightIsFeature: Boolean;
  LeftVal, RightVal: Double;
begin
  F := Trim(Feature);
  if (Length(F) >= 2) and (F[1] = '(') then
  begin
    CP := FindMatchingParen(F, 1);
    if CP <= 1 then
      Exit(False);
    F := Trim(Copy(F, 2, CP - 2));
  end;
  if F = '' then
    Exit(False);

  // Range syntax (34.b): `(width >= 600px)`, `(600px <= width <= 1200px)`.
  // Split on comparison operators (glued or spaced); exactly one operand
  // must be a numeric media feature name.
  RangeOps := nil;
  RangeOperands := nil;
  OpStart := 1;
  I := 1;
  while I <= Length(F) do
  begin
    if (F[I] = '<') or (F[I] = '>') or (F[I] = '=') then
    begin
      OpLen := 1;
      if (I < Length(F)) and (F[I + 1] = '=') then
        OpLen := 2;
      SetLength(RangeOperands, Length(RangeOperands) + 1);
      RangeOperands[High(RangeOperands)] := Trim(Copy(F, OpStart, I - OpStart));
      SetLength(RangeOps, Length(RangeOps) + 1);
      RangeOps[High(RangeOps)] := Copy(F, I, OpLen);
      Inc(I, OpLen);
      OpStart := I;
      Continue;
    end;
    Inc(I);
  end;
  if Length(RangeOps) > 0 then
  begin
    SetLength(RangeOperands, Length(RangeOperands) + 1);
    RangeOperands[High(RangeOperands)] := Trim(Copy(F, OpStart, MaxInt));
    FeatIdx := -1;
    for J := 0 to High(RangeOperands) do
    begin
      var Probe: Double;
      if MediaNumericValue(AsciiLower(RangeOperands[J]), Ctx, Probe) then
      begin
        if FeatIdx >= 0 then
          Exit(False);
        FeatIdx := J;
      end;
    end;
    if FeatIdx < 0 then
      Exit(False);
    BaseName := AsciiLower(RangeOperands[FeatIdx]);
    if not MediaNumericValue(BaseName, Ctx, CurValue) then
      Exit(False);
    AllOk := True;
    for J := 0 to High(RangeOps) do
    begin
      LeftIsFeature := (J = FeatIdx);
      RightIsFeature := (J + 1 = FeatIdx);
      if LeftIsFeature then
        LeftVal := CurValue
      else if not MediaNumericParse(BaseName, RangeOperands[J], LeftVal) then
        Exit(False);
      if RightIsFeature then
        RightVal := CurValue
      else if not MediaNumericParse(BaseName, RangeOperands[J + 1], RightVal) then
        Exit(False);
      if not MediaCompare(LeftVal, RangeOps[J], RightVal) then
        AllOk := False;
    end;
    Exit(AllOk);
  end;

  ColonP := Pos(':', F);
  if ColonP > 0 then
  begin
    Name := AsciiLower(Trim(Copy(F, 1, ColonP - 1)));
    Value := Trim(Copy(F, ColonP + 1, MaxInt));
  end
  else
  begin
    Name := AsciiLower(F);
    Value := '';
  end;
  LowerValue := AsciiLower(Value);

  // Numeric features, legacy colon + min-/max- prefixed forms (34.b
  // adds resolution/aspect-ratio to width/height).
  BaseName := Name;
  IsMin := False;
  IsMax := False;
  if Copy(BaseName, 1, 4) = 'min-' then
  begin
    IsMin := True;
    BaseName := Copy(BaseName, 5, MaxInt);
  end
  else if Copy(BaseName, 1, 4) = 'max-' then
  begin
    IsMax := True;
    BaseName := Copy(BaseName, 5, MaxInt);
  end;
  if MediaNumericValue(BaseName, Ctx, CurValue) then
  begin
    if Value = '' then
      Exit((not IsMin) and (not IsMax) and (CurValue > 0));
    if not MediaNumericParse(BaseName, Value, Limit) then
      Exit(False);
    if IsMin then
      Exit(MediaCompare(CurValue, '>=', Limit));
    if IsMax then
      Exit(MediaCompare(CurValue, '<=', Limit));
    Exit(MediaCompare(CurValue, '=', Limit));
  end;
  if IsMin or IsMax then
    Exit(False);

  if Name = 'orientation' then
  begin
    if Value = '' then
      Exit(True);
    if (LowerValue <> 'landscape') and (LowerValue <> 'portrait') then
      Exit(False);
    Exit(AsciiLower(Ctx.Orientation) = LowerValue);
  end;
  if (Name = 'color-scheme') or (Name = 'prefers-color-scheme') then
  begin
    CurDiscrete := AsciiLower(Trim(Ctx.ColorScheme));
    if Value = '' then
      Exit((CurDiscrete = 'light') or (CurDiscrete = 'dark'));
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'light,dark'));
  end;
  if Name = 'prefers-reduced-motion' then
  begin
    if Value = '' then
      Exit(Ctx.ReducedMotion);
    if (LowerValue <> 'reduce') and (LowerValue <> 'no-preference') then
      Exit(False);
    Exit(Ctx.ReducedMotion = (LowerValue = 'reduce'));
  end;
  if Name = 'prefers-contrast' then
  begin
    CurDiscrete := AsciiLower(Trim(Ctx.PrefersContrast));
    if (CurDiscrete <> 'more') and (CurDiscrete <> 'less') and
      (CurDiscrete <> 'custom') then
      CurDiscrete := 'no-preference';
    if Value = '' then
      Exit(CurDiscrete <> 'no-preference');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'no-preference,more,less,custom'));
  end;
  if Name = 'forced-colors' then
  begin
    CurDiscrete := AsciiLower(Trim(Ctx.ForcedColors));
    if CurDiscrete <> 'active' then
      CurDiscrete := 'none';
    if Value = '' then
      Exit(CurDiscrete = 'active');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'none,active'));
  end;
  if Name = 'hover' then
  begin
    if Ctx.HoverCapable then
      CurDiscrete := 'hover'
    else
      CurDiscrete := 'none';
    if Value = '' then
      Exit(CurDiscrete = 'hover');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'hover,none'));
  end;
  if Name = 'any-hover' then
  begin
    CurDiscrete := AsciiLower(Trim(Ctx.AnyHover));
    if (CurDiscrete <> 'hover') and (CurDiscrete <> 'none') then
    begin
      if Ctx.HoverCapable then
        CurDiscrete := 'hover'
      else
        CurDiscrete := 'none';
    end;
    if Value = '' then
      Exit(CurDiscrete = 'hover');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'hover,none'));
  end;
  if Name = 'pointer' then
  begin
    CurDiscrete := MediaPointerKind(Ctx);
    if Value = '' then
      Exit(CurDiscrete <> 'none');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'fine,coarse,none'));
  end;
  if Name = 'any-pointer' then
  begin
    CurDiscrete := AsciiLower(Trim(Ctx.AnyPointer));
    if (CurDiscrete <> 'fine') and (CurDiscrete <> 'coarse') and
      (CurDiscrete <> 'none') then
      CurDiscrete := MediaPointerKind(Ctx);
    if Value = '' then
      Exit(CurDiscrete <> 'none');
    Exit(MediaDiscreteMatches(CurDiscrete, Value, 'fine,coarse,none'));
  end;
  Result := False;
end;

function MediaQueryMatches(Query: string; const Ctx: TGpMediaContext): Boolean;
var
  S, Lower, TypeName, First, FirstLower: string;
  IsNot, TypeMatch: Boolean;
  AndParts: TArray<string>;
  I: Integer;
begin
  S := Trim(Query);
  if S = '' then
    Exit(True);
  Lower := AsciiLower(S);
  IsNot := False;
  if (Copy(Lower, 1, 4) = 'not ') or (Lower = 'not') then
  begin
    IsNot := True;
    S := Trim(Copy(S, 5, MaxInt));
    Lower := AsciiLower(S);
  end;
  if Copy(Lower, 1, 5) = 'only ' then
  begin
    S := Trim(Copy(S, 6, MaxInt));
    Lower := AsciiLower(S);
  end;
  AndParts := SplitTopLevel(S, 'and');
  TypeMatch := True;
  TypeName := '';
  First := Trim(AndParts[0]);
  FirstLower := AsciiLower(First);
  if (First <> '') and (First[1] <> '(') then
  begin
    TypeName := FirstLower;
    if (TypeName <> 'all') and (TypeName <> '') and (TypeName <> AsciiLower(Ctx.MediaType)) then
      TypeMatch := False;
    for I := 1 to High(AndParts) do
      if not MediaFeatureMatches(Trim(AndParts[I]), Ctx) then
        TypeMatch := False;
    Result := TypeMatch;
    if IsNot then
      Result := not Result;
    Exit;
  end;
  for I := 0 to High(AndParts) do
    if not MediaFeatureMatches(Trim(AndParts[I]), Ctx) then
      TypeMatch := False;
  Result := TypeMatch;
  if IsNot then
    Result := not Result;
end;

class function TGpCss.MediaMatches(const AQuery: string; const AContext: TGpMediaContext): Boolean;
var
  S, Q, Cur: string;
  Queries: TArray<string>;
  I, Depth: Integer;
  InStr: Char;
begin
  S := Trim(AQuery);
  if S = '' then
    Exit(True);
  Queries := nil;
  Cur := '';
  Depth := 0;
  InStr := #0;
  for I := 1 to Length(S) do
  begin
    Q := S[I];
    if InStr <> #0 then
    begin
      Cur := Cur + Q;
      if Q = InStr then
        InStr := #0;
      Continue;
    end;
    if (Q = '"') or (Q = '''') then
      InStr := Q[1];
    if Q = '(' then
      Inc(Depth)
    else if Q = ')' then
      Dec(Depth);
    if (Q = ',') and (Depth = 0) then
    begin
      SetLength(Queries, Length(Queries) + 1);
      Queries[High(Queries)] := Cur;
      Cur := '';
    end
    else
      Cur := Cur + Q;
  end;
  SetLength(Queries, Length(Queries) + 1);
  Queries[High(Queries)] := Cur;
  for I := 0 to High(Queries) do
    if MediaQueryMatches(Trim(Queries[I]), AContext) then
      Exit(True);
  Result := False;
end;

// ---------- transitions / animations sampling (35.f, staged) ----------

function CubicBezierY(const AX1, AY1, AX2, AY2, AX: Double): Double;
var
  T, U, Lo, Hi, X: Double;
  I: Integer;

  function Bez(const P1, P2, TT: Double): Double;
  begin
    var UU := 1 - TT;
    Result := 3 * UU * UU * TT * P1 + 3 * UU * TT * TT * P2 + TT * TT * TT;
  end;

  function BezXDeriv(const TT: Double): Double;
  begin
    var UU := 1 - TT;
    Result := 3 * UU * UU * AX1 + 6 * UU * TT * (AX2 - AX1) + 3 * TT * TT * (1 - AX2);
  end;

begin
  if AX <= 0 then
    Exit(0);
  if AX >= 1 then
    Exit(1);
  Lo := 0;
  Hi := 1;
  T := AX;
  for I := 1 to 32 do
  begin
    X := Bez(AX1, AX2, T);
    if Abs(X - AX) < 1e-7 then
      Break;
    if X < AX then
      Lo := T
    else
      Hi := T;
    var D := BezXDeriv(T);
    if Abs(D) > 1e-7 then
      U := T - (X - AX) / D
    else
      U := (Lo + Hi) / 2;
    if (U <= Lo) or (U >= Hi) then
      U := (Lo + Hi) / 2;
    T := U;
  end;
  Result := Bez(AY1, AY2, T);
end;

class function TGpCss.EasingProgress(const ATimingFunction: string; const AProgress: Double): Double;
var
  TF, ArgStr: string;
  Parts: TArray<string>;
  X1, Y1, X2, Y2, N, P: Double;
  JumpStart: Boolean;
begin
  P := AProgress;
  if P < 0 then
    P := 0;
  if P > 1 then
    P := 1;
  TF := AsciiLower(Trim(ATimingFunction));
  if TF = '' then
    TF := 'ease';
  if TF = 'linear' then
    Exit(P);
  if TF = 'step-start' then
    Exit(1);
  if TF = 'step-end' then
    Exit(0);
  if TF = 'ease' then
    Exit(CubicBezierY(0.25, 0.1, 0.25, 1, P));
  if TF = 'ease-in' then
    Exit(CubicBezierY(0.42, 0, 1, 1, P));
  if TF = 'ease-out' then
    Exit(CubicBezierY(0, 0, 0.58, 1, P));
  if TF = 'ease-in-out' then
    Exit(CubicBezierY(0.42, 0, 0.58, 1, P));
  if Copy(TF, 1, 13) = 'cubic-bezier(' then
  begin
    ArgStr := Trim(Copy(TF, 14, MaxInt));
    if (Length(ArgStr) > 0) and (ArgStr[Length(ArgStr)] = ')') then
      ArgStr := Trim(Copy(ArgStr, 1, Length(ArgStr) - 1));
    Parts := SplitTopLevelChar(ArgStr, ',');
    if Length(Parts) = 4 then
    begin
      if TryParseDotFloat(Parts[0], X1) and TryParseDotFloat(Parts[1], Y1) and
        TryParseDotFloat(Parts[2], X2) and TryParseDotFloat(Parts[3], Y2) then
        Exit(CubicBezierY(X1, Y1, X2, Y2, P));
    end;
    Exit(P);
  end;
  if Copy(TF, 1, 6) = 'steps(' then
  begin
    ArgStr := Trim(Copy(TF, 7, MaxInt));
    if (Length(ArgStr) > 0) and (ArgStr[Length(ArgStr)] = ')') then
      ArgStr := Trim(Copy(ArgStr, 1, Length(ArgStr) - 1));
    Parts := SplitTopLevelChar(ArgStr, ',');
    if (Length(Parts) >= 1) and TryParseDotFloat(Trim(Parts[0]), N) and (N >= 1) then
    begin
      JumpStart := (Length(Parts) >= 2) and (AsciiLower(Trim(Parts[1])) = 'jump-start');
      if JumpStart then
      begin
        var StepV := (Trunc(P * N) + 1) / N;
        if StepV > 1 then
          StepV := 1;
        Exit(StepV);
      end
      else
        Exit(Trunc(P * N) / N);
    end;
    Exit(P);
  end;
  Result := P; // unknown timing function: staged linear
end;

function FormatAnimNumber(const AValue: Double): string;
begin
  Result := FormatFloat('0.######', AValue, GCssNumberFormat);
end;

class function TGpCss.TryInterpolateCssValues(const AFrom, ATo: string; const AProgress: Double; out AResult: string): Boolean;
var
  F, T: string;
  UF, UT: string;
  NF, NT, P: Double;
  CF, CT: TGpColor;
begin
  AResult := '';
  F := Trim(AFrom);
  T := Trim(ATo);
  if F = T then
  begin
    AResult := F;
    Exit(True);
  end;
  P := AProgress;
  if P < 0 then
    P := 0;
  if P > 1 then
    P := 1;
  // colors
  if TGpColor.TryParseCssColor(F, CF) and TGpColor.TryParseCssColor(T, CT) then
  begin
    var R := CF.R + (CT.R - CF.R) * P;
    var G := CF.G + (CT.G - CF.G) * P;
    var B := CF.B + (CT.B - CF.B) * P;
    var A := CF.A + (CT.A - CF.A) * P;
    var Res := TGpColor.Create(R, G, B, A);
    AResult := Res.ToCssString;
    Exit(True);
  end;
  // numbers / lengths / percentages with equal units (unitless = same)
  if SplitNumberUnit(F, UF) and SplitNumberUnit(T, UT) then
  begin
    // SplitNumberUnit validated numeric prefixes; re-parse magnitudes
    var FNumStr, TNumStr: string;
    var II: Integer;
    II := 1;
    if (II <= Length(F)) and ((F[II] = '+') or (F[II] = '-')) then
      Inc(II);
    while (II <= Length(F)) and (((F[II] >= '0') and (F[II] <= '9')) or (F[II] = '.')) do
      Inc(II);
    FNumStr := Copy(F, 1, II - 1);
    II := 1;
    if (II <= Length(T)) and ((T[II] = '+') or (T[II] = '-')) then
      Inc(II);
    while (II <= Length(T)) and (((T[II] >= '0') and (T[II] <= '9')) or (T[II] = '.')) do
      Inc(II);
    TNumStr := Copy(T, 1, II - 1);
    if TryParseDotFloat(FNumStr, NF) and TryParseDotFloat(TNumStr, NT) then
    begin
      var UnitOut := UF;
      if (UF <> UT) then
      begin
        // bare 0 adopts the other side's unit (spec zero lengths)
        if (UF = '') and (NF = 0) then
          UnitOut := UT
        else if (UT = '') and (NT = 0) then
          UnitOut := UF
        else
          Exit(False);
      end;
      AResult := FormatAnimNumber(NF + (NT - NF) * P) + UnitOut;
      Exit(True);
    end;
  end;
  Result := False;
end;

class function TGpCss.TransitionValueAt(const AFrom, ATo: string; const AElapsedMs, ADurationMs, ADelayMs: Double;
  const ATimingFunction: string): string;
var
  P, Eased: Double;
  Interpolated: string;
begin
  if ADurationMs <= 0 then
    Exit(ATo);
  P := (AElapsedMs - ADelayMs) / ADurationMs;
  if P < 0 then
    P := 0;
  if P > 1 then
    P := 1;
  Eased := EasingProgress(ATimingFunction, P);
  if TryInterpolateCssValues(AFrom, ATo, Eased, Interpolated) then
    Result := Interpolated
  else if Eased < 0.5 then
    Result := AFrom
  else
    Result := ATo;
end;

procedure CollectKeyframesFromRules(const Rules: TGpCssRuleList; const AName: string; var AList: TGpCssKeyframeList);
var
  I, J, K: Integer;
  R: TGpCssRule;
  AR: TGpCssAtRule;
  SR: TGpCssStyleRule;
  SelParts: TArray<string>;
  LName, KeyName, Part: string;
  Off: Double;
begin
  if Rules = nil then
    Exit;
  for I := 0 to Rules.Count - 1 do
  begin
    R := Rules[I];
    if R = nil then
      Continue;
    if R.Kind = gpCssRuleStyle then
    begin
      SR := TGpCssStyleRule(R);
      CollectKeyframesFromRules(SR.NestedRules, AName, AList);
      Continue;
    end;
    AR := TGpCssAtRule(R);
    LName := AsciiLower(AR.Name);
    if (LName = 'keyframes') or ((Length(LName) >= 10) and (Copy(LName, Length(LName) - 8, 9) = 'keyframes')) then
    begin
      KeyName := UnquoteCssString(Trim(AR.AnimationName));
      if SameText(KeyName, AName) then
      begin
        for J := 0 to AR.NestedRules.Count - 1 do
        begin
          if AR.NestedRules[J] = nil then
            Continue;
          if AR.NestedRules[J].Kind <> gpCssRuleStyle then
            Continue;
          SR := TGpCssStyleRule(AR.NestedRules[J]);
          SelParts := SplitTopLevelChar(Trim(SR.SelectorText), ',');
          for K := 0 to High(SelParts) do
          begin
            Part := AsciiLower(Trim(SelParts[K]));
            if Part = 'from' then
              Off := 0
            else if Part = 'to' then
              Off := 1
            else if (Length(Part) >= 2) and (Part[Length(Part)] = '%') and
              TryParseDotFloat(Copy(Part, 1, Length(Part) - 1), Off) then
              Off := Off / 100
            else
              Continue;
            SetLength(AList, Length(AList) + 1);
            AList[High(AList)].Offset := Off;
            AList[High(AList)].Declarations := SR.Declarations;
          end;
        end;
      end;
    end;
    CollectKeyframesFromRules(AR.NestedRules, AName, AList);
  end;
end;

class function TGpCss.KeyframesFor(const ASheets: TArray<TGpCssStyleSheet>; const AName: string): TGpCssKeyframeList;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(ASheets) do
    if ASheets[I] <> nil then
      CollectKeyframesFromRules(ASheets[I].Rules, Trim(AName), Result);
end;

class function TGpCss.AnimationValueAt(const ASheets: TArray<TGpCssStyleSheet>; const AName, AProperty: string;
  const AElapsedMs, ADurationMs: Double; const ATimingFunction: string;
  const AIterationCount: Double; const ADirection: string): string;

  function FrameValue(const AFrame: TGpCssKeyframe; out AValue: string): Boolean;
  var
    DI: Integer;
    Found: Boolean;
  begin
    Found := False;
    AValue := '';
    for DI := 0 to High(AFrame.Declarations) do
      if SameText(AFrame.Declarations[DI].Name, AProperty) then
      begin
        AValue := AFrame.Declarations[DI].Value;
        Found := True;
      end;
    Result := Found;
  end;

var
  Frames: TGpCssKeyframeList;
  Offsets: TArray<Double>;
  Values: TArray<string>;
  I, J, HiIdx: Integer;
  Total, Local, EasedSeg, SegP: Double;
  IterIdx: Integer;
  Dir: string;
  V: string;
  Tmp: string;
begin
  Result := '';
  if ADurationMs <= 0 then
    Exit;
  Frames := KeyframesFor(ASheets, AName);
  if Length(Frames) = 0 then
    Exit;
  // property-specific frames in offset order (later frames win ties)
  for I := 0 to High(Frames) do
    if FrameValue(Frames[I], V) then
    begin
      var IsDup := False;
      for J := 0 to High(Offsets) do
        if Abs(Offsets[J] - Frames[I].Offset) < 1e-12 then
        begin
          Values[J] := V;
          IsDup := True;
        end;
      if not IsDup then
      begin
        SetLength(Offsets, Length(Offsets) + 1);
        SetLength(Values, Length(Values) + 1);
        Offsets[High(Offsets)] := Frames[I].Offset;
        Values[High(Values)] := V;
      end;
    end;
  if Length(Offsets) = 0 then
    Exit;
  // insertion sort by offset (small lists)
  for I := 1 to High(Offsets) do
  begin
    var TmpO := Offsets[I];
    var TmpV := Values[I];
    J := I - 1;
    while (J >= 0) and (Offsets[J] > TmpO) do
    begin
      Offsets[J + 1] := Offsets[J];
      Values[J + 1] := Values[J];
      Dec(J);
    end;
    Offsets[J + 1] := TmpO;
    Values[J + 1] := TmpV;
  end;
  // iteration mapping
  Total := AElapsedMs / ADurationMs;
  if Total < 0 then
    Total := 0;
  if (AIterationCount > 0) and (Total >= AIterationCount) then
  begin
    IterIdx := Trunc(AIterationCount);
    if Frac(AIterationCount) = 0 then
      Dec(IterIdx);
    Local := 1;
    if IterIdx < 0 then
      IterIdx := 0;
  end
  else
  begin
    IterIdx := Trunc(Total);
    Local := Total - IterIdx;
  end;
  Dir := AsciiLower(Trim(ADirection));
  if Dir = 'reverse' then
    Local := 1 - Local
  else if Dir = 'alternate' then
  begin
    if (IterIdx mod 2) = 1 then
      Local := 1 - Local;
  end
  else if Dir = 'alternate-reverse' then
  begin
    if (IterIdx mod 2) = 0 then
      Local := 1 - Local;
  end;
  if Local <= Offsets[0] then
    Exit(Values[0]);
  HiIdx := High(Offsets);
  if Local >= Offsets[HiIdx] then
    Exit(Values[HiIdx]);
  for I := 0 to HiIdx - 1 do
    if (Local >= Offsets[I]) and (Local <= Offsets[I + 1]) then
    begin
      if Offsets[I + 1] = Offsets[I] then
        SegP := 0
      else
        SegP := (Local - Offsets[I]) / (Offsets[I + 1] - Offsets[I]);
      EasedSeg := EasingProgress(ATimingFunction, SegP);
      if TryInterpolateCssValues(Values[I], Values[I + 1], EasedSeg, Tmp) then
        Exit(Tmp);
      if EasedSeg < 0.5 then
        Exit(Values[I])
      else
        Exit(Values[I + 1]);
    end;
  Result := Values[HiIdx];
end;

initialization
  GCssNumberFormat := TFormatSettings.Invariant;
  GCssNumberFormat.ThousandSeparator := #0;

finalization
  FreeAndNil(GUASheet);
  FreeAndNil(GPropertyIndex);

end.

