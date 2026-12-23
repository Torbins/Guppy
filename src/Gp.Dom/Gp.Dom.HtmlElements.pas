{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Dom.HtmlElements;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Dom, Gp.Events;

type
  // Frame load seam (49): installed by the TGpBrowsingContext that owns
  // this frame element; src/srcdoc setters report the new raw attribute
  // value through it. ASrcDoc selects the srcdoc document algorithm.
  TGpFrameLoadHook = reference to procedure(const ASource: string; ASrcDoc: Boolean);

  // One successful-control entry of a constructed form data set (51).
  TGpFormDataEntry = record
    Name: string;
    Value: string;
    Filename: string; // '' unless a file control (staged: always '')
  end;

    // Tag-specific element interfaces (26.b), created by CreateForTag for
  // HTML-namespace elements. Reflected attributes not listed here (form,
  // validity, files, ...) are staged — see webidl/MAPPING.md.
  TGpHTMLOptGroupElement = class;

  TGpHTMLSelectElement = class;

  TGpHTMLOptionsCollection = class;

  TGpHTMLFormControlsCollection = class;

  TGpHTMLTableSectionElement = class;

  TGpHTMLAnchorElement = class(TGpElement)
  private
    function GetUrlPart(AIndex: Integer): string;
    procedure SetUrlPart(AIndex: Integer; const AValue: string);
    function GetHref: string;
    procedure SetHref(const AValue: string);
    function GetAnchorText: string;
    procedure SetAnchorText(const AValue: string);
    function GetDownload: string;
    procedure SetDownload(const AValue: string);
    function GetPing: string;
    procedure SetPing(const AValue: string);
    function GetRel: string;
    procedure SetRel(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
  public
    property Href: string read GetHref write SetHref; // resolved against the document base URL
    // HyperlinkElementUtils (W1): parts of the resolved href; '' when href
    // does not parse (protocol ':'). Setters rebuild the URL from its parts
    // and re-parse it (the spec's per-part state-override parse is staged).
    property Origin: string index 0 read GetUrlPart;
    property Protocol: string index 1 read GetUrlPart write SetUrlPart;
    property Username: string index 2 read GetUrlPart write SetUrlPart;
    property Password: string index 3 read GetUrlPart write SetUrlPart;
    property Host: string index 4 read GetUrlPart write SetUrlPart;
    property Hostname: string index 5 read GetUrlPart write SetUrlPart;
    property Port: string index 6 read GetUrlPart write SetUrlPart;
    property Pathname: string index 7 read GetUrlPart write SetUrlPart;
    property Search: string index 8 read GetUrlPart write SetUrlPart;
    property Hash: string index 9 read GetUrlPart write SetUrlPart;
    property Hreflang: string index 10 read GetUrlPart write SetUrlPart;
    property &Type: string index 11 read GetUrlPart write SetUrlPart;
    property Text: string read GetAnchorText write SetAnchorText;
    property Download: string read GetDownload write SetDownload;
    property Ping: string read GetPing write SetPing;
    property Rel: string read GetRel write SetRel;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    function GetRelList: TObject;
    property RelList: TObject read GetRelList;
    function GetCoords: string;
    procedure SetCoords(const AValue: string);
    property Coords: string read GetCoords write SetCoords;
    function GetCharset: string;
    procedure SetCharset(const AValue: string);
    property Charset: string read GetCharset write SetCharset;
    function GetRev: string;
    procedure SetRev(const AValue: string);
    property Rev: string read GetRev write SetRev;
    function GetShape: string;
    procedure SetShape(const AValue: string);
    property Shape: string read GetShape write SetShape;
    function GetTarget: string;
    procedure SetTarget(const AValue: string);
    property Target: string read GetTarget write SetTarget;
    // 28.e: click activation navigates (staged sink on the document).
    procedure ActivationBehavior(AEvent: TGpEvent); override;
  end;

  TGpHTMLImageElement = class(TGpElement)
  private
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetAlt: string;
    procedure SetAlt(const AValue: string);
    function GetSrcset: string;
    procedure SetSrcset(const AValue: string);
    function GetCrossOrigin: string;
    procedure SetCrossOrigin(const AValue: string);
    function GetUseMap: string;
    procedure SetUseMap(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
    function GetIsMap: Boolean;
    procedure SetIsMap(const AValue: Boolean);
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(const AValue: Integer);
    function GetDecoding: string;
    procedure SetDecoding(const AValue: string);
    function GetLoading: string;
    procedure SetLoading(const AValue: string);
    function GetFetchPriority: string;
    procedure SetFetchPriority(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetLongDesc: string;
    procedure SetLongDesc(const AValue: string);
    function GetSizes: string;
    procedure SetSizes(const AValue: string);
    function GetLowSrc: string;
    procedure SetLowSrc(const AValue: string);
  public
    property Src: string read GetSrc write SetSrc; // resolved against the document base URL
    property Alt: string read GetAlt write SetAlt;
    property Srcset: string read GetSrcset write SetSrcset;
    property CrossOrigin: string read GetCrossOrigin write SetCrossOrigin;
    property UseMap: string read GetUseMap write SetUseMap;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    property IsMap: Boolean read GetIsMap write SetIsMap;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
    property Decoding: string read GetDecoding write SetDecoding;
    property Loading: string read GetLoading write SetLoading;
    property FetchPriority: string read GetFetchPriority write SetFetchPriority;
    property Align: string read GetAlign write SetAlign;
    property LongDesc: string read GetLongDesc write SetLongDesc;
    property Sizes: string read GetSizes write SetSizes;
    property LowSrc: string read GetLowSrc write SetLowSrc;
    function GetNaturalWidth: Integer;
    property NaturalWidth: Integer read GetNaturalWidth;
    function GetNaturalHeight: Integer;
    property NaturalHeight: Integer read GetNaturalHeight;
    function GetComplete: Boolean;
    property Complete: Boolean read GetComplete;
    function GetHspace: Integer;
    procedure SetHspace(const AValue: Integer);
    property Hspace: Integer read GetHspace write SetHspace;
    function GetVspace: Integer;
    procedure SetVspace(const AValue: Integer);
    property Vspace: Integer read GetVspace write SetVspace;
    function GetBorder: string;
    procedure SetBorder(const AValue: string);
    property Border: string read GetBorder write SetBorder;
    function GetCurrentSrc: string;
    property CurrentSrc: string read GetCurrentSrc;
    function GetX: Integer;
    property X: Integer read GetX;
    function GetY: Integer;
    property Y: Integer read GetY;
    function Decode: TObject;
    function RecognizeCurrentImageText: TObject;
  end;

  TGpHTMLInputElement = class(TGpElement)
  private
    FFiles: TObject;
    FValueAsDate: TObject;
    FValue: string;
    FValueDirty: Boolean;
    FChecked: Boolean;
    FCheckedDirty: Boolean;
    FSelStart: Integer; // caret/selection (51); fields, not attributes
    FSelEnd: Integer;
    FUserEditedSinceFocus: Boolean; // pending change event (51)
    function GetInputType: string;
    procedure SetInputType(const AValue: string);
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetChecked: Boolean;
    procedure SetChecked(const AValue: Boolean);
    function GetDefaultValue: string;
    procedure SetDefaultValue(const AValue: string);
    function GetDefaultChecked: Boolean;
    procedure SetDefaultChecked(const AValue: Boolean);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(const AValue: Boolean);
    function GetAccept: string;
    procedure SetAccept(const AValue: string);
    function GetAlt: string;
    procedure SetAlt(const AValue: string);
    function GetAutoComplete: string;
    procedure SetAutoComplete(const AValue: string);
    function GetDirName: string;
    procedure SetDirName(const AValue: string);
    function GetMax: string;
    procedure SetMax(const AValue: string);
    function GetMin: string;
    procedure SetMin(const AValue: string);
    function GetPattern: string;
    procedure SetPattern(const AValue: string);
    function GetPlaceholder: string;
    procedure SetPlaceholder(const AValue: string);
    function GetStep: string;
    procedure SetStep(const AValue: string);
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetUseMap: string;
    procedure SetUseMap(const AValue: string);
    function GetMultiple: Boolean;
    procedure SetMultiple(const AValue: Boolean);
    function GetRequired: Boolean;
    procedure SetRequired(const AValue: Boolean);
    function GetMaxLength: Integer;
    procedure SetMaxLength(const AValue: Integer);
    function GetMinLength: Integer;
    procedure SetMinLength(const AValue: Integer);
    function GetSize: Integer;
    procedure SetSize(const AValue: Integer);
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(const AValue: Integer);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    // PopoverInvokerElement (W2): target resolved from the `popovertarget`
    // IDREF in this element's tree; setting writes the target's id (an
    // element without an id is skipped: staged). Action: toggle/show/hide.
    function GetPopoverTargetElement: TGpElement;
    procedure SetPopoverTargetElement(const AValue: TGpElement);
    property PopoverTargetElement: TGpElement read GetPopoverTargetElement write SetPopoverTargetElement;
    function GetPopoverTargetAction: string;
    procedure SetPopoverTargetAction(const AValue: string);
    property PopoverTargetAction: string read GetPopoverTargetAction write SetPopoverTargetAction;
    property &Type: string read GetInputType write SetInputType;
    property Value: string read GetValue write SetValue;
    property DefaultValue: string read GetDefaultValue write SetDefaultValue;
    property Checked: Boolean read GetChecked write SetChecked;
    property DefaultChecked: Boolean read GetDefaultChecked write SetDefaultChecked;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
    property Accept: string read GetAccept write SetAccept;
    property Alt: string read GetAlt write SetAlt;
    property AutoComplete: string read GetAutoComplete write SetAutoComplete;
    property DirName: string read GetDirName write SetDirName;
    property Max: string read GetMax write SetMax;
    property Min: string read GetMin write SetMin;
    property Pattern: string read GetPattern write SetPattern;
    property Placeholder: string read GetPlaceholder write SetPlaceholder;
    property Step: string read GetStep write SetStep;
    property Src: string read GetSrc write SetSrc;
    property Align: string read GetAlign write SetAlign;
    property UseMap: string read GetUseMap write SetUseMap;
    property Multiple: Boolean read GetMultiple write SetMultiple;
    property Required: Boolean read GetRequired write SetRequired;
    property MaxLength: Integer read GetMaxLength write SetMaxLength;
    property MinLength: Integer read GetMinLength write SetMinLength;
    property Size: Integer read GetSize write SetSize;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
    function GetAlpha: Boolean;
    procedure SetAlpha(const AValue: Boolean);
    property Alpha: Boolean read GetAlpha write SetAlpha;
    function GetCapture: string;
    procedure SetCapture(const AValue: string);
    property Capture: string read GetCapture write SetCapture;
    function GetColorSpace: string;
    procedure SetColorSpace(const AValue: string);
    property ColorSpace: string read GetColorSpace write SetColorSpace;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetFiles: TObject;
    procedure SetFiles(const AValue: TObject);
    property Files: TObject read GetFiles write SetFiles;
    function GetFormAction: string;
    procedure SetFormAction(const AValue: string);
    property FormAction: string read GetFormAction write SetFormAction;
    function GetFormEnctype: string;
    procedure SetFormEnctype(const AValue: string);
    property FormEnctype: string read GetFormEnctype write SetFormEnctype;
    function GetFormMethod: string;
    procedure SetFormMethod(const AValue: string);
    property FormMethod: string read GetFormMethod write SetFormMethod;
    function GetFormNoValidate: Boolean;
    procedure SetFormNoValidate(const AValue: Boolean);
    property FormNoValidate: Boolean read GetFormNoValidate write SetFormNoValidate;
    function GetFormTarget: string;
    procedure SetFormTarget(const AValue: string);
    property FormTarget: string read GetFormTarget write SetFormTarget;
    function GetIndeterminate: Boolean;
    procedure SetIndeterminate(const AValue: Boolean);
    property Indeterminate: Boolean read GetIndeterminate write SetIndeterminate;
    function GetList: TGpElement;
    property List: TGpElement read GetList;
    function GetValueAsDate: TObject;
    procedure SetValueAsDate(const AValue: TObject);
    property ValueAsDate: TObject read GetValueAsDate write SetValueAsDate;
    function GetValueAsNumber: Double;
    procedure SetValueAsNumber(const AValue: Double);
    property ValueAsNumber: Double read GetValueAsNumber write SetValueAsNumber;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
    function GetSelectionStart: Integer;
    procedure SetSelectionStart(const AValue: Integer);
    property SelectionStart: Integer read GetSelectionStart write SetSelectionStart;
    function GetSelectionEnd: Integer;
    procedure SetSelectionEnd(const AValue: Integer);
    property SelectionEnd: Integer read GetSelectionEnd write SetSelectionEnd;
    function GetSelectionDirection: string;
    procedure SetSelectionDirection(const AValue: string);
    property SelectionDirection: string read GetSelectionDirection write SetSelectionDirection;
    function GetControllers: TObject;
    property Controllers: TObject read GetControllers;
    function GetTextLength: Integer;
    property TextLength: Integer read GetTextLength;
    function GetHasBeenTypePassword: Boolean;
    property HasBeenTypePassword: Boolean read GetHasBeenTypePassword;
    function GetPreviewValue: string;
    procedure SetPreviewValue(const AValue: string);
    property PreviewValue: string read GetPreviewValue write SetPreviewValue;
    function GetAutofillState: string;
    procedure SetAutofillState(const AValue: string);
    property AutofillState: string read GetAutofillState write SetAutofillState;
    function GetLastInteractiveValue: string;
    property LastInteractiveValue: string read GetLastInteractiveValue;
    function GetRevealPassword: Boolean;
    procedure SetRevealPassword(const AValue: Boolean);
    property RevealPassword: Boolean read GetRevealPassword write SetRevealPassword;
    function GetWebkitEntries: TGpNodeList;
    property WebkitEntries: TGpNodeList read GetWebkitEntries;
    function GetWebkitdirectory: Boolean;
    procedure SetWebkitdirectory(const AValue: Boolean);
    property Webkitdirectory: Boolean read GetWebkitdirectory write SetWebkitdirectory;
    function GetDateTimeBoxElement: TGpElement;
    property DateTimeBoxElement: TGpElement read GetDateTimeBoxElement;
    function GetEyeDropper: Boolean;
    procedure SetEyeDropper(const AValue: Boolean);
    property EyeDropper: Boolean read GetEyeDropper write SetEyeDropper;
    procedure StepUp(AN: Integer = 1);
    procedure StepDown(AN: Integer = 1);
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
    procedure Select;
    procedure SetRangeText(AReplacement: string); overload;
    // ASelectionMode: "select" | "start" | "end" | "preserve" (default).
    procedure SetRangeText(AReplacement: string; AStart: Integer; AEnd: Integer; const ASelectionMode: string = 'preserve'); overload;
    procedure SetSelectionRange(AStart: Integer; AEnd: Integer; ADirection: string = '');
    procedure ShowPicker;
    function MozGetFileNameArray: TArray<string>;
    procedure MozSetFileNameArray(AFileNames: TArray<string>);
    procedure MozSetFileArray(AFiles: TGpNodeList);
    procedure MozSetDirectory(ADirectoryPath: string);
    procedure MozSetDndFilesAndDirectories(AList: TGpNodeList);
    function GetFilesAndDirectories: TObject;
    function MozIsTextField(AAExcludePassword: Boolean): Boolean;
    function GetAutocompleteInfo: TObject;
    function GetDateTimeInputBoxValue: TObject;
    function GetMinimum: Double;
    function GetMaximum: Double;
    procedure OpenDateTimePicker(AInitialValue: TObject = nil);
    procedure CloseDateTimePicker;
    procedure SetOpenState(AAIsOpen: Boolean);
    procedure SetFocusState(AAIsFocused: Boolean);
    procedure UpdateValidityState;
    function GetStepBase: Double;
    function GetStepAsDouble: Double; // WebIDL getStep(); name differs from the Step property accessor
    function GetColor: TObject;
    procedure SetUserInputColor(AAColor: TObject);
    // 28.e: click activation (checkbox/radio toggle, submit request).
    procedure ActivationBehavior(AEvent: TGpEvent); override;
    // Selector state (31.a).
    function IsChecked: Boolean; override;
    function SelectorValue: string; override;
    function IsValidityCandidate: Boolean; override;
    function IsValid: Boolean; override;
    // Forms + input (51).
    function ComputeValidityFlags: TGpValidityStateFlags; override;
    procedure CommitPendingChange; override;
    function ExecEditingCommand(const ACommand: string; AShowUI: Boolean; const AValue: string): Boolean; override;
    function SupportsEditingCommand(const ACommand: string): Boolean; override;
    function DropText(const AText: string): Boolean; override;
  end;

  TGpHTMLButtonElement = class(TGpElement)
  private
    FCommandForElement: TGpElement;
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetButtonType: string;
    procedure SetButtonType(const AValue: string);
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetFormAction: string;
    procedure SetFormAction(const AValue: string);
    function GetFormEnctype: string;
    procedure SetFormEnctype(const AValue: string);
    function GetFormMethod: string;
    procedure SetFormMethod(const AValue: string);
    function GetFormNoValidate: Boolean;
    procedure SetFormNoValidate(const AValue: Boolean);
    function GetFormTarget: string;
    procedure SetFormTarget(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    // PopoverInvokerElement (W2): target resolved from the `popovertarget`
    // IDREF in this element's tree; setting writes the target's id (an
    // element without an id is skipped: staged). Action: toggle/show/hide.
    function GetPopoverTargetElement: TGpElement;
    procedure SetPopoverTargetElement(const AValue: TGpElement);
    property PopoverTargetElement: TGpElement read GetPopoverTargetElement write SetPopoverTargetElement;
    function GetPopoverTargetAction: string;
    procedure SetPopoverTargetAction(const AValue: string);
    property PopoverTargetAction: string read GetPopoverTargetAction write SetPopoverTargetAction;
    property &Type: string read GetButtonType write SetButtonType;
    property Value: string read GetValue write SetValue;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property FormAction: string read GetFormAction write SetFormAction;
    property FormEnctype: string read GetFormEnctype write SetFormEnctype;
    property FormMethod: string read GetFormMethod write SetFormMethod;
    property FormNoValidate: Boolean read GetFormNoValidate write SetFormNoValidate;
    property FormTarget: string read GetFormTarget write SetFormTarget;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
    function GetCommandForElement: TGpElement;
    procedure SetCommandForElement(const AValue: TGpElement);
    property CommandForElement: TGpElement read GetCommandForElement write SetCommandForElement;
    function GetCommand: string;
    procedure SetCommand(const AValue: string);
    property Command: string read GetCommand write SetCommand;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
    // 28.e: submit-button activation requests form submission.
    procedure ActivationBehavior(AEvent: TGpEvent); override;
  end;

  TGpHTMLTextAreaElement = class(TGpElement)
  private
    FValue: string;
    FValueDirty: Boolean;
    FSelStart: Integer; // caret/selection (51)
    FSelEnd: Integer;
    FUserEditedSinceFocus: Boolean; // pending change event (51)
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetDefaultValue: string;
    procedure SetDefaultValue(const AValue: string);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(const AValue: Boolean);
    function GetCols: Integer;
    procedure SetCols(const AValue: Integer);
    function GetRows: Integer;
    procedure SetRows(const AValue: Integer);
    function GetMaxLength: Integer;
    procedure SetMaxLength(const AValue: Integer);
    function GetMinLength: Integer;
    procedure SetMinLength(const AValue: Integer);
    function GetWrap: string;
    procedure SetWrap(const AValue: string);
    function GetPlaceholder: string;
    procedure SetPlaceholder(const AValue: string);
    function GetRequired: Boolean;
    procedure SetRequired(const AValue: Boolean);
    function GetAutoComplete: string;
    procedure SetAutoComplete(const AValue: string);
    function GetDirName: string;
    procedure SetDirName(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property Value: string read GetValue write SetValue;
    property DefaultValue: string read GetDefaultValue write SetDefaultValue;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
    property Cols: Integer read GetCols write SetCols;
    property Rows: Integer read GetRows write SetRows;
    property MaxLength: Integer read GetMaxLength write SetMaxLength;
    property MinLength: Integer read GetMinLength write SetMinLength;
    property Wrap: string read GetWrap write SetWrap;
    property Placeholder: string read GetPlaceholder write SetPlaceholder;
    property Required: Boolean read GetRequired write SetRequired;
    property AutoComplete: string read GetAutoComplete write SetAutoComplete;
    property DirName: string read GetDirName write SetDirName;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetType: string;
    property &Type: string read GetType;
    function GetTextLength: Integer;
    property TextLength: Integer read GetTextLength;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
    function GetSelectionStart: Integer;
    procedure SetSelectionStart(const AValue: Integer);
    property SelectionStart: Integer read GetSelectionStart write SetSelectionStart;
    function GetSelectionEnd: Integer;
    procedure SetSelectionEnd(const AValue: Integer);
    property SelectionEnd: Integer read GetSelectionEnd write SetSelectionEnd;
    function GetSelectionDirection: string;
    procedure SetSelectionDirection(const AValue: string);
    property SelectionDirection: string read GetSelectionDirection write SetSelectionDirection;
    function GetControllers: TObject;
    property Controllers: TObject read GetControllers;
    function GetPreviewValue: string;
    procedure SetPreviewValue(const AValue: string);
    property PreviewValue: string read GetPreviewValue write SetPreviewValue;
    function GetAutofillState: string;
    procedure SetAutofillState(const AValue: string);
    property AutofillState: string read GetAutofillState write SetAutofillState;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
    procedure Select;
    procedure SetRangeText(AReplacement: string); overload;
    // ASelectionMode: "select" | "start" | "end" | "preserve" (default).
    procedure SetRangeText(AReplacement: string; AStart: Integer; AEnd: Integer; const ASelectionMode: string = 'preserve'); overload;
    procedure SetSelectionRange(AStart: Integer; AEnd: Integer; ADirection: string = '');
    function GetAutocompleteInfo: TObject;
    // Selector state (31.a).
    function SelectorValue: string; override;
    function IsValidityCandidate: Boolean; override;
    function IsValid: Boolean; override;
    // Forms + input (51).
    function ComputeValidityFlags: TGpValidityStateFlags; override;
    procedure CommitPendingChange; override;
    function ExecEditingCommand(const ACommand: string; AShowUI: Boolean; const AValue: string): Boolean; override;
    function SupportsEditingCommand(const ACommand: string): Boolean; override;
    function DropText(const AText: string): Boolean; override;
    procedure ActivationBehavior(AEvent: TGpEvent); override;
  end;

  TGpHTMLOptionElement = class(TGpElement)
  private
    FSelected: Boolean;
    FSelectedDirty: Boolean;
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetSelected: Boolean;
    procedure SetSelected(const AValue: Boolean);
    function GetDefaultSelected: Boolean;
    procedure SetDefaultSelected(const AValue: Boolean);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetText: string;
    procedure SetText(const AValue: string);
    function GetLabel: string;
    procedure SetLabel(const AValue: string);
  public
    property Value: string read GetValue write SetValue;
    property Selected: Boolean read GetSelected write SetSelected;
    property DefaultSelected: Boolean read GetDefaultSelected write SetDefaultSelected;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property Text: string read GetText write SetText;
    property &Label: string read GetLabel write SetLabel;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetRenderedLabel: string;
    property RenderedLabel: string read GetRenderedLabel;
    function GetIndex: Integer;
  public
    property Index: Integer read GetIndex;
    // Selector state (31.a).
    function IsChecked: Boolean; override;
    function SelectorValue: string; override;
  end;

  TGpHTMLSelectElement = class(TGpElement)
  private
    FSelectionSet: Boolean; // value/selectedIndex set explicitly (suppresses first-option default)
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetSelectedIndex: Integer;
    procedure SetSelectedIndex(const AValue: Integer);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetMultiple: Boolean;
    procedure SetMultiple(const AValue: Boolean);
    function GetRequired: Boolean;
    procedure SetRequired(const AValue: Boolean);
    function GetSize: Integer;
    procedure SetSize(const AValue: Integer);
    function GetSelectType: string;
    function GetAutoComplete: string;
    procedure SetAutoComplete(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property Value: string read GetValue write SetValue;
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property Multiple: Boolean read GetMultiple write SetMultiple;
    property Required: Boolean read GetRequired write SetRequired;
    property Size: Integer read GetSize write SetSize;
    property &Type: string read GetSelectType;
    property AutoComplete: string read GetAutoComplete write SetAutoComplete;
    function Options: TGpHTMLOptionsCollection; // caller-owned live HTMLOptionsCollection (W1)
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetSelectedOptions: TGpHTMLCollection;
    property SelectedOptions: TGpHTMLCollection read GetSelectedOptions;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
    function GetIsCombobox: Boolean;
    property IsCombobox: Boolean read GetIsCombobox;
    function GetOpenInParentProcess: Boolean;
    procedure SetOpenInParentProcess(const AValue: Boolean);
    property OpenInParentProcess: Boolean read GetOpenInParentProcess write SetOpenInParentProcess;
    function GetPreviewValue: string;
    procedure SetPreviewValue(const AValue: string);
    property PreviewValue: string read GetPreviewValue write SetPreviewValue;
    function GetAutofillState: string;
    procedure SetAutofillState(const AValue: string);
    property AutofillState: string read GetAutofillState write SetAutofillState;
    function Item(AIndex: Integer): TGpHTMLOptionElement; // nil out of range
    function NamedItem(AName: string): TGpHTMLOptionElement;
    procedure Add(AElement: TObject; ABefore: TObject = nil);
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
    procedure ShowPicker;
    procedure UserFinishedInteracting(AChanged: Boolean);
    // Selector state (31.a).
    function SelectorValue: string; override;
    function IsValidityCandidate: Boolean; override;
    function IsValid: Boolean; override;
    // Forms + input (51).
    function ComputeValidityFlags: TGpValidityStateFlags; override;
    function GetListItems(AGroup: TGpHTMLOptGroupElement = nil): TGpElementList;
    function GetAutocompleteInfo: TObject;
    function GetLength: Integer;
    procedure SetLength(const AValue: Integer);
  public
    property Length: Integer read GetLength write SetLength;
  end;

  // Remaining HTML element interfaces (26.d), one class per element with
  // its own .webidl file (see webidl/MAPPING.md for implemented vs staged
  // attributes). Classes without listed properties are shells: the class
  // identity (factory/clone/`is` checks) is the deliverable; behavior such
  // as media playback, canvas rendering, table collections and form
  // submission is staged.
  TGpHTMLAreaElement = class(TGpElement)
  private
    function GetUrlPart(AIndex: Integer): string;
    procedure SetUrlPart(AIndex: Integer; const AValue: string);
    function GetHref: string;
    procedure SetHref(const AValue: string);
    function GetAlt: string;
    procedure SetAlt(const AValue: string);
    function GetCoords: string;
    procedure SetCoords(const AValue: string);
    function GetShape: string;
    procedure SetShape(const AValue: string);
    function GetDownload: string;
    procedure SetDownload(const AValue: string);
    function GetPing: string;
    procedure SetPing(const AValue: string);
    function GetRel: string;
    procedure SetRel(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
    function GetNoHref: Boolean;
    procedure SetNoHref(const AValue: Boolean);
  public
    property Href: string read GetHref write SetHref;
    // HyperlinkElementUtils (W1): see TGpHTMLAnchorElement.
    property Origin: string index 0 read GetUrlPart;
    property Protocol: string index 1 read GetUrlPart write SetUrlPart;
    property Username: string index 2 read GetUrlPart write SetUrlPart;
    property Password: string index 3 read GetUrlPart write SetUrlPart;
    property Host: string index 4 read GetUrlPart write SetUrlPart;
    property Hostname: string index 5 read GetUrlPart write SetUrlPart;
    property Port: string index 6 read GetUrlPart write SetUrlPart;
    property Pathname: string index 7 read GetUrlPart write SetUrlPart;
    property Search: string index 8 read GetUrlPart write SetUrlPart;
    property Hash: string index 9 read GetUrlPart write SetUrlPart;
    property Hreflang: string index 10 read GetUrlPart write SetUrlPart;
    property &Type: string index 11 read GetUrlPart write SetUrlPart;
    property Alt: string read GetAlt write SetAlt;
    property Coords: string read GetCoords write SetCoords;
    property Shape: string read GetShape write SetShape;
    property Download: string read GetDownload write SetDownload;
    property Ping: string read GetPing write SetPing;
    property Rel: string read GetRel write SetRel;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    property NoHref: Boolean read GetNoHref write SetNoHref;
    function GetRelList: TObject;
    property RelList: TObject read GetRelList;
    function GetTarget: string;
    procedure SetTarget(const AValue: string);
    property Target: string read GetTarget write SetTarget;
  end;

  TGpHTMLMediaElement = class(TGpElement)
  private
    FSrcObject: TObject;
    FOnencrypted: TGpEventListener;
    FOnwaitingforkey: TGpEventListener;
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetCrossOrigin: string;
    procedure SetCrossOrigin(const AValue: string);
    function GetPreload: string;
    procedure SetPreload(const AValue: string);
    function GetLoop: Boolean;
    procedure SetLoop(const AValue: Boolean);
    function GetControls: Boolean;
    procedure SetControls(const AValue: Boolean);
    function GetAutoPlay: Boolean;
    procedure SetAutoPlay(const AValue: Boolean);
    function GetMuted: Boolean;
    procedure SetMuted(const AValue: Boolean);
  public
    property Src: string read GetSrc write SetSrc;
    property CrossOrigin: string read GetCrossOrigin write SetCrossOrigin;
    property Preload: string read GetPreload write SetPreload;
    property Loop: Boolean read GetLoop write SetLoop;
    property Controls: Boolean read GetControls write SetControls;
    property AutoPlay: Boolean read GetAutoPlay write SetAutoPlay;
    property Muted: Boolean read GetMuted write SetMuted;
    property DefaultMuted: Boolean read GetMuted write SetMuted;
    function GetError: TObject;
    property Error: TObject read GetError;
    function GetCurrentSrc: string;
    property CurrentSrc: string read GetCurrentSrc;
    function GetNetworkState: Integer;
    property NetworkState: Integer read GetNetworkState;
    function GetBuffered: TObject;
    property Buffered: TObject read GetBuffered;
    function GetReadyState: Integer;
    property ReadyState: Integer read GetReadyState;
    function GetSeeking: Boolean;
    property Seeking: Boolean read GetSeeking;
    function GetCurrentTime: Double;
    procedure SetCurrentTime(const AValue: Double);
    property CurrentTime: Double read GetCurrentTime write SetCurrentTime;
    function GetDuration: Double;
    property Duration: Double read GetDuration;
    function GetIsEncrypted: Boolean;
    property IsEncrypted: Boolean read GetIsEncrypted;
    function GetPaused: Boolean;
    property Paused: Boolean read GetPaused;
    function GetDefaultPlaybackRate: Double;
    procedure SetDefaultPlaybackRate(const AValue: Double);
    property DefaultPlaybackRate: Double read GetDefaultPlaybackRate write SetDefaultPlaybackRate;
    function GetPlaybackRate: Double;
    procedure SetPlaybackRate(const AValue: Double);
    property PlaybackRate: Double read GetPlaybackRate write SetPlaybackRate;
    function GetPlayed: TObject;
    property Played: TObject read GetPlayed;
    function GetSeekable: TObject;
    property Seekable: TObject read GetSeekable;
    function GetEnded: Boolean;
    property Ended: Boolean read GetEnded;
    function GetVolume: Double;
    procedure SetVolume(const AValue: Double);
    property Volume: Double read GetVolume write SetVolume;
    function GetLoading: string;
    procedure SetLoading(const AValue: string);
    property Loading: string read GetLoading write SetLoading;
    function GetAudioTracks: TObject;
    property AudioTracks: TObject read GetAudioTracks;
    function GetVideoTracks: TObject;
    property VideoTracks: TObject read GetVideoTracks;
    function GetTextTracks: TObject;
    property TextTracks: TObject read GetTextTracks;
    function GetMozMediaSourceObject: TObject;
    property MozMediaSourceObject: TObject read GetMozMediaSourceObject;
    function GetSrcObject: TObject;
    procedure SetSrcObject(const AValue: TObject);
    property SrcObject: TObject read GetSrcObject write SetSrcObject;
    function GetPreservesPitch: Boolean;
    procedure SetPreservesPitch(const AValue: Boolean);
    property PreservesPitch: Boolean read GetPreservesPitch write SetPreservesPitch;
    function GetMozFragmentEnd: Double;
    property MozFragmentEnd: Double read GetMozFragmentEnd;
    function GetMediaKeys: TObject;
    property MediaKeys: TObject read GetMediaKeys;
    function GetOnencrypted: TGpEventListener;
    procedure SetOnencrypted(const AValue: TGpEventListener);
    property Onencrypted: TGpEventListener read GetOnencrypted write SetOnencrypted;
    function GetOnwaitingforkey: TGpEventListener;
    procedure SetOnwaitingforkey(const AValue: TGpEventListener);
    property Onwaitingforkey: TGpEventListener read GetOnwaitingforkey write SetOnwaitingforkey;
    function GetComputedVolume: Double;
    property ComputedVolume: Double read GetComputedVolume;
    function GetComputedMuted: Boolean;
    property ComputedMuted: Boolean read GetComputedMuted;
    function GetIsSuspendedByInactiveDocOrDocShell: Boolean;
    property IsSuspendedByInactiveDocOrDocShell: Boolean read GetIsSuspendedByInactiveDocOrDocShell;
    function GetIsInViewPort: Boolean;
    property IsInViewPort: Boolean read GetIsInViewPort;
    function GetMutedReasons: Integer;
    property MutedReasons: Integer read GetMutedReasons;
    function GetIsVideoDecodingSuspended: Boolean;
    property IsVideoDecodingSuspended: Boolean read GetIsVideoDecodingSuspended;
    function GetTotalVideoPlayTime: Double;
    property TotalVideoPlayTime: Double read GetTotalVideoPlayTime;
    function GetTotalVideoHDRPlayTime: Double;
    property TotalVideoHDRPlayTime: Double read GetTotalVideoHDRPlayTime;
    function GetVisiblePlayTime: Double;
    property VisiblePlayTime: Double read GetVisiblePlayTime;
    function GetInvisiblePlayTime: Double;
    property InvisiblePlayTime: Double read GetInvisiblePlayTime;
    function GetTotalAudioPlayTime: Double;
    property TotalAudioPlayTime: Double read GetTotalAudioPlayTime;
    function GetAudiblePlayTime: Double;
    property AudiblePlayTime: Double read GetAudiblePlayTime;
    function GetInaudiblePlayTime: Double;
    property InaudiblePlayTime: Double read GetInaudiblePlayTime;
    function GetMutedPlayTime: Double;
    property MutedPlayTime: Double read GetMutedPlayTime;
    function GetSinkId: string;
    property SinkId: string read GetSinkId;
    function GetAllowedToPlay: Boolean;
    property AllowedToPlay: Boolean read GetAllowedToPlay;
    function GetMozAudioCaptured: Boolean;
    property MozAudioCaptured: Boolean read GetMozAudioCaptured;
    procedure Load;
    function CanPlayType(AType: string): string;
    procedure FastSeek(ATime: Double);
    procedure UpdateCueDisplay;
    function Play: TObject;
    procedure Pause;
    function AddTextTrack(AKind: TObject; ALabel: string = ''; ALanguage: string = ''): TObject;
    function MozRequestDebugInfo: TObject;
    procedure MozEnableDebugLog;
    function MozRequestDebugLog: TObject;
    function MozGetMetadata: TObject;
    function SetMediaKeys(AMediaKeys: TObject): TObject;
    function SeekToNextFrame: TObject;
    procedure SetVisible(AAVisible: Boolean);
    function HasSuspendTaint: Boolean;
    procedure SetFormatDiagnosticsReportForMimeType(AMimeType: string; AError: TObject);
    procedure SetDecodeError(AError: string);
    procedure SetAudioSinkFailedStartup;
    function SetSinkId(ASinkId: string): TObject;
    function CaptureStream: TObject;
    function MozCaptureStream: TObject;
    function MozCaptureStreamUntilEnded: TObject;
  end;

  TGpHTMLAudioElement = class(TGpHTMLMediaElement);

  TGpHTMLVideoElement = class(TGpHTMLMediaElement)
  private
    FOnenterpictureinpicture: TGpEventListener;
    FOnleavepictureinpicture: TGpEventListener;
    function GetPoster: string;
    procedure SetPoster(const AValue: string);
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(const AValue: Integer);
  public
    property Poster: string read GetPoster write SetPoster;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
    function GetVideoWidth: Integer;
    property VideoWidth: Integer read GetVideoWidth;
    function GetVideoHeight: Integer;
    property VideoHeight: Integer read GetVideoHeight;
    function GetMozParsedFrames: Integer;
    property MozParsedFrames: Integer read GetMozParsedFrames;
    function GetMozDecodedFrames: Integer;
    property MozDecodedFrames: Integer read GetMozDecodedFrames;
    function GetMozPresentedFrames: Integer;
    property MozPresentedFrames: Integer read GetMozPresentedFrames;
    function GetMozPaintedFrames: Integer;
    property MozPaintedFrames: Integer read GetMozPaintedFrames;
    function GetMozFrameDelay: Double;
    property MozFrameDelay: Double read GetMozFrameDelay;
    function GetMozHasAudio: Boolean;
    property MozHasAudio: Boolean read GetMozHasAudio;
    function GetIsCloningElementVisually: Boolean;
    property IsCloningElementVisually: Boolean read GetIsCloningElementVisually;
    function GetOnenterpictureinpicture: TGpEventListener;
    procedure SetOnenterpictureinpicture(const AValue: TGpEventListener);
    property Onenterpictureinpicture: TGpEventListener read GetOnenterpictureinpicture write SetOnenterpictureinpicture;
    function GetOnleavepictureinpicture: TGpEventListener;
    procedure SetOnleavepictureinpicture(const AValue: TGpEventListener);
    property Onleavepictureinpicture: TGpEventListener read GetOnleavepictureinpicture write SetOnleavepictureinpicture;
    function GetDisablePictureInPicture: Boolean;
    procedure SetDisablePictureInPicture(const AValue: Boolean);
    property DisablePictureInPicture: Boolean read GetDisablePictureInPicture write SetDisablePictureInPicture;
    function CloneElementVisually(ATarget: TGpHTMLVideoElement): TObject;
    procedure StopCloningElementVisually;
    function GetVideoPlaybackQuality: TObject;
    function RequestPictureInPicture: TObject;
    function RequestVideoFrameCallback(ACallback: TObject): Integer;
    procedure CancelVideoFrameCallback(AHandle: Integer);
  end;

  TGpHTMLBaseElement = class(TGpElement)
  private
    function GetHref: string;
    procedure SetHref(const AValue: string);
    function GetTarget: string;
    procedure SetTarget(const AValue: string);
  public
    property Href: string read GetHref write SetHref; // literal reflection (not resolved)
    property Target: string read GetTarget write SetTarget;
  end;

  TGpHTMLBodyElement = class(TGpElement)
  private
    function GetBackground: string;
    procedure SetBackground(const AValue: string);
    function GetBgColor: string;
    procedure SetBgColor(const AValue: string);
    function GetText: string;
    procedure SetText(const AValue: string);
    function GetLink: string;
    procedure SetLink(const AValue: string);
    function GetVLink: string;
    procedure SetVLink(const AValue: string);
    function GetALink: string;
    procedure SetALink(const AValue: string);
  public
    // WindowEventHandlers (W3) and the Window-reflecting body handlers
    // (blur/error/focus/load/resize/scroll) act on the owner document's
    // window event target (nil / no-op without an owner document).
    function GetWindowHandlerAt(AIndex: Integer): TGpEventHandler;
    procedure SetWindowHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
    function GetHandlerAt(AIndex: Integer): TGpEventHandler; override;
    procedure SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler); override;
    property OnAfterprint: TGpEventHandler index 0 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnBeforeprint: TGpEventHandler index 1 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnBeforeunload: TGpEventHandler index 2 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnHashchange: TGpEventHandler index 3 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnLanguagechange: TGpEventHandler index 4 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnMessage: TGpEventHandler index 5 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnMessageerror: TGpEventHandler index 6 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnOffline: TGpEventHandler index 7 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnOnline: TGpEventHandler index 8 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPagehide: TGpEventHandler index 9 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPagereveal: TGpEventHandler index 10 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPageshow: TGpEventHandler index 11 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPageswap: TGpEventHandler index 12 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPopstate: TGpEventHandler index 13 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnRejectionhandled: TGpEventHandler index 14 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnStorage: TGpEventHandler index 15 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnUnhandledrejection: TGpEventHandler index 16 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnUnload: TGpEventHandler index 17 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnGamepadconnected: TGpEventHandler index 18 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnGamepaddisconnected: TGpEventHandler index 19 read GetWindowHandlerAt write SetWindowHandlerAt;
    property Background: string read GetBackground write SetBackground;
    property BgColor: string read GetBgColor write SetBgColor;
    property Text: string read GetText write SetText;
    property Link: string read GetLink write SetLink;
    property VLink: string read GetVLink write SetVLink;
    property ALink: string read GetALink write SetALink;
  end;

  TGpHTMLBRElement = class(TGpElement)
  private
    function GetClear: string;
    procedure SetClear(const AValue: string);
  public
    property Clear: string read GetClear write SetClear;
    function GetIsPaddingForEmptyEditor: Boolean;
    property IsPaddingForEmptyEditor: Boolean read GetIsPaddingForEmptyEditor;
    function GetIsPaddingForEmptyLastLine: Boolean;
    property IsPaddingForEmptyLastLine: Boolean read GetIsPaddingForEmptyLastLine;
  end;

  TGpHTMLCanvasElement = class(TGpElement)
  private
    FMozPrintCallback: TObject;
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(const AValue: Integer);
  public
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
    function GetMozOpaque: Boolean;
    procedure SetMozOpaque(const AValue: Boolean);
    property MozOpaque: Boolean read GetMozOpaque write SetMozOpaque;
    function GetMozPrintCallback: TObject;
    procedure SetMozPrintCallback(const AValue: TObject);
    property MozPrintCallback: TObject read GetMozPrintCallback write SetMozPrintCallback;
    function GetContext(AContextId: string; AContextOptions: TObject = nil): TObject;
    function ToDataURL(AType: string = ''; AEncoderOptions: TObject = nil): string;
    procedure ToBlob(ACallback: TObject; AType: string = ''; AEncoderOptions: TObject = nil);
    function CaptureStream(AFrameRate: Double = 0): TObject;
    procedure PrintToPDF(ACanvases: TGpNodeList; AStream: TObject);
    function TransferControlToOffscreen: TObject;
  end;

  TGpHTMLDataElement = class(TGpElement)
  private
    function GetValue: string;
    procedure SetValue(const AValue: string);
  public
    property Value: string read GetValue write SetValue;
  end;

  TGpHTMLDataListElement = class(TGpElement)
  public
    function Options: TGpHTMLCollection; // caller-owned; staged as HTMLCollection
  end;

  TGpHTMLDetailsElement = class(TGpElement)
  private
    function GetOpen: Boolean;
    procedure SetOpen(const AValue: Boolean);
  public
    property Open: Boolean read GetOpen write SetOpen;
  end;

  TGpHTMLDialogElement = class(TGpElement)
  private
    function GetOpen: Boolean;
    procedure SetOpen(const AValue: Boolean);
    function GetReturnValue: string;
    procedure SetReturnValue(const AValue: string);
    function GetClosedBy: string;
    procedure SetClosedBy(const AValue: string);
  public
    property Open: Boolean read GetOpen write SetOpen;
    property ReturnValue: string read GetReturnValue write SetReturnValue;
    property ClosedBy: string read GetClosedBy write SetClosedBy;
    procedure Show;
    procedure ShowModal;
    procedure Close(AReturnValue: string = '');
    procedure RequestClose(AReturnValue: string = '');
  end;

  TGpHTMLDirectoryElement = class(TGpElement)
  private
    function GetCompact: Boolean;
    procedure SetCompact(const AValue: Boolean);
  public
    property Compact: Boolean read GetCompact write SetCompact;
  end;

  TGpHTMLDivElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
  end;

  TGpHTMLDListElement = class(TGpElement)
  private
    function GetCompact: Boolean;
    procedure SetCompact(const AValue: Boolean);
  public
    property Compact: Boolean read GetCompact write SetCompact;
  end;

  TGpHTMLEmbedElement = class(TGpElement)
  private
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    function GetHeight: string;
    procedure SetHeight(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Src: string read GetSrc write SetSrc;
    property &Type: string read GetType write SetType;
    property Width: string read GetWidth write SetWidth;
    property Height: string read GetHeight write SetHeight;
    property Align: string read GetAlign write SetAlign;
    function GetSVGDocument: TGpDocument;
  end;

  TGpHTMLFieldSetElement = class(TGpElement)
  private
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property Disabled: Boolean read GetDisabled write SetDisabled;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetType: string;
    property &Type: string read GetType;
    function GetElements: TGpHTMLCollection;
    property Elements: TGpHTMLCollection read GetElements;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
  end;

  TGpHTMLFontElement = class(TGpElement)
  public
    function GetColor: string;
    procedure SetColor(const AValue: string);
    property Color: string read GetColor write SetColor;
    function GetFace: string;
    procedure SetFace(const AValue: string);
    property Face: string read GetFace write SetFace;
    function GetSize: string;
    procedure SetSize(const AValue: string);
    property Size: string read GetSize write SetSize;
  end;

  TGpHTMLFormElement = class(TGpElement)
  private
    FElementsColl: TGpHTMLFormControlsCollection; // owned, lazy (W1)
    // Forms + input (51): fires invalid events in tree order and
    // returns the first invalid candidate (nil when valid).
    function ValidateFormInteractive: TGpElement;
    procedure SubmitForm(ASubmitter: TGpElement);
    function GetAcceptCharset: string;
    procedure SetAcceptCharset(const AValue: string);
    function GetAction: string;
    procedure SetAction(const AValue: string);
    function GetAutoComplete: string;
    procedure SetAutoComplete(const AValue: string);
    function GetEnctype: string;
    procedure SetEnctype(const AValue: string);
    function GetEncoding: string;
    procedure SetEncoding(const AValue: string);
    function GetMethod: string;
    procedure SetMethod(const AValue: string);
    function GetNoValidate: Boolean;
    procedure SetNoValidate(const AValue: Boolean);
    function GetTarget: string;
    procedure SetTarget(const AValue: string);
    function GetRel: string;
    procedure SetRel(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property AcceptCharset: string read GetAcceptCharset write SetAcceptCharset;
    property Action: string read GetAction write SetAction;
    property AutoComplete: string read GetAutoComplete write SetAutoComplete;
    property Enctype: string read GetEnctype write SetEnctype;
    property Encoding: string read GetEncoding write SetEncoding;
    property Method: string read GetMethod write SetMethod;
    property NoValidate: Boolean read GetNoValidate write SetNoValidate;
    property Target: string read GetTarget write SetTarget;
    property Rel: string read GetRel write SetRel;
    function GetRelList: TObject;
    property RelList: TObject read GetRelList;
    destructor Destroy; override;
    function GetElements: TGpHTMLFormControlsCollection;
    property Elements: TGpHTMLFormControlsCollection read GetElements; // form-owned, live
    function GetLength: Integer;
    property Length: Integer read GetLength;
    procedure Submit;
    procedure RequestSubmit(ASubmitter: TGpElement = nil);
    procedure Reset;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    // Constructed form data set (51): successful controls in tree order.
    function GetFormData(ASubmitter: TGpElement = nil): TArray<TGpFormDataEntry>;
  end;

  TGpHTMLFrameElement = class(TGpElement)
  private
    // Browsing context attachment (49); managed via the Gp*FrameContext
    // free functions below. All pointers non-owning (context owns its docs).
    FContentDocument: TGpDocument;
    FContentWindow: TObject;
    FFrameLoadHook: TGpFrameLoadHook;
    FFrameDestroyHook: TProc;
    function GetScrolling: string;
    procedure SetScrolling(const AValue: string);
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetFrameBorder: string;
    procedure SetFrameBorder(const AValue: string);
    function GetLongDesc: string;
    procedure SetLongDesc(const AValue: string);
    function GetNoResize: Boolean;
    procedure SetNoResize(const AValue: Boolean);
    function GetMarginHeight: string;
    procedure SetMarginHeight(const AValue: string);
    function GetMarginWidth: string;
    procedure SetMarginWidth(const AValue: string);
  public
    destructor Destroy; override;
    property Scrolling: string read GetScrolling write SetScrolling;
    property Src: string read GetSrc write SetSrc;
    property FrameBorder: string read GetFrameBorder write SetFrameBorder;
    property LongDesc: string read GetLongDesc write SetLongDesc;
    property NoResize: Boolean read GetNoResize write SetNoResize;
    property MarginHeight: string read GetMarginHeight write SetMarginHeight;
    property MarginWidth: string read GetMarginWidth write SetMarginWidth;
    function GetContentDocument: TGpDocument;
    property ContentDocument: TGpDocument read GetContentDocument;
    function GetContentWindow: TObject;
    property ContentWindow: TObject read GetContentWindow;
  end;

  TGpHTMLFrameSetElement = class(TGpElement)
  private
    function GetCols: string;
    procedure SetCols(const AValue: string);
    function GetRows: string;
    procedure SetRows(const AValue: string);
  public
    // WindowEventHandlers (W3) and the Window-reflecting body handlers
    // (blur/error/focus/load/resize/scroll) act on the owner document's
    // window event target (nil / no-op without an owner document).
    function GetWindowHandlerAt(AIndex: Integer): TGpEventHandler;
    procedure SetWindowHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
    function GetHandlerAt(AIndex: Integer): TGpEventHandler; override;
    procedure SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler); override;
    property OnAfterprint: TGpEventHandler index 0 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnBeforeprint: TGpEventHandler index 1 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnBeforeunload: TGpEventHandler index 2 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnHashchange: TGpEventHandler index 3 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnLanguagechange: TGpEventHandler index 4 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnMessage: TGpEventHandler index 5 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnMessageerror: TGpEventHandler index 6 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnOffline: TGpEventHandler index 7 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnOnline: TGpEventHandler index 8 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPagehide: TGpEventHandler index 9 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPagereveal: TGpEventHandler index 10 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPageshow: TGpEventHandler index 11 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPageswap: TGpEventHandler index 12 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnPopstate: TGpEventHandler index 13 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnRejectionhandled: TGpEventHandler index 14 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnStorage: TGpEventHandler index 15 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnUnhandledrejection: TGpEventHandler index 16 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnUnload: TGpEventHandler index 17 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnGamepadconnected: TGpEventHandler index 18 read GetWindowHandlerAt write SetWindowHandlerAt;
    property OnGamepaddisconnected: TGpEventHandler index 19 read GetWindowHandlerAt write SetWindowHandlerAt;
    property Cols: string read GetCols write SetCols;
    property Rows: string read GetRows write SetRows;
  end;

  TGpHTMLHeadElement = class(TGpElement);

  TGpHTMLHeadingElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
  end;

  TGpHTMLHRElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetColor: string;
    procedure SetColor(const AValue: string);
    function GetNoShade: Boolean;
    procedure SetNoShade(const AValue: Boolean);
    function GetSize: string;
    procedure SetSize(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
    property Color: string read GetColor write SetColor;
    property NoShade: Boolean read GetNoShade write SetNoShade;
    property Size: string read GetSize write SetSize;
    property Width: string read GetWidth write SetWidth;
  end;

  TGpHTMLHtmlElement = class(TGpElement)
  private
    function GetVersion: string;
    procedure SetVersion(const AValue: string);
  public
    property Version: string read GetVersion write SetVersion;
  end;

  TGpHTMLIFrameElement = class(TGpElement)
  private
    // Browsing context attachment (49); managed via the Gp*FrameContext
    // free functions below. All pointers non-owning (context owns its docs).
    FContentDocument: TGpDocument;
    FContentWindow: TObject;
    FFrameLoadHook: TGpFrameLoadHook;
    FFrameDestroyHook: TProc;
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetSrcDoc: string;
    procedure SetSrcDoc(const AValue: string);
    function GetAllowFullscreen: Boolean;
    procedure SetAllowFullscreen(const AValue: Boolean);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    function GetHeight: string;
    procedure SetHeight(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
    function GetLoading: string;
    procedure SetLoading(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetScrolling: string;
    procedure SetScrolling(const AValue: string);
    function GetFrameBorder: string;
    procedure SetFrameBorder(const AValue: string);
    function GetLongDesc: string;
    procedure SetLongDesc(const AValue: string);
    function GetMarginHeight: string;
    procedure SetMarginHeight(const AValue: string);
    function GetMarginWidth: string;
    procedure SetMarginWidth(const AValue: string);
    function GetSandbox: string;
    procedure SetSandbox(const AValue: string);
    function GetAllow: string;
    procedure SetAllow(const AValue: string);
  public
    destructor Destroy; override;
    property Src: string read GetSrc write SetSrc;
    property SrcDoc: string read GetSrcDoc write SetSrcDoc;
    property AllowFullscreen: Boolean read GetAllowFullscreen write SetAllowFullscreen;
    property Width: string read GetWidth write SetWidth;
    property Height: string read GetHeight write SetHeight;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    property Loading: string read GetLoading write SetLoading;
    property Align: string read GetAlign write SetAlign;
    property Scrolling: string read GetScrolling write SetScrolling;
    property FrameBorder: string read GetFrameBorder write SetFrameBorder;
    property LongDesc: string read GetLongDesc write SetLongDesc;
    property MarginHeight: string read GetMarginHeight write SetMarginHeight;
    property MarginWidth: string read GetMarginWidth write SetMarginWidth;
    property Sandbox: string read GetSandbox write SetSandbox;
    property Allow: string read GetAllow write SetAllow;
    function GetContentDocument: TGpDocument;
    property ContentDocument: TGpDocument read GetContentDocument;
    function GetContentWindow: TObject;
    property ContentWindow: TObject read GetContentWindow;
    function GetFeaturePolicy: TObject;
    property FeaturePolicy: TObject read GetFeaturePolicy;
    function GetSVGDocument: TGpDocument;
  end;

  TGpHTMLLabelElement = class(TGpElement)
  private
    function GetHtmlFor: string;
    procedure SetHtmlFor(const AValue: string);
  public
    property HtmlFor: string read GetHtmlFor write SetHtmlFor;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetControl: TGpElement;
    property Control: TGpElement read GetControl;
    // Click forwards to the labeled control (51).
    procedure ActivationBehavior(AEvent: TGpEvent); override;
  end;

  TGpHTMLLegendElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
  end;

  TGpHTMLLIElement = class(TGpElement)
  private
    function GetValue: Integer;
    procedure SetValue(const AValue: Integer);
    function GetType: string;
    procedure SetType(const AValue: string);
  public
    property Value: Integer read GetValue write SetValue;
    property &Type: string read GetType write SetType;
  end;

  TGpHTMLLinkElement = class(TGpElement)
  private
    function GetHref: string;
    procedure SetHref(const AValue: string);
    function GetCrossOrigin: string;
    procedure SetCrossOrigin(const AValue: string);
    function GetRel: string;
    procedure SetRel(const AValue: string);
    function GetMedia: string;
    procedure SetMedia(const AValue: string);
    function GetHrefLang: string;
    procedure SetHrefLang(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
    function GetImageSrcset: string;
    procedure SetImageSrcset(const AValue: string);
    function GetImageSizes: string;
    procedure SetImageSizes(const AValue: string);
    function GetFetchPriority: string;
    procedure SetFetchPriority(const AValue: string);
    function GetCharset: string;
    procedure SetCharset(const AValue: string);
    function GetRev: string;
    procedure SetRev(const AValue: string);
    function GetTarget: string;
    procedure SetTarget(const AValue: string);
    function GetIntegrity: string;
    procedure SetIntegrity(const AValue: string);
    function GetAs: string;
    procedure SetAs(const AValue: string);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
  public
    // LinkStyle (W2/50): the loaded external sheet, nil until the load
    // pipeline loads this link's stylesheet.
    function GetSheet: TObject;
    property Sheet: TObject read GetSheet;
    property Href: string read GetHref write SetHref;
    property CrossOrigin: string read GetCrossOrigin write SetCrossOrigin;
    property Rel: string read GetRel write SetRel;
    property Media: string read GetMedia write SetMedia;
    property HrefLang: string read GetHrefLang write SetHrefLang;
    property &Type: string read GetType write SetType;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    property ImageSrcset: string read GetImageSrcset write SetImageSrcset;
    property ImageSizes: string read GetImageSizes write SetImageSizes;
    property FetchPriority: string read GetFetchPriority write SetFetchPriority;
    property Charset: string read GetCharset write SetCharset;
    property Rev: string read GetRev write SetRev;
    property Target: string read GetTarget write SetTarget;
    property Integrity: string read GetIntegrity write SetIntegrity;
    property &As: string read GetAs write SetAs;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    function GetRelList: TObject;
    property RelList: TObject read GetRelList;
    function GetSizes: TObject;
    property Sizes: TObject read GetSizes;
    function GetBlocking: TObject;
    property Blocking: TObject read GetBlocking;
  end;

  TGpHTMLMapElement = class(TGpElement)
  public
    function GetAreas: TGpHTMLCollection;
    property Areas: TGpHTMLCollection read GetAreas;
  end;

  TGpHTMLMarqueeElement = class(TGpElement)
  public
    function GetBehavior: string;
    procedure SetBehavior(const AValue: string);
    property Behavior: string read GetBehavior write SetBehavior;
    function GetBgColor: string;
    procedure SetBgColor(const AValue: string);
    property BgColor: string read GetBgColor write SetBgColor;
    function GetDirection: string;
    procedure SetDirection(const AValue: string);
    property Direction: string read GetDirection write SetDirection;
    function GetHeight: string;
    procedure SetHeight(const AValue: string);
    property Height: string read GetHeight write SetHeight;
    function GetHspace: Integer;
    procedure SetHspace(const AValue: Integer);
    property Hspace: Integer read GetHspace write SetHspace;
    function GetLoop: Integer;
    procedure SetLoop(const AValue: Integer);
    property Loop: Integer read GetLoop write SetLoop;
    function GetScrollAmount: Integer;
    procedure SetScrollAmount(const AValue: Integer);
    property ScrollAmount: Integer read GetScrollAmount write SetScrollAmount;
    function GetScrollDelay: Integer;
    procedure SetScrollDelay(const AValue: Integer);
    property ScrollDelay: Integer read GetScrollDelay write SetScrollDelay;
    function GetTrueSpeed: Boolean;
    procedure SetTrueSpeed(const AValue: Boolean);
    property TrueSpeed: Boolean read GetTrueSpeed write SetTrueSpeed;
    function GetVspace: Integer;
    procedure SetVspace(const AValue: Integer);
    property Vspace: Integer read GetVspace write SetVspace;
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    property Width: string read GetWidth write SetWidth;
    procedure Start;
    procedure Stop;
  end;

  TGpHTMLMenuElement = class(TGpElement)
  private
    function GetCompact: Boolean;
    procedure SetCompact(const AValue: Boolean);
  public
    property Compact: Boolean read GetCompact write SetCompact;
  end;

  TGpHTMLMetaElement = class(TGpElement)
  private
    function GetHttpEquiv: string;
    procedure SetHttpEquiv(const AValue: string);
    function GetContent: string;
    procedure SetContent(const AValue: string);
    function GetMedia: string;
    procedure SetMedia(const AValue: string);
    function GetScheme: string;
    procedure SetScheme(const AValue: string);
  public
    property HttpEquiv: string read GetHttpEquiv write SetHttpEquiv;
    property Content: string read GetContent write SetContent;
    property Media: string read GetMedia write SetMedia;
    property Scheme: string read GetScheme write SetScheme;
  end;

  TGpHTMLMeterElement = class(TGpElement)
  private
    function GetValue: Double;
    procedure SetValue(const AValue: Double);
    function GetMin: Double;
    procedure SetMin(const AValue: Double);
    function GetMax: Double;
    procedure SetMax(const AValue: Double);
    function GetLow: Double;
    procedure SetLow(const AValue: Double);
    function GetHigh: Double;
    procedure SetHigh(const AValue: Double);
    function GetOptimum: Double;
    procedure SetOptimum(const AValue: Double);
  public
    property Value: Double read GetValue write SetValue;
    property Min: Double read GetMin write SetMin;
    property Max: Double read GetMax write SetMax;
    property Low: Double read GetLow write SetLow;
    property High: Double read GetHigh write SetHigh;
    property Optimum: Double read GetOptimum write SetOptimum;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
  end;

  TGpHTMLModElement = class(TGpElement)
  private
    function GetCite: string;
    procedure SetCite(const AValue: string);
    function GetDateTime: string;
    procedure SetDateTime(const AValue: string);
  public
    property Cite: string read GetCite write SetCite;
    property DateTime: string read GetDateTime write SetDateTime;
  end;

  TGpHTMLObjectElement = class(TGpElement)
  private
    function GetData: string;
    procedure SetData(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetUseMap: string;
    procedure SetUseMap(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    function GetHeight: string;
    procedure SetHeight(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetArchive: string;
    procedure SetArchive(const AValue: string);
    function GetCode: string;
    procedure SetCode(const AValue: string);
    function GetDeclare: Boolean;
    procedure SetDeclare(const AValue: Boolean);
    function GetHSpace: Integer;
    procedure SetHSpace(const AValue: Integer);
    function GetVSpace: Integer;
    procedure SetVSpace(const AValue: Integer);
    function GetStandby: string;
    procedure SetStandby(const AValue: string);
    function GetCodeBase: string;
    procedure SetCodeBase(const AValue: string);
    function GetCodeType: string;
    procedure SetCodeType(const AValue: string);
    function GetBorder: string;
    procedure SetBorder(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property Data: string read GetData write SetData;
    property &Type: string read GetType write SetType;
    property UseMap: string read GetUseMap write SetUseMap;
    property Width: string read GetWidth write SetWidth;
    property Height: string read GetHeight write SetHeight;
    property Align: string read GetAlign write SetAlign;
    property Archive: string read GetArchive write SetArchive;
    property Code: string read GetCode write SetCode;
    property Declare: Boolean read GetDeclare write SetDeclare;
    property HSpace: Integer read GetHSpace write SetHSpace;
    property VSpace: Integer read GetVSpace write SetVSpace;
    property Standby: string read GetStandby write SetStandby;
    property CodeBase: string read GetCodeBase write SetCodeBase;
    property CodeType: string read GetCodeType write SetCodeType;
    property Border: string read GetBorder write SetBorder;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetContentDocument: TGpDocument;
    property ContentDocument: TGpDocument read GetContentDocument;
    function GetContentWindow: TObject;
    property ContentWindow: TObject read GetContentWindow;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
    function GetSVGDocument: TGpDocument;
  end;

  TGpHTMLOListElement = class(TGpElement)
  private
    function GetReversed: Boolean;
    procedure SetReversed(const AValue: Boolean);
    function GetStart: Integer;
    procedure SetStart(const AValue: Integer);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetCompact: Boolean;
    procedure SetCompact(const AValue: Boolean);
  public
    property Reversed: Boolean read GetReversed write SetReversed;
    property Start: Integer read GetStart write SetStart;
    property &Type: string read GetType write SetType;
    property Compact: Boolean read GetCompact write SetCompact;
  end;

  TGpHTMLOptGroupElement = class(TGpElement)
  private
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
    function GetLabel: string;
    procedure SetLabel(const AValue: string);
  public
    property Disabled: Boolean read GetDisabled write SetDisabled;
    property &Label: string read GetLabel write SetLabel;
    function GetRenderedLabel: string;
    property RenderedLabel: string read GetRenderedLabel;
  end;

  TGpHTMLOutputElement = class(TGpElement)
  private
    FValue: string;
    FValueDirty: Boolean;
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetDefaultValue: string;
    procedure SetDefaultValue(const AValue: string);
    function GetName: string;
    procedure SetName(const AValue: string);
  public
    property Name: string read GetName write SetName; // content attribute (51); shadows TGpNode.Name
    property Value: string read GetValue write SetValue;
    property DefaultValue: string read GetDefaultValue write SetDefaultValue;
    function GetHtmlFor: TObject;
    property HtmlFor: TObject read GetHtmlFor;
    function GetForm: TGpElement;
    property Form: TGpElement read GetForm;
    function GetType: string;
    property &Type: string read GetType;
    function GetWillValidate: Boolean;
    property WillValidate: Boolean read GetWillValidate;
    function GetValidity: TObject;
    property Validity: TObject read GetValidity;
    function GetValidationMessage: string;
    property ValidationMessage: string read GetValidationMessage;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    procedure SetCustomValidity(AError: string);
  end;

  TGpHTMLParagraphElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
  end;

  TGpHTMLParamElement = class(TGpElement)
  private
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetValueType: string;
    procedure SetValueType(const AValue: string);
  public
    property Value: string read GetValue write SetValue;
    property &Type: string read GetType write SetType;
    property ValueType: string read GetValueType write SetValueType;
  end;

  TGpHTMLPictureElement = class(TGpElement);

  TGpHTMLPreElement = class(TGpElement)
  private
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
  public
    property Width: Integer read GetWidth write SetWidth;
  end;

  TGpHTMLProgressElement = class(TGpElement)
  private
    function GetValue: Double;
    procedure SetValue(const AValue: Double);
    function GetMax: Double;
    procedure SetMax(const AValue: Double);
    function GetPosition: Double;
  public
    property Value: Double read GetValue write SetValue;
    property Max: Double read GetMax write SetMax;
    property Position: Double read GetPosition;
    function GetLabels: TGpNodeList;
    property Labels: TGpNodeList read GetLabels;
  end;

  TGpHTMLQuoteElement = class(TGpElement)
  private
    function GetCite: string;
    procedure SetCite(const AValue: string);
  public
    property Cite: string read GetCite write SetCite;
  end;

  TGpHTMLScriptElement = class(TGpElement)
  private
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetNoModule: Boolean;
    procedure SetNoModule(const AValue: Boolean);
    function GetCharset: string;
    procedure SetCharset(const AValue: string);
    function GetAsync: Boolean;
    procedure SetAsync(const AValue: Boolean);
    function GetDefer: Boolean;
    procedure SetDefer(const AValue: Boolean);
    function GetCrossOrigin: string;
    procedure SetCrossOrigin(const AValue: string);
    function GetReferrerPolicy: string;
    procedure SetReferrerPolicy(const AValue: string);
    function GetText: string;
    procedure SetText(const AValue: string);
    function GetFetchPriority: string;
    procedure SetFetchPriority(const AValue: string);
    function GetEvent: string;
    procedure SetEvent(const AValue: string);
    function GetHtmlFor: string;
    procedure SetHtmlFor(const AValue: string);
    function GetIntegrity: string;
    procedure SetIntegrity(const AValue: string);
  public
    property Src: string read GetSrc write SetSrc;
    property &Type: string read GetType write SetType;
    property NoModule: Boolean read GetNoModule write SetNoModule;
    property Charset: string read GetCharset write SetCharset;
    property Async: Boolean read GetAsync write SetAsync;
    property Defer: Boolean read GetDefer write SetDefer;
    property CrossOrigin: string read GetCrossOrigin write SetCrossOrigin;
    property ReferrerPolicy: string read GetReferrerPolicy write SetReferrerPolicy;
    property Text: string read GetText write SetText;
    property FetchPriority: string read GetFetchPriority write SetFetchPriority;
    property Event: string read GetEvent write SetEvent;
    property HtmlFor: string read GetHtmlFor write SetHtmlFor;
    property Integrity: string read GetIntegrity write SetIntegrity;
    function GetBlocking: TObject;
    property Blocking: TObject read GetBlocking;
    function GetInnerText: string;
    procedure SetInnerText(const AValue: string);
    property InnerText: string read GetInnerText write SetInnerText;
    function Supports(AType: string): Boolean;
  end;

  TGpHTMLSelectedContentElement = class(TGpElement);

  TGpHTMLSlotElement = class(TGpElement)
  private
    function GetSlotName: string;
    procedure SetSlotName(const AValue: string);
  public
    property SlotName: string read GetSlotName write SetSlotName;
  end;

  TGpHTMLSourceElement = class(TGpElement)
  private
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetSrcset: string;
    procedure SetSrcset(const AValue: string);
    function GetSizes: string;
    procedure SetSizes(const AValue: string);
    function GetMedia: string;
    procedure SetMedia(const AValue: string);
    function GetWidth: Integer;
    procedure SetWidth(const AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(const AValue: Integer);
  public
    property Src: string read GetSrc write SetSrc;
    property &Type: string read GetType write SetType;
    property Srcset: string read GetSrcset write SetSrcset;
    property Sizes: string read GetSizes write SetSizes;
    property Media: string read GetMedia write SetMedia;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
  end;

  TGpHTMLSpanElement = class(TGpElement);

  TGpHTMLStyleElement = class(TGpElement)
  private
    function GetMedia: string;
    procedure SetMedia(const AValue: string);
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetDisabled: Boolean;
    procedure SetDisabled(const AValue: Boolean);
  public
    // LinkStyle (W2): the parsed sheet (TGpCssStyleSheet, document-owned)
    // while connected to a document, else nil.
    function GetSheet: TObject;
    property Sheet: TObject read GetSheet;
    property Media: string read GetMedia write SetMedia;
    property &Type: string read GetType write SetType;
    property Disabled: Boolean read GetDisabled write SetDisabled;
    function GetBlocking: TObject;
    property Blocking: TObject read GetBlocking;
    procedure SetDevtoolsAsTriggeringPrincipal;
  end;

  TGpHTMLTableCaptionElement = class;


  TGpHTMLTableElement = class(TGpElement)
  private
    FTHead: TGpHTMLTableSectionElement;
    FTFoot: TGpHTMLTableSectionElement;
    function GetCaption: TGpHTMLTableCaptionElement;
    procedure SetCaption(const AValue: TGpHTMLTableCaptionElement);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetBorder: string;
    procedure SetBorder(const AValue: string);
    function GetFrame: string;
    procedure SetFrame(const AValue: string);
    function GetRules: string;
    procedure SetRules(const AValue: string);
    function GetSummary: string;
    procedure SetSummary(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    function GetBgColor: string;
    procedure SetBgColor(const AValue: string);
    function GetCellPadding: string;
    procedure SetCellPadding(const AValue: string);
    function GetCellSpacing: string;
    procedure SetCellSpacing(const AValue: string);
  public
    property Caption: TGpHTMLTableCaptionElement read GetCaption write SetCaption;
    property Align: string read GetAlign write SetAlign;
    property Border: string read GetBorder write SetBorder;
    property Frame: string read GetFrame write SetFrame;
    property Rules: string read GetRules write SetRules;
    property Summary: string read GetSummary write SetSummary;
    property Width: string read GetWidth write SetWidth;
    property BgColor: string read GetBgColor write SetBgColor;
    property CellPadding: string read GetCellPadding write SetCellPadding;
    property CellSpacing: string read GetCellSpacing write SetCellSpacing;
    function GetTHead: TGpHTMLTableSectionElement;
    procedure SetTHead(const AValue: TGpHTMLTableSectionElement);
    property THead: TGpHTMLTableSectionElement read GetTHead write SetTHead;
    function GetTFoot: TGpHTMLTableSectionElement;
    procedure SetTFoot(const AValue: TGpHTMLTableSectionElement);
    property TFoot: TGpHTMLTableSectionElement read GetTFoot write SetTFoot;
    function GetTBodies: TGpHTMLCollection;
    property TBodies: TGpHTMLCollection read GetTBodies;
    function GetRows: TGpHTMLCollection;
    property Rows: TGpHTMLCollection read GetRows;
    function CreateCaption: TGpElement;
    procedure DeleteCaption;
    function CreateTHead: TGpElement;
    procedure DeleteTHead;
    function CreateTFoot: TGpElement;
    procedure DeleteTFoot;
    function CreateTBody: TGpElement;
    function InsertRow(AIndex: Integer = -1): TGpElement;
    procedure DeleteRow(AIndex: Integer);
  end;

  TGpHTMLTableCaptionElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
  end;

  TGpHTMLTableCellElement = class(TGpElement)
  private
    function GetColSpan: Integer;
    procedure SetColSpan(const AValue: Integer);
    function GetRowSpan: Integer;
    procedure SetRowSpan(const AValue: Integer);
    function GetHeaders: string;
    procedure SetHeaders(const AValue: string);
    function GetAbbr: string;
    procedure SetAbbr(const AValue: string);
    function GetScope: string;
    procedure SetScope(const AValue: string);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetAxis: string;
    procedure SetAxis(const AValue: string);
    function GetHeight: string;
    procedure SetHeight(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
    function GetCh: string;
    procedure SetCh(const AValue: string);
    function GetChOff: string;
    procedure SetChOff(const AValue: string);
    function GetVAlign: string;
    procedure SetVAlign(const AValue: string);
    function GetBgColor: string;
    procedure SetBgColor(const AValue: string);
    function GetNoWrap: Boolean;
    procedure SetNoWrap(const AValue: Boolean);
  public
    property ColSpan: Integer read GetColSpan write SetColSpan;
    property RowSpan: Integer read GetRowSpan write SetRowSpan;
    property Headers: string read GetHeaders write SetHeaders;
    property Abbr: string read GetAbbr write SetAbbr;
    property Scope: string read GetScope write SetScope;
    property Align: string read GetAlign write SetAlign;
    property Axis: string read GetAxis write SetAxis;
    property Height: string read GetHeight write SetHeight;
    property Width: string read GetWidth write SetWidth;
    property Ch: string read GetCh write SetCh;
    property ChOff: string read GetChOff write SetChOff;
    property VAlign: string read GetVAlign write SetVAlign;
    property BgColor: string read GetBgColor write SetBgColor;
    property NoWrap: Boolean read GetNoWrap write SetNoWrap;
    function GetCellIndex: Integer;
  public
    property CellIndex: Integer read GetCellIndex;
  end;

  TGpHTMLTableColElement = class(TGpElement)
  private
    function GetSpan: Integer;
    procedure SetSpan(const AValue: Integer);
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetCh: string;
    procedure SetCh(const AValue: string);
    function GetChOff: string;
    procedure SetChOff(const AValue: string);
    function GetVAlign: string;
    procedure SetVAlign(const AValue: string);
    function GetWidth: string;
    procedure SetWidth(const AValue: string);
  public
    property Span: Integer read GetSpan write SetSpan;
    property Align: string read GetAlign write SetAlign;
    property Ch: string read GetCh write SetCh;
    property ChOff: string read GetChOff write SetChOff;
    property VAlign: string read GetVAlign write SetVAlign;
    property Width: string read GetWidth write SetWidth;
  end;

  TGpHTMLTableRowElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetCh: string;
    procedure SetCh(const AValue: string);
    function GetChOff: string;
    procedure SetChOff(const AValue: string);
    function GetVAlign: string;
    procedure SetVAlign(const AValue: string);
    function GetBgColor: string;
    procedure SetBgColor(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
    property Ch: string read GetCh write SetCh;
    property ChOff: string read GetChOff write SetChOff;
    property VAlign: string read GetVAlign write SetVAlign;
    property BgColor: string read GetBgColor write SetBgColor;
    function GetCells: TGpHTMLCollection;
    property Cells: TGpHTMLCollection read GetCells;
    function InsertCell(AIndex: Integer = -1): TGpElement;
    procedure DeleteCell(AIndex: Integer);
    function GetRowIndex: Integer;
    function GetSectionRowIndex: Integer;
  public
    property RowIndex: Integer read GetRowIndex;
    property SectionRowIndex: Integer read GetSectionRowIndex;
  end;

  TGpHTMLTableSectionElement = class(TGpElement)
  private
    function GetAlign: string;
    procedure SetAlign(const AValue: string);
    function GetCh: string;
    procedure SetCh(const AValue: string);
    function GetChOff: string;
    procedure SetChOff(const AValue: string);
    function GetVAlign: string;
    procedure SetVAlign(const AValue: string);
  public
    property Align: string read GetAlign write SetAlign;
    property Ch: string read GetCh write SetCh;
    property ChOff: string read GetChOff write SetChOff;
    property VAlign: string read GetVAlign write SetVAlign;
    function GetRows: TGpHTMLCollection;
    property Rows: TGpHTMLCollection read GetRows;
    function InsertRow(AIndex: Integer = -1): TGpElement;
    procedure DeleteRow(AIndex: Integer);
  end;

  TGpHTMLTimeElement = class(TGpElement)
  private
    function GetDateTime: string;
    procedure SetDateTime(const AValue: string);
  public
    property DateTime: string read GetDateTime write SetDateTime;
  end;

  TGpHTMLTitleElement = class(TGpElement)
  private
    function GetText: string;
    procedure SetText(const AValue: string);
  public
    property Text: string read GetText write SetText;
  end;

  TGpHTMLTrackElement = class(TGpElement)
  private
    function GetKind: string;
    procedure SetKind(const AValue: string);
    function GetSrc: string;
    procedure SetSrc(const AValue: string);
    function GetSrcLang: string;
    procedure SetSrcLang(const AValue: string);
    function GetLabel: string;
    procedure SetLabel(const AValue: string);
    function GetDefault: Boolean;
    procedure SetDefault(const AValue: Boolean);
  public
    property Kind: string read GetKind write SetKind;
    property Src: string read GetSrc write SetSrc;
    property SrcLang: string read GetSrcLang write SetSrcLang;
    property &Label: string read GetLabel write SetLabel;
    property &Default: Boolean read GetDefault write SetDefault;
    function GetReadyState: Integer;
    property ReadyState: Integer read GetReadyState;
    function GetTrack: TObject;
    property Track: TObject read GetTrack;
  end;

  TGpHTMLUListElement = class(TGpElement)
  private
    function GetType: string;
    procedure SetType(const AValue: string);
    function GetCompact: Boolean;
    procedure SetCompact(const AValue: Boolean);
  public
    property &Type: string read GetType write SetType;
    property Compact: Boolean read GetCompact write SetCompact;
  end;

  TGpHTMLUnknownElement = class(TGpElement);

  // WebIDL HTMLTemplateElement maps onto the existing TGpTemplateElement
  // (step 24); the alias keeps the WebIDL name available.
  TGpHTMLTemplateElement = TGpTemplateElement;

  // HTMLOptionsCollection (W1): live option list of a select; Length,
  // SelectedIndex, Add and Remove act on the select. Caller-owned; must not
  // outlive the select.
  TGpHTMLOptionsCollection = class(TGpHTMLCollection)
  private
    FSelect: TGpHTMLSelectElement; // non-owning
    function GetOptionsLength: Integer;
    procedure SetOptionsLength(const AValue: Integer);
    function GetSelectedIndex: Integer;
    procedure SetSelectedIndex(const AValue: Integer);
  public
    constructor Create(ASelect: TGpHTMLSelectElement);
    // Inserts AElement (option/optgroup) before ABefore (a child of the
    // select) or appends it; ignored for other element kinds.
    procedure Add(AElement: TGpElement; ABefore: TGpElement = nil);
    procedure Remove(AIndex: Integer); // removes and disposes of the option
    property Length: Integer read GetOptionsLength write SetOptionsLength;
    property SelectedIndex: Integer read GetSelectedIndex write SetSelectedIndex;
  end;

  // RadioNodeList (W1): fixed list of elements sharing a name in a form;
  // Value is the checked radio button's value. Caller-owned.
  TGpRadioNodeList = class
  private
    FItems: TGpElementList;
    function GetLength: Integer;
    function GetValue: string;
    procedure SetValue(const AValue: string);
  public
    constructor Create(const AItems: TGpElementList);
    function Item(AIndex: Integer): TGpElement; // nil out of range
    property Length: Integer read GetLength;
    property Value: string read GetValue write SetValue;
  end;

  // HTMLFormControlsCollection (W1): the form's listed controls (button,
  // fieldset, input except type=image, object, output, select, textarea)
  // among its descendants (form-owner via the `form` attribute is staged).
  // Form-owned. NamedItem returns the first match; NamedItems returns all
  // matches as a caller-owned RadioNodeList.
  TGpHTMLFormControlsCollection = class(TGpHTMLCollection)
  public
    constructor Create(AForm: TGpElement);
    function NamedItems(const AName: string): TGpRadioNodeList;
  end;

// Tag factory (26.b/26.d): creates the TGpHTML* subclass instance for an
// HTML-namespace tag name, or nil when no specific class applies (the
// caller falls back to a plain TGpElement). Never returns nil for a known
// HTML tag name without a hyphen (unknown elements included).
function GpCreateHtmlElementForTag(const ATagName: string;
  const ANamespaceURI: string = ''): TGpElement;

// Simulated user editing (51): sets an input/textarea value as if typed
// (caret to end, pending-change marked) and fires an `input` event;
// the matching `change` fires on blur. No-op for other elements.
procedure GpUserEditControl(AElement: TGpElement; const ANewValue: string);
// Simulated user selection change (51): sets a select's SelectedIndex
// and fires `input` then `change`. False when AIndex is out of range.
function GpUserSelectOption(ASelect: TGpElement; AIndex: Integer): Boolean;

// Frame browsing-context attachment (49). AContext is the owning
// TGpBrowsingContext (stored as TObject to avoid a unit cycle);
// ADocument is its current document. Detach clears all three slots.
// The frame element must not be freed while attached.
procedure GpAttachFrameContext(AElement: TGpElement; AContext: TObject; ADocument: TGpDocument;
  const ALoadHook: TGpFrameLoadHook; const ADestroyHook: TProc = nil);
procedure GpDetachFrameContext(AElement: TGpElement);
procedure GpSetFrameContentDocument(AElement: TGpElement; ADocument: TGpDocument);
function GpFrameContentDocument(AElement: TGpElement): TGpDocument;
function GpFrameContextObject(AElement: TGpElement): TObject;

implementation

uses
  Gp.Url, // resolved href/src reflection
  System.Generics.Collections, // TList for listed-element walks (51)
  System.Math, // Min/Max clamping (51)
  System.StrUtils, // IfThen (51)
  System.RegularExpressions; // :valid pattern constraint (31.a)

function HtmlAsciiLower(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

function ReflectString(const AElement: TGpElement; const AAttr: string): string;
begin
  Result := AElement.GetAttributeOrDefault(AAttr, '');
end;

procedure ReflectSetString(const AElement: TGpElement; const AAttr, AValue: string);
begin
  AElement.SetAttribute(AAttr, AValue);
end;

function ReflectBoolAttr(const AElement: TGpElement; const AAttr: string): Boolean;
begin
  Result := AElement.HasAttribute(AAttr);
end;

procedure ReflectSetBoolAttr(const AElement: TGpElement; const AAttr: string; const AValue: Boolean);
begin
  if AValue then
    AElement.SetAttribute(AAttr, '')
  else
    AElement.RemoveAttribute(AAttr);
end;

function ReflectLongAttr(const AElement: TGpElement; const AAttr: string;
  const ADefault: Integer): Integer;
var
  Raw: string;
begin
  Raw := Trim(AElement.GetAttributeOrDefault(AAttr, ''));
  if (Raw = '') or not TryStrToInt(Raw, Result) then
    Result := ADefault;
end;

procedure ReflectSetLongAttr(const AElement: TGpElement; const AAttr: string;
  const AValue: Integer);
begin
  AElement.SetAttribute(AAttr, IntToStr(AValue));
end;

function InvariantFloatSettings: TFormatSettings;
begin
  Result := Default(TFormatSettings);
  Result.DecimalSeparator := '.';
  Result.ListSeparator := ',';
end;

function ReflectDoubleAttr(const AElement: TGpElement; const AAttr: string;
  const ADefault: Double): Double;
var
  Raw: string;
begin
  Raw := Trim(AElement.GetAttributeOrDefault(AAttr, ''));
  if (Raw = '') or not TryStrToFloat(Raw, Result, InvariantFloatSettings) then
    Result := ADefault;
end;

procedure ReflectSetDoubleAttr(const AElement: TGpElement; const AAttr: string;
  const AValue: Double);
begin
  AElement.SetAttribute(AAttr, FloatToStr(AValue, InvariantFloatSettings));
end;

// Reflected URL attributes (href/src): the serialized parsed URL resolved
// against the document base URL; the raw attribute value when resolution
// fails; '' when the attribute is absent.
function ResolvedURLAttr(const AElement: TGpElement; const AAttr: string): string;
var
  Doc: TGpDocument;
  Base: TGpUrl;
  Resolved: TGpUrl;
begin
  if not AElement.HasAttribute(AAttr) then
    Exit('');
  Result := AElement.GetAttributeOrDefault(AAttr, '');
  Doc := AElement.OwnerDocument;
  if Doc = nil then
    Exit;
  if not TGpUrl.TryParse(Doc.BaseURI, Base) then
    Exit;
  if TGpUrl.TryResolve(Base, Result, Resolved) then
    Result := Resolved.Serialize;
end;


const
  GpWindowEventHandlerTypes: array[0..19] of string = (
    'afterprint',
    'beforeprint',
    'beforeunload',
    'hashchange',
    'languagechange',
    'message',
    'messageerror',
    'offline',
    'online',
    'pagehide',
    'pagereveal',
    'pageshow',
    'pageswap',
    'popstate',
    'rejectionhandled',
    'storage',
    'unhandledrejection',
    'unload',
    'gamepadconnected',
    'gamepaddisconnected'
  );

  // Window-reflecting body element event handler set (HTML).
  GpWindowReflectingTypes: array[0..5] of string = ('blur', 'error', 'focus', 'load', 'resize', 'scroll');

// ---------- W3: WindowEventHandlers on body / frameset ----------

function WindowTargetOf(E: TGpElement): TGpEventTarget;
begin
  if E.OwnerDocument <> nil then
    Result := E.OwnerDocument.WindowTarget
  else
    Result := nil;
end;

function IsWindowReflecting(AIndex: Integer): Boolean;
begin
  for var T in GpWindowReflectingTypes do
    if T = GpEventHandlerTypes[AIndex] then
      Exit(True);
  Result := False;
end;

function TGpHTMLBodyElement.GetWindowHandlerAt(AIndex: Integer): TGpEventHandler;
begin
  if WindowTargetOf(Self) = nil then
    Exit(nil);
  Result := WindowTargetOf(Self).GetEventHandler(GpWindowEventHandlerTypes[AIndex]);
end;

procedure TGpHTMLBodyElement.SetWindowHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
begin
  if WindowTargetOf(Self) <> nil then
    WindowTargetOf(Self).SetEventHandler(GpWindowEventHandlerTypes[AIndex], AValue);
end;

function TGpHTMLBodyElement.GetHandlerAt(AIndex: Integer): TGpEventHandler;
begin
  if not IsWindowReflecting(AIndex) then
    Exit(inherited GetHandlerAt(AIndex));
  if WindowTargetOf(Self) = nil then
    Exit(nil);
  Result := WindowTargetOf(Self).GetEventHandler(GpEventHandlerTypes[AIndex]);
end;

procedure TGpHTMLBodyElement.SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
begin
  if not IsWindowReflecting(AIndex) then
    inherited SetHandlerAt(AIndex, AValue)
  else if WindowTargetOf(Self) <> nil then
    WindowTargetOf(Self).SetEventHandler(GpEventHandlerTypes[AIndex], AValue);
end;

function TGpHTMLFrameSetElement.GetWindowHandlerAt(AIndex: Integer): TGpEventHandler;
begin
  if WindowTargetOf(Self) = nil then
    Exit(nil);
  Result := WindowTargetOf(Self).GetEventHandler(GpWindowEventHandlerTypes[AIndex]);
end;

procedure TGpHTMLFrameSetElement.SetWindowHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
begin
  if WindowTargetOf(Self) <> nil then
    WindowTargetOf(Self).SetEventHandler(GpWindowEventHandlerTypes[AIndex], AValue);
end;

function TGpHTMLFrameSetElement.GetHandlerAt(AIndex: Integer): TGpEventHandler;
begin
  if not IsWindowReflecting(AIndex) then
    Exit(inherited GetHandlerAt(AIndex));
  if WindowTargetOf(Self) = nil then
    Exit(nil);
  Result := WindowTargetOf(Self).GetEventHandler(GpEventHandlerTypes[AIndex]);
end;

procedure TGpHTMLFrameSetElement.SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
begin
  if not IsWindowReflecting(AIndex) then
    inherited SetHandlerAt(AIndex, AValue)
  else if WindowTargetOf(Self) <> nil then
    WindowTargetOf(Self).SetEventHandler(GpEventHandlerTypes[AIndex], AValue);
end;

// ---------- W2: PopoverInvokerElement, LinkStyle ----------

function PopoverTargetOf(E: TGpElement): TGpElement;
var
  Id: string;
  Root: TGpNode;
begin
  Id := E.GetAttributeOrDefault('popovertarget', '');
  if Id = '' then
    Exit(nil);
  Root := E.GetRootNode;
  if Root is TGpDocument then
    Result := TGpDocument(Root).GetElementById(Id)
  else if Root is TGpDocumentFragment then
    Result := TGpDocumentFragment(Root).GetElementById(Id)
  else if (Root is TGpElement) and (TGpElement(Root).Id = Id) then
    Result := TGpElement(Root)
  else if Root is TGpElement then
    Result := TGpElement(Root).QuerySelector('[id="' + Id.Replace('"', '\"') + '"]')
  else
    Result := nil;
end;

procedure SetPopoverTargetOf(E: TGpElement; const AValue: TGpElement);
begin
  if AValue = nil then
    E.RemoveAttribute('popovertarget')
  else if AValue.Id <> '' then
    E.SetAttribute('popovertarget', AValue.Id);
end;

function PopoverActionOf(E: TGpElement): string;
begin
  Result := LowerCase(E.GetAttributeOrDefault('popovertargetaction', ''));
  if (Result <> 'show') and (Result <> 'hide') then
    Result := 'toggle';
end;

function TGpHTMLButtonElement.GetPopoverTargetElement: TGpElement;
begin
  Result := PopoverTargetOf(Self);
end;

procedure TGpHTMLButtonElement.SetPopoverTargetElement(const AValue: TGpElement);
begin
  SetPopoverTargetOf(Self, AValue);
end;

function TGpHTMLButtonElement.GetPopoverTargetAction: string;
begin
  Result := PopoverActionOf(Self);
end;

procedure TGpHTMLButtonElement.SetPopoverTargetAction(const AValue: string);
begin
  SetAttribute('popovertargetaction', AValue);
end;

function TGpHTMLInputElement.GetPopoverTargetElement: TGpElement;
begin
  Result := PopoverTargetOf(Self);
end;

procedure TGpHTMLInputElement.SetPopoverTargetElement(const AValue: TGpElement);
begin
  SetPopoverTargetOf(Self, AValue);
end;

function TGpHTMLInputElement.GetPopoverTargetAction: string;
begin
  Result := PopoverActionOf(Self);
end;

procedure TGpHTMLInputElement.SetPopoverTargetAction(const AValue: string);
begin
  SetAttribute('popovertargetaction', AValue);
end;

function TGpHTMLLinkElement.GetSheet: TObject;
var
  D: TGpDocument;
begin
  // Loaded by the load pipeline (50); nil until then (or when disconnected).
  Result := nil;
  D := OwnerDocument;
  if D <> nil then
    Result := D.SheetForElement(Self);
end;

function TGpHTMLStyleElement.GetSheet: TObject;
var
  D: TGpDocument;
begin
  D := OwnerDocument;
  if (D = nil) or (GetRootNode <> D) then
    Exit(nil);
  Result := D.SheetForElement(Self);
end;

// ---------- W1: collections, HyperlinkElementUtils ----------

procedure SelectAddOption(ASelect: TGpHTMLSelectElement; AElement, ABefore: TGpElement);
begin
  if not ((AElement is TGpHTMLOptionElement) or (AElement is TGpHTMLOptGroupElement)) then
    Exit;
  if (ABefore <> nil) and (ABefore.Parent <> nil) then
    ABefore.Parent.InsertBefore(AElement, ABefore)
  else
    ASelect.AppendChild(AElement);
end;

constructor TGpHTMLOptionsCollection.Create(ASelect: TGpHTMLSelectElement);
begin
  inherited CreateByTagName(ASelect, 'option');
  FSelect := ASelect;
end;

function TGpHTMLOptionsCollection.GetOptionsLength: Integer;
begin
  Result := FSelect.Length;
end;

procedure TGpHTMLOptionsCollection.SetOptionsLength(const AValue: Integer);
begin
  FSelect.Length := AValue;
end;

function TGpHTMLOptionsCollection.GetSelectedIndex: Integer;
begin
  Result := FSelect.SelectedIndex;
end;

procedure TGpHTMLOptionsCollection.SetSelectedIndex(const AValue: Integer);
begin
  FSelect.SelectedIndex := AValue;
end;

procedure TGpHTMLOptionsCollection.Add(AElement: TGpElement; ABefore: TGpElement);
begin
  SelectAddOption(FSelect, AElement, ABefore);
end;

procedure TGpHTMLOptionsCollection.Remove(AIndex: Integer);
var
  O: TGpElement;
begin
  O := FSelect.Item(AIndex);
  if (O <> nil) and (O.Parent <> nil) then
    O.Parent.DiscardChild(O);
end;

constructor TGpRadioNodeList.Create(const AItems: TGpElementList);
begin
  inherited Create;
  FItems := Copy(AItems);
end;

function TGpRadioNodeList.GetLength: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpRadioNodeList.Item(AIndex: Integer): TGpElement;
begin
  if (AIndex < 0) or (AIndex > High(FItems)) then
    Exit(nil);
  Result := FItems[AIndex];
end;

function IsRadioInput(E: TGpElement): Boolean;
begin
  Result := (E is TGpHTMLInputElement) and SameText(TGpHTMLInputElement(E).&Type, 'radio');
end;

function TGpRadioNodeList.GetValue: string;
begin
  for var E in FItems do
    if IsRadioInput(E) and TGpHTMLInputElement(E).Checked then
      Exit(E.GetAttributeOrDefault('value', 'on'));
  Result := '';
end;

procedure TGpRadioNodeList.SetValue(const AValue: string);
begin
  for var E in FItems do
    if IsRadioInput(E) and (E.GetAttributeOrDefault('value', 'on') = AValue) then
    begin
      TGpHTMLInputElement(E).Checked := True;
      Exit;
    end;
end;

function IsListedFormControl(E: TGpElement): Boolean;
var
  L: string;
begin
  if (E.NamespaceURI <> '') and (E.NamespaceURI <> 'http://www.w3.org/1999/xhtml') then
    Exit(False);
  L := LowerCase(E.LocalName);
  if L = 'input' then
    Exit(not SameText(E.GetAttributeOrDefault('type', ''), 'image'));
  Result := (L = 'button') or (L = 'fieldset') or (L = 'object') or (L = 'output') or
    (L = 'select') or (L = 'textarea');
end;

constructor TGpHTMLFormControlsCollection.Create(AForm: TGpElement);
begin
  inherited CreateByPredicate(AForm, IsListedFormControl);
end;

function TGpHTMLFormControlsCollection.NamedItems(const AName: string): TGpRadioNodeList;
var
  L: TGpElementList;
begin
  L := nil;
  for var I := 0 to Length - 1 do
    if (AName <> '') and ((Item(I).Id = AName) or (Item(I).GetAttributeOrDefault('name', '') = AName)) then
    begin
      SetLength(L, System.Length(L) + 1);
      L[High(L)] := Item(I);
    end;
  Result := TGpRadioNodeList.Create(L);
end;

destructor TGpHTMLFormElement.Destroy;
begin
  FElementsColl.Free;
  inherited Destroy;
end;

// HyperlinkElementUtils part index: 0 origin, 1 protocol, 2 username,
// 3 password, 4 host, 5 hostname, 6 port, 7 pathname, 8 search, 9 hash;
// 10 hreflang and 11 type are plain reflections.
function HyperlinkGetPart(E: TGpElement; AIndex: Integer): string;
var
  U: TGpUrl;
begin
  if AIndex = 10 then
    Exit(E.GetAttributeOrDefault('hreflang', ''));
  if AIndex = 11 then
    Exit(E.GetAttributeOrDefault('type', ''));
  if not E.HasAttribute('href') or not TGpUrl.TryParse(ResolvedURLAttr(E, 'href'), U) then
  begin
    if AIndex = 1 then
      Exit(':');
    Exit('');
  end;
  case AIndex of
    0: Result := U.OriginString;
    1: Result := U.Scheme + ':';
    2: Result := U.User;
    3: Result := U.Password;
    4: if U.HasPort then Result := U.Host + ':' + IntToStr(U.Port) else Result := U.Host;
    5: Result := U.HostName;
    6: if U.HasPort then Result := IntToStr(U.Port) else Result := '';
    7: if U.CannotBeABase then Result := U.Opaque else Result := U.Path;
    8: if U.Query = '' then Result := '' else Result := '?' + U.Query;
    9: if U.Fragment = '' then Result := '' else Result := '#' + U.Fragment;
  else
    Result := '';
  end;
end;

procedure HyperlinkSetPart(E: TGpElement; AIndex: Integer; const AValue: string);
var
  U, NewUrl: TGpUrl;
  Scheme, User, Pass, Host, Port, Path, Query, Frag, V, S: string;
  P: Integer;
begin
  if AIndex = 10 then
  begin
    E.SetAttribute('hreflang', AValue);
    Exit;
  end;
  if AIndex = 11 then
  begin
    E.SetAttribute('type', AValue);
    Exit;
  end;
  if not E.HasAttribute('href') or not TGpUrl.TryParse(ResolvedURLAttr(E, 'href'), U) then
    Exit; // null URL: no-op
  if U.CannotBeABase and (AIndex <> 9) then
    Exit;
  Scheme := U.Scheme;
  User := U.User;
  Pass := U.Password;
  Host := U.Host;
  if U.HasPort then Port := IntToStr(U.Port) else Port := '';
  Path := U.Path;
  Query := U.Query;
  Frag := U.Fragment;
  V := AValue;
  case AIndex of
    1: begin
         P := Pos(':', V);
         if P > 0 then
           V := Copy(V, 1, P - 1);
         Scheme := LowerCase(V);
       end;
    2: User := V;
    3: Pass := V;
    4: begin
         P := LastDelimiter(':', V);
         if (P > 0) and (Pos(']', Copy(V, P, MaxInt)) = 0) then
         begin
           Host := Copy(V, 1, P - 1);
           Port := Copy(V, P + 1, MaxInt);
         end
         else
           Host := V;
       end;
    5: Host := V;
    6: begin
         P := 1;
         while (P <= System.Length(V)) and CharInSet(V[P], ['0'..'9']) do
           Inc(P);
         Port := Copy(V, 1, P - 1);
         if (V <> '') and (Port = '') then
           Exit;
       end;
    7: if (V <> '') and (V[1] <> '/') then Path := '/' + V else Path := V;
    8: if (V <> '') and (V[1] = '?') then Query := Copy(V, 2, MaxInt) else Query := V;
    9: if (V <> '') and (V[1] = '#') then Frag := Copy(V, 2, MaxInt) else Frag := V;
  else
    Exit;
  end;
  if U.CannotBeABase then
    S := Scheme + ':' + U.Opaque
  else
  begin
    S := Scheme + ':';
    if U.HasAuthority or (Host <> '') then
    begin
      S := S + '//';
      if (User <> '') or (Pass <> '') then
      begin
        S := S + User;
        if Pass <> '' then
          S := S + ':' + Pass;
        S := S + '@';
      end;
      S := S + Host;
      if Port <> '' then
        S := S + ':' + Port;
    end;
    S := S + Path;
  end;
  if Query <> '' then
    S := S + '?' + Query;
  if Frag <> '' then
    S := S + '#' + Frag;
  if TGpUrl.TryParse(S, NewUrl) then
    E.SetAttribute('href', NewUrl.Serialize);
end;

function TGpHTMLAnchorElement.GetUrlPart(AIndex: Integer): string;
begin
  Result := HyperlinkGetPart(Self, AIndex);
end;

procedure TGpHTMLAnchorElement.SetUrlPart(AIndex: Integer; const AValue: string);
begin
  HyperlinkSetPart(Self, AIndex, AValue);
end;

function TGpHTMLAreaElement.GetUrlPart(AIndex: Integer): string;
begin
  Result := HyperlinkGetPart(Self, AIndex);
end;

procedure TGpHTMLAreaElement.SetUrlPart(AIndex: Integer; const AValue: string);
begin
  HyperlinkSetPart(Self, AIndex, AValue);
end;


procedure SetReflectedURLAttr(const AElement: TGpElement; const AAttr, AValue: string);
begin
  AElement.SetAttribute(AAttr, AValue);
end;

// 28.e helpers: nearest ancestor <form> (form association is otherwise
// staged; GetForm for input/button uses this) and radio-group uncheck.
function FormOwnerOf(AElement: TGpElement): TGpElement;
var
  N: TGpNode;
begin
  Result := nil;
  if AElement = nil then
    Exit;
  N := AElement.Parent;
  while N <> nil do
  begin
    if (N.Kind = gpNodeElement) and SameText(N.Name, 'form') and
       ((N.NamespaceURI = '') or SameText(N.NamespaceURI, 'http://www.w3.org/1999/xhtml')) then
      Exit(TGpElement(N));
    N := N.Parent;
  end;
end;

procedure UncheckRadioGroupNamesake(ARoot: TGpNode; AExcept: TGpHTMLInputElement; const AName: string);
var
  C: TGpNode;
begin
  if ARoot = nil then
    Exit;
  for C in ARoot.ChildNodes do
  begin
    if (C <> AExcept) and (C is TGpHTMLInputElement) then
    begin
      var Other := TGpHTMLInputElement(C);
      if (Other.&Type = 'radio') and (Other.GetAttributeOrDefault('name', '') = AName) then
        Other.Checked := False;
    end;
    UncheckRadioGroupNamesake(C, AExcept, AName);
  end;
end;

procedure UncheckRadioGroup(AInput: TGpHTMLInputElement);
var
  Name: string;
  R: TGpNode;
begin
  if AInput = nil then
    Exit;
  Name := AInput.GetAttributeOrDefault('name', '');
  if Name = '' then
    Exit;
  R := AInput.Root;
  UncheckRadioGroupNamesake(R, AInput, Name);
end;

function TGpHTMLAnchorElement.GetHref: string;
begin
  Result := ResolvedURLAttr(Self, 'href');
end;

procedure TGpHTMLAnchorElement.ActivationBehavior(AEvent: TGpEvent);
var
  Doc: TGpDocument;
  Href: string;
begin
  // 28.e/49: follow the link through the document's browsing-context
  // hook when present; GpRequestDocumentNavigation falls back to the
  // PendingNavigationUrl sink without one.
  if (AEvent = nil) or (AEvent.&Type <> 'click') then
    Exit;
  Href := GetHref;
  if Href = '' then
    Exit;
  Visited := True; // 31.a: activation puts the link in history
  Doc := OwnerDocument;
  if Doc <> nil then
    GpRequestDocumentNavigation(Doc, Href, Target, Doc.URL);
end;

procedure TGpHTMLAnchorElement.SetHref(const AValue: string);
begin
  SetReflectedURLAttr(Self, 'href', AValue);
end;

function TGpHTMLAnchorElement.GetAnchorText: string;
begin
  Result := TextContent;
end;

procedure TGpHTMLAnchorElement.SetAnchorText(const AValue: string);
begin
  TextContent := AValue;
end;

function TGpHTMLImageElement.GetSrc: string;
begin
  Result := ResolvedURLAttr(Self, 'src');
end;

procedure TGpHTMLImageElement.SetSrc(const AValue: string);
begin
  SetReflectedURLAttr(Self, 'src', AValue);
end;

function TGpHTMLImageElement.GetAlt: string;
begin
  Result := GetAttributeOrDefault('alt', '');
end;

procedure TGpHTMLImageElement.SetAlt(const AValue: string);
begin
  SetAttribute('alt', AValue);
end;

function IsKnownInputType(const AName: string): Boolean;
const
  Known: array[0..21] of string = ('hidden', 'text', 'search', 'tel', 'url', 'email',
    'password', 'date', 'month', 'week', 'time', 'datetime-local', 'number', 'range',
    'color', 'checkbox', 'radio', 'file', 'submit', 'image', 'reset', 'button');
begin
  for var T in Known do
    if T = AName then
      Exit(True);
  Result := False;
end;

function SanitizeInputValue(const AType, AValue: string): string;
var
  Dummy: Double;
begin
  // Staged sanitization: only the number type is validated (valid
  // floating-point or ''); other types pass through unchanged. Parsing is
  // locale-independent: the HTML "valid floating-point number" production
  // uses '.' as the decimal separator only.
  if AType = 'number' then
  begin
    if (AValue <> '') and
      not TryStrToFloat(AValue, Dummy, InvariantFloatSettings) then
      Exit('');
  end;
  Result := AValue;
end;

// Minimal validity helpers for :valid/:invalid (31.a). Constraint
// subset (staged): valueMissing, typeMismatch for email/url, number
// range (min/max), pattern, minlength/maxlength. Date/time/step and
// tooLong/tooShort user-edit distinctions are step 51/W13.
function EmailLooksValid(const V: string): Boolean;
var
  AtPos, I: Integer;
  Domain: string;
begin
  Result := False;
  AtPos := Pos('@', V);
  if (AtPos <= 1) or (AtPos >= Length(V)) then
    Exit;
  if Pos('@', Copy(V, AtPos + 1, MaxInt)) > 0 then
    Exit;
  for I := 1 to Length(V) do
    if V[I] <= ' ' then
      Exit;
  Domain := Copy(V, AtPos + 1, MaxInt);
  if (Domain[1] = '.') or (Domain[High(Domain)] = '.') or (Pos('..', Domain) > 0) then
    Exit;
  Result := True;
end;

function PatternValueMatches(const APattern, V: string): Boolean;
begin
  if APattern = '' then
    Exit(True);
  try
    Result := TRegex.IsMatch(V, '^(?:' + APattern + ')$');
  except
    Result := True; // invalid pattern is ignored (no constraint)
  end;
end;

function LengthConstraintOk(const V: string; AMaxLength, AMinLength: Integer): Boolean;
begin
  Result := True;
  if (AMaxLength >= 0) and (Length(V) > AMaxLength) then
    Exit(False);
  if (AMinLength >= 0) and (Length(V) < AMinLength) then
    Exit(False);
end;

// ---- forms + input helpers (51) ----

function ClampSelection(AValue, AMax: Integer): Integer;
begin
  if AValue < 0 then
    Result := 0
  else if AValue > AMax then
    Result := AMax
  else
    Result := AValue;
end;

function ValidityFlagsValid(const F: TGpValidityStateFlags): Boolean;
begin
  Result := not (F.ValueMissing or F.TypeMismatch or F.PatternMismatch or
    F.TooLong or F.TooShort or F.RangeUnderflow or F.RangeOverflow or
    F.StepMismatch or F.BadInput or F.CustomError);
end;

procedure FireControlInputEvent(AElement: TGpElement; const AData, AInputType: string);
var
  Init: TGpInputEventInit;
  Ev: TGpInputEvent;
begin
  if AElement = nil then
    Exit;
  Init := TGpInputEventInit.Default;
  Init.Bubbles := True;
  Init.Data := AData;
  Init.InputType := AInputType;
  Ev := TGpInputEvent.Create('input', Init);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure FireControlChangeEvent(AElement: TGpElement);
var
  Ev: TGpEvent;
begin
  if AElement = nil then
    Exit;
  Ev := TGpEvent.Create('change', True, False, False);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function InputIsTextLike(const AType: string): Boolean;
begin
  Result := (AType = 'text') or (AType = 'search') or (AType = 'tel') or
    (AType = 'url') or (AType = 'email') or (AType = 'password') or
    (AType = 'number');
end;

// Reads value+caret from an input/textarea; False for other elements.
function EditableParts(AElement: TGpElement; out AValue: string;
  out AStart, AEnd: Integer): Boolean;
begin
  Result := False;
  if AElement is TGpHTMLInputElement then
  begin
    AValue := TGpHTMLInputElement(AElement).Value;
    AStart := TGpHTMLInputElement(AElement).SelectionStart;
    AEnd := TGpHTMLInputElement(AElement).SelectionEnd;
    Result := True;
  end
  else if AElement is TGpHTMLTextAreaElement then
  begin
    AValue := TGpHTMLTextAreaElement(AElement).Value;
    AStart := TGpHTMLTextAreaElement(AElement).SelectionStart;
    AEnd := TGpHTMLTextAreaElement(AElement).SelectionEnd;
    Result := True;
  end;
end;

function EditableIsReadOnly(AElement: TGpElement): Boolean;
begin
  Result := False;
  if AElement is TGpHTMLInputElement then
    Result := TGpHTMLInputElement(AElement).ReadOnly or
      TGpHTMLInputElement(AElement).Disabled;
  if AElement is TGpHTMLTextAreaElement then
    Result := TGpHTMLTextAreaElement(AElement).ReadOnly or
      TGpHTMLTextAreaElement(AElement).Disabled;
end;

procedure EditableSetValue(AElement: TGpElement; const AValue: string;
  AStart, AEnd: Integer);
begin
  if AElement is TGpHTMLInputElement then
  begin
    var I := TGpHTMLInputElement(AElement);
    I.Value := AValue;
    I.FUserEditedSinceFocus := True;
    I.SelectionStart := AStart;
    I.SelectionEnd := AEnd;
  end
  else if AElement is TGpHTMLTextAreaElement then
  begin
    var T := TGpHTMLTextAreaElement(AElement);
    T.Value := AValue;
    T.FUserEditedSinceFocus := True;
    T.SelectionStart := AStart;
    T.SelectionEnd := AEnd;
  end;
end;

function EditableInsertAtCaret(AElement: TGpElement; const AText: string;
  const AInputType: string): Boolean;
var
  V: string;
  S, E: Integer;
begin
  Result := False;
  if (AText = '') or EditableIsReadOnly(AElement) then
    Exit;
  if not EditableParts(AElement, V, S, E) then
    Exit;
  var NewV := Copy(V, 1, S) + AText + Copy(V, E + 1);
  EditableSetValue(AElement, NewV, S + Length(AText), S + Length(AText));
  FireControlInputEvent(AElement, AText, AInputType);
  Result := True;
end;

function EditableDeleteAtCaret(AElement: TGpElement; ABackward: Boolean): Boolean;
var
  V, NewV, IT: string;
  S, E, Caret: Integer;
begin
  Result := False;
  if EditableIsReadOnly(AElement) then
    Exit;
  if not EditableParts(AElement, V, S, E) then
    Exit;
  Caret := S;
  if E > S then
  begin
    NewV := Copy(V, 1, S) + Copy(V, E + 1);
    IT := 'deleteContent';
  end
  else if ABackward and (S > 0) then
  begin
    NewV := Copy(V, 1, S - 1) + Copy(V, S + 1);
    Caret := S - 1;
    IT := 'deleteContentBackward';
  end
  else if (not ABackward) and (S < Length(V)) then
  begin
    NewV := Copy(V, 1, S) + Copy(V, S + 2);
    IT := 'deleteContentForward';
  end
  else
    Exit;
  if IT = 'deleteContent' then
    IT := IfThen(ABackward, 'deleteContentBackward', 'deleteContentForward');
  EditableSetValue(AElement, NewV, Caret, Caret);
  FireControlInputEvent(AElement, '', IT);
  Result := True;
end;

function EditableSelectedText(AElement: TGpElement): string;
var
  V: string;
  S, E: Integer;
begin
  Result := '';
  if EditableParts(AElement, V, S, E) and (E > S) then
    Result := Copy(V, S + 1, E - S);
end;

// 64.b select(): selects the whole value. Inputs apply to the text-like
// types only (Gecko IsSingleLineTextControl); textarea always applies.
// Script-driven: no focus, no input/change events.
procedure EditableSelectAll(AElement: TGpElement);
var
  V: string;
  S, E: Integer;
begin
  if not EditableParts(AElement, V, S, E) then
    Exit;
  if AElement is TGpHTMLInputElement then
  begin
    if not InputIsTextLike(TGpHTMLInputElement(AElement).&Type) then
      Exit;
    TGpHTMLInputElement(AElement).SelectionStart := 0;
    TGpHTMLInputElement(AElement).SelectionEnd := Length(V);
  end
  else if AElement is TGpHTMLTextAreaElement then
  begin
    TGpHTMLTextAreaElement(AElement).SelectionStart := 0;
    TGpHTMLTextAreaElement(AElement).SelectionEnd := Length(V);
  end;
end;

// 64.b setRangeText(): replaces [AStart, AEnd) with AReplacement and moves
// the selection per ASelectionMode (LS 4.10.20; Gecko TextControlState).
// start > end is an IndexSizeError in the spec — staged as a no-op (engine
// convention). Script-driven: no input/change events, no pending-change flag.
procedure EditableSetRangeText(AElement: TGpElement; const AReplacement: string;
  AStart, AEnd: Integer; const ASelectionMode: string);
var
  V: string;
  SelStart, SelEnd, NewEnd, Delta: Integer;
  Mode: string;
begin
  if not EditableParts(AElement, V, SelStart, SelEnd) then
    Exit;
  if AElement is TGpHTMLInputElement then
  begin
    // Gecko SetRangeTextApplies: text/search/tel/url/password only.
    var T := TGpHTMLInputElement(AElement).&Type;
    if not ((T = 'text') or (T = 'search') or (T = 'tel') or (T = 'url') or
      (T = 'password')) then
      Exit;
  end;
  if AStart > AEnd then
    Exit;
  AStart := ClampSelection(AStart, Length(V));
  AEnd := ClampSelection(AEnd, Length(V));
  V := Copy(V, 1, AStart) + AReplacement + Copy(V, AEnd + 1, MaxInt);
  NewEnd := AStart + Length(AReplacement);
  Delta := Length(AReplacement) - (AEnd - AStart);
  Mode := LowerCase(Trim(ASelectionMode));
  if Mode = 'select' then
  begin
    SelStart := AStart;
    SelEnd := NewEnd;
  end
  else if Mode = 'start' then
  begin
    SelStart := AStart;
    SelEnd := AStart;
  end
  else if Mode = 'end' then
  begin
    SelStart := NewEnd;
    SelEnd := NewEnd;
  end
  else // "preserve" (default; unknown tokens staged as preserve)
  begin
    if SelStart > AEnd then
      SelStart := SelStart + Delta
    else if SelStart > AStart then
      SelStart := AStart;
    if SelEnd > AEnd then
      SelEnd := SelEnd + Delta
    else if SelEnd > AStart then
      SelEnd := NewEnd;
  end;
  if AElement is TGpHTMLInputElement then
  begin
    var I := TGpHTMLInputElement(AElement);
    I.Value := V;
    I.SelectionStart := SelStart;
    I.SelectionEnd := SelEnd;
  end
  else if AElement is TGpHTMLTextAreaElement then
  begin
    var T := TGpHTMLTextAreaElement(AElement);
    T.Value := V;
    T.SelectionStart := SelStart;
    T.SelectionEnd := SelEnd;
  end;
end;

// floor(x mod m) for the step grid (Delphi has no real FloorMod; System.Math
// is not in this unit's uses).
function FloorStepMod(Value, Modulus: Double): Double;
var
  Q, F: Double;
begin
  Q := Value / Modulus;
  F := Trunc(Q);
  if Q < F then
    F := F - 1;
  Result := Value - Modulus * F;
end;

// 64.b stepUp/stepDown (LS 4.10.20; Gecko GetValueIfStepped/ApplyStep).
// number/range only — the engine stages date/time as plain strings, so those
// types no-op for now. step="any" cannot be stepped from a script call.
// Script-driven value change: no input/change events.
procedure InputApplyStep(AInput: TGpHTMLInputElement; AN: Integer);
var
  T, StepStr: string;
  Step, Base, Min, Max, Value, ValueBefore, Delta: Double;
  HasMin, HasMax, ValueWasBad: Boolean;
begin
  if AN = 0 then
    Exit;
  T := AInput.&Type;
  if (T <> 'number') and (T <> 'range') then
    Exit;
  StepStr := Trim(AInput.GetAttributeOrDefault('step', ''));
  if SameText(StepStr, 'any') then
    Exit;
  Step := 1;
  if (StepStr <> '') and TryStrToFloat(StepStr, Delta, InvariantFloatSettings) and
    (Delta > 0) then
    Step := Delta;
  Base := 0;
  if TryStrToFloat(AInput.GetAttributeOrDefault('min', ''), Delta,
      InvariantFloatSettings) then
    Base := Delta;
  // Only type=range has default bounds (min 0, max 100).
  HasMin := TryStrToFloat(AInput.GetAttributeOrDefault('min', ''), Min,
    InvariantFloatSettings);
  if not HasMin then
  begin
    Min := 0;
    HasMin := T = 'range';
  end;
  HasMax := TryStrToFloat(AInput.GetAttributeOrDefault('max', ''), Max,
    InvariantFloatSettings);
  if not HasMax then
  begin
    Max := 100;
    HasMax := T = 'range';
  end;
  if HasMax then
  begin
    // Nearest valid value at or below max ("max - floorMod(max - base, step)").
    Max := Max - FloorStepMod(Max - Base, Step);
    if HasMin and (Min > Max) then
      Exit; // no valid stepped value between min and the adjusted max
  end;
  ValueWasBad := not TryStrToFloat(AInput.Value, Value, InvariantFloatSettings);
  if ValueWasBad then
    Value := 0;
  ValueBefore := Value;
  Delta := FloorStepMod(Value - Base, Step);
  if Abs(Delta) > 1e-9 then
  begin
    if AN > 0 then
      Value := Value + (Step - Delta) + Step * (AN - 1)
    else
      Value := Value - Delta + Step * (AN + 1);
  end
  else
    Value := Value + Step * AN;
  if HasMin and (Value < Min) then
  begin
    Value := Min;
    Delta := FloorStepMod(Value - Base, Step);
    if Abs(Delta) > 1e-9 then
      Value := Value + (Step - Delta);
  end;
  if HasMax and (Value > Max) then
  begin
    Value := Max;
    Delta := FloorStepMod(Value - Base, Step);
    if Abs(Delta) > 1e-9 then
      Value := Value - Delta;
  end;
  if not ValueWasBad and
    (((AN > 0) and (Value < ValueBefore)) or ((AN < 0) and (Value > ValueBefore))) then
    Exit; // clamping would move the value the wrong way
  AInput.Value := FloatToStr(Value, InvariantFloatSettings);
end;

function FireClipboardEventOn(AElement: TGpElement; const AType: string;
  ATransfer: TGpDataTransfer): Boolean;
var
  Init: TGpClipboardEventInit;
  Ev: TGpClipboardEvent;
begin
  Init := Default(TGpClipboardEventInit);
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.DataTransfer := ATransfer;
  Ev := TGpClipboardEvent.Create(AType, Init);
  try
    Result := AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

// Shared copy/cut/paste/selectAll implementation (51). The clipboard
// event fires first (cancelable); the default action then moves text
// between the selection and the document clipboard sink.
function EditableExecCommand(AElement: TGpElement; const ACommand: string): Boolean;
var
  Doc: TGpDocument;
  Sink: IGpClipboardSink;
  Transfer: TGpDataTransfer;
  V: string;
  S, E: Integer;
begin
  Result := False;
  Doc := AElement.OwnerDocument;
  if Doc = nil then
    Exit;
  Sink := GpDocumentClipboard(Doc);
  if ACommand = 'selectall' then
  begin
    if not EditableParts(AElement, V, S, E) then
      Exit;
    if AElement is TGpHTMLInputElement then
    begin
      TGpHTMLInputElement(AElement).SelectionStart := 0;
      TGpHTMLInputElement(AElement).SelectionEnd := Length(V);
    end
    else if AElement is TGpHTMLTextAreaElement then
    begin
      TGpHTMLTextAreaElement(AElement).SelectionStart := 0;
      TGpHTMLTextAreaElement(AElement).SelectionEnd := Length(V);
    end
    else
      Exit;
    Exit(True);
  end;
  if (ACommand = 'copy') or (ACommand = 'cut') then
  begin
    if (ACommand = 'cut') and EditableIsReadOnly(AElement) then
      Exit;
    Transfer := TGpDataTransfer.Create;
    try
      Transfer.SetData('text/plain', EditableSelectedText(AElement));
      if not FireClipboardEventOn(AElement, ACommand, Transfer) then
        Exit(False);
      Sink.SetText(Transfer.GetData('text/plain'));
      if ACommand = 'cut' then
      begin
        if not EditableParts(AElement, V, S, E) then
          Exit(False);
        if E > S then
        begin
          EditableSetValue(AElement, Copy(V, 1, S) + Copy(V, E + 1), S, S);
          FireControlInputEvent(AElement, '', 'deleteByCut');
        end;
      end;
      Result := True;
    finally
      Transfer.Free;
    end;
    Exit;
  end;
  if ACommand = 'paste' then
  begin
    if EditableIsReadOnly(AElement) then
      Exit;
    Transfer := TGpDataTransfer.Create;
    try
      Transfer.SetData('text/plain', Sink.GetText);
      if not FireClipboardEventOn(AElement, 'paste', Transfer) then
        Exit(False);
      Result := EditableInsertAtCaret(AElement,
        Transfer.GetData('text/plain'), 'insertFromPaste');
    finally
      Transfer.Free;
    end;
  end;
end;

// Keydown default action for editable controls (51). Returns True when
// the key was handled (text inserted/deleted, or Enter submitted).
function EditableKeyDownDefault(AElement: TGpElement; const AKey: string): Boolean;
var
  IsArea: Boolean;
begin
  Result := False;
  IsArea := AElement is TGpHTMLTextAreaElement;
  if (AElement is TGpHTMLInputElement) and
     not InputIsTextLike(TGpHTMLInputElement(AElement).&Type) then
    Exit;
  if Length(AKey) = 1 then
    Exit(EditableInsertAtCaret(AElement, AKey, 'insertText'));
  if AKey = 'Backspace' then
    Exit(EditableDeleteAtCaret(AElement, True));
  if AKey = 'Delete' then
    Exit(EditableDeleteAtCaret(AElement, False));
  if AKey = 'Enter' then
  begin
    if IsArea then
      Exit(EditableInsertAtCaret(AElement, #10, 'insertParagraph'));
    var F: TGpElement := nil;
    if AElement is TGpHTMLInputElement then
      F := TGpHTMLInputElement(AElement).Form;
    if F is TGpHTMLFormElement then
    begin
      TGpHTMLFormElement(F).RequestSubmit(nil); // implicit submission (51)
      Result := True;
    end;
  end;
end;

function TGpHTMLInputElement.GetInputType: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(GetAttributeOrDefault('type', 'text'));
  if IsKnownInputType(Raw) then
    Result := Raw
  else
    Result := 'text';
end;

procedure TGpHTMLInputElement.SetInputType(const AValue: string);
begin
  SetAttribute('type', AValue);
end;

function TGpHTMLInputElement.GetValue: string;
begin
  if GetInputType = 'file' then
    Exit('');
  if FValueDirty then
    Exit(SanitizeInputValue(GetInputType, FValue));
  Result := SanitizeInputValue(GetInputType, GetAttributeOrDefault('value', ''));
end;

procedure TGpHTMLInputElement.SetValue(const AValue: string);
var
  OldValue: string;
begin
  OldValue := GetValue;
  if GetInputType = 'file' then
  begin
    // Only the empty string is assignable for file inputs (staged).
    if AValue <> '' then
      Exit;
    FValue := '';
    FValueDirty := True;
    Exit;
  end;
  FValue := AValue;
  FValueDirty := True;
  if OldValue <> GetValue then
    NotifyStateChanged;
end;

function TGpHTMLInputElement.GetDefaultValue: string;
begin
  Result := GetAttributeOrDefault('value', '');
end;

procedure TGpHTMLInputElement.SetDefaultValue(const AValue: string);
begin
  SetAttribute('value', AValue);
end;

function TGpHTMLInputElement.GetChecked: Boolean;
begin
  if FCheckedDirty then
    Exit(FChecked);
  Result := HasAttribute('checked');
end;

procedure TGpHTMLInputElement.SetChecked(const AValue: Boolean);
begin
  if (FCheckedDirty and (FChecked = AValue)) or
    (not FCheckedDirty and (HasAttribute('checked') = AValue)) then
    Exit;
  FChecked := AValue;
  FCheckedDirty := True;
  NotifyStateChanged;
end;

function TGpHTMLInputElement.GetDefaultChecked: Boolean;
begin
  Result := HasAttribute('checked');
end;

procedure TGpHTMLInputElement.SetDefaultChecked(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('checked', '')
  else
    RemoveAttribute('checked');
end;

function TGpHTMLInputElement.GetDisabled: Boolean;
begin
  Result := HasAttribute('disabled');
end;

procedure TGpHTMLInputElement.SetDisabled(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('disabled', '')
  else
    RemoveAttribute('disabled');
end;

function TGpHTMLInputElement.GetReadOnly: Boolean;
begin
  Result := HasAttribute('readonly');
end;

procedure TGpHTMLInputElement.SetReadOnly(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('readonly', '')
  else
    RemoveAttribute('readonly');
end;

// ---- selector state (31.a) ----

function TGpHTMLInputElement.IsChecked: Boolean;
var
  T: string;
begin
  T := GetInputType;
  Result := ((T = 'checkbox') or (T = 'radio')) and GetChecked;
end;

function TGpHTMLInputElement.SelectorValue: string;
begin
  Result := GetValue;
end;

function TGpHTMLInputElement.IsValidityCandidate: Boolean;
var
  T: string;
begin
  Result := False;
  if HasAttribute('disabled') then
    Exit;
  T := GetInputType;
  if (T = 'hidden') or (T = 'submit') or (T = 'reset') or (T = 'button') or (T = 'image') then
    Exit;
  if GetReadOnly and ((T = 'text') or (T = 'search') or (T = 'tel') or (T = 'url') or
    (T = 'email') or (T = 'password') or (T = 'number')) then
    Exit;
  Result := True;
end;

function TGpHTMLInputElement.ComputeValidityFlags: TGpValidityStateFlags;
var
  T, V, StepStr: string;
  Num, Bound, Step, Base, Q: Double;
  U: TGpUrl;
begin
  Result := Default(TGpValidityStateFlags);
  Result.CustomError := GetCustomValidityMessage <> '';
  T := GetInputType;
  V := GetValue;
  if (T = 'checkbox') or (T = 'radio') then
  begin
    Result.ValueMissing := GetRequired and not GetChecked;
    Exit;
  end;
  if GetRequired and (V = '') then
    Result.ValueMissing := True;
  if V = '' then
    Exit;
  if (T = 'email') and not EmailLooksValid(V) then
    Result.TypeMismatch := True;
  if (T = 'url') and not (TGpUrl.TryParseAbsolute(V, U) and (U.Scheme <> '')) then
    Result.TypeMismatch := True;
  if ((T = 'number') or (T = 'range')) then
  begin
    // Locale-independent parsing (the HTML number productions use '.' only).
    if not TryStrToFloat(V, Num, InvariantFloatSettings) then
      Result.BadInput := True
    else
    begin
      if TryStrToFloat(GetAttributeOrDefault('min', ''), Bound,
          InvariantFloatSettings) and (Num < Bound) then
        Result.RangeUnderflow := True;
      if TryStrToFloat(GetAttributeOrDefault('max', ''), Bound,
          InvariantFloatSettings) and (Num > Bound) then
        Result.RangeOverflow := True;
      StepStr := GetAttributeOrDefault('step', '');
      if not SameText(Trim(StepStr), 'any') then
      begin
        Step := 1;
        if TryStrToFloat(StepStr, Bound, InvariantFloatSettings) and (Bound > 0) then
          Step := Bound;
        Base := 0;
        if TryStrToFloat(GetAttributeOrDefault('min', ''), Bound,
            InvariantFloatSettings) then
          Base := Bound;
        Q := (Num - Base) / Step;
        if Abs(Q - Round(Q)) > 1e-9 then
          Result.StepMismatch := True;
      end;
    end;
  end;
  if ((T = 'text') or (T = 'search') or (T = 'tel') or (T = 'url') or
    (T = 'email') or (T = 'password')) and HasAttribute('pattern') and
    not PatternValueMatches(GetPattern, V) then
    Result.PatternMismatch := True;
  if (GetMaxLength >= 0) and (Length(V) > GetMaxLength) then
    Result.TooLong := True;
  if (GetMinLength >= 0) and (Length(V) < GetMinLength) then
    Result.TooShort := True;
end;

function TGpHTMLInputElement.IsValid: Boolean;
begin
  // 31.a/51: flags-based (barred controls are handled by CheckValidity).
  Result := ValidityFlagsValid(ComputeValidityFlags);
end;

function TGpHTMLTextAreaElement.SelectorValue: string;
begin
  Result := GetValue;
end;

function TGpHTMLTextAreaElement.IsValidityCandidate: Boolean;
begin
  Result := not HasAttribute('disabled') and not GetReadOnly;
end;

function TGpHTMLTextAreaElement.ComputeValidityFlags: TGpValidityStateFlags;
var
  V: string;
begin
  Result := Default(TGpValidityStateFlags);
  Result.CustomError := GetCustomValidityMessage <> '';
  V := GetValue;
  if GetRequired and (V = '') then
    Result.ValueMissing := True;
  if V = '' then
    Exit;
  if (GetMaxLength >= 0) and (Length(V) > GetMaxLength) then
    Result.TooLong := True;
  if (GetMinLength >= 0) and (Length(V) < GetMinLength) then
    Result.TooShort := True;
end;

function TGpHTMLTextAreaElement.IsValid: Boolean;
begin
  Result := ValidityFlagsValid(ComputeValidityFlags);
end;

function TGpHTMLOptionElement.IsChecked: Boolean;
begin
  Result := GetSelected;
end;

function TGpHTMLOptionElement.SelectorValue: string;
begin
  Result := GetValue;
end;

function TGpHTMLSelectElement.SelectorValue: string;
begin
  Result := GetValue;
end;

function TGpHTMLSelectElement.IsValidityCandidate: Boolean;
begin
  Result := not HasAttribute('disabled');
end;

function TGpHTMLSelectElement.ComputeValidityFlags: TGpValidityStateFlags;
begin
  Result := Default(TGpValidityStateFlags);
  Result.CustomError := GetCustomValidityMessage <> '';
  // valueMissing for a required select with no (non-empty) selection.
  Result.ValueMissing := GetRequired and (GetValue = '');
end;

function TGpHTMLSelectElement.IsValid: Boolean;
begin
  Result := ValidityFlagsValid(ComputeValidityFlags);
end;

function TGpHTMLButtonElement.GetDisabled: Boolean;
begin
  Result := HasAttribute('disabled');
end;

procedure TGpHTMLButtonElement.SetDisabled(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('disabled', '')
  else
    RemoveAttribute('disabled');
end;

function TGpHTMLButtonElement.GetButtonType: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(GetAttributeOrDefault('type', 'submit'));
  if (Raw = 'submit') or (Raw = 'reset') or (Raw = 'button') then
    Result := Raw
  else
    Result := 'submit';
end;

procedure TGpHTMLButtonElement.SetButtonType(const AValue: string);
begin
  SetAttribute('type', AValue);
end;

function TGpHTMLButtonElement.GetValue: string;
begin
  Result := GetAttributeOrDefault('value', '');
end;

procedure TGpHTMLButtonElement.SetValue(const AValue: string);
begin
  SetAttribute('value', AValue);
end;

function TGpHTMLTextAreaElement.GetValue: string;
begin
  if FValueDirty then
    Exit(FValue);
  Result := TextContent;
end;

procedure TGpHTMLTextAreaElement.SetValue(const AValue: string);
var
  OldValue: string;
begin
  OldValue := GetValue;
  FValue := AValue;
  FValueDirty := True;
  if OldValue <> AValue then
    NotifyStateChanged;
end;

function TGpHTMLTextAreaElement.GetDefaultValue: string;
begin
  Result := TextContent;
end;

procedure TGpHTMLTextAreaElement.SetDefaultValue(const AValue: string);
begin
  TextContent := AValue;
end;

function TGpHTMLTextAreaElement.GetDisabled: Boolean;
begin
  Result := HasAttribute('disabled');
end;

procedure TGpHTMLTextAreaElement.SetDisabled(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('disabled', '')
  else
    RemoveAttribute('disabled');
end;

function TGpHTMLTextAreaElement.GetReadOnly: Boolean;
begin
  Result := HasAttribute('readonly');
end;

procedure TGpHTMLTextAreaElement.SetReadOnly(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('readonly', '')
  else
    RemoveAttribute('readonly');
end;

function TGpHTMLOptionElement.GetValue: string;
begin
  if HasAttribute('value') then
    Exit(GetAttributeOrDefault('value', ''));
  Result := TextContent;
end;

procedure TGpHTMLOptionElement.SetValue(const AValue: string);
begin
  SetAttribute('value', AValue);
end;

function TGpHTMLOptionElement.GetSelected: Boolean;
begin
  if FSelectedDirty then
    Exit(FSelected);
  Result := HasAttribute('selected');
end;

procedure TGpHTMLOptionElement.SetSelected(const AValue: Boolean);
begin
  if (FSelectedDirty and (FSelected = AValue)) or
    (not FSelectedDirty and (HasAttribute('selected') = AValue)) then
    Exit;
  FSelected := AValue;
  FSelectedDirty := True;
  NotifyStateChanged;
end;

function TGpHTMLOptionElement.GetDisabled: Boolean;
begin
  Result := HasAttribute('disabled');
end;

procedure TGpHTMLOptionElement.SetDisabled(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('disabled', '')
  else
    RemoveAttribute('disabled');
end;

function TGpHTMLOptionElement.GetText: string;
begin
  Result := TextContent;
end;

procedure TGpHTMLOptionElement.SetText(const AValue: string);
begin
  TextContent := AValue;
end;

function TGpHTMLOptionElement.GetLabel: string;
begin
  if HasAttribute('label') then
    Exit(GetAttributeOrDefault('label', ''));
  Result := TextContent;
end;

procedure TGpHTMLOptionElement.SetLabel(const AValue: string);
begin
  SetAttribute('label', AValue);
end;

procedure CollectOptionElements(const ARoot: TGpNode; var AList: TArray<TGpHTMLOptionElement>);
begin
  if ARoot = nil then
    Exit;
  for var C in ARoot.ChildNodes do
  begin
    if (C is TGpHTMLOptionElement) then
    begin
      SetLength(AList, Length(AList) + 1);
      AList[High(AList)] := TGpHTMLOptionElement(C);
    end;
    CollectOptionElements(C, AList);
  end;
end;

function TGpHTMLSelectElement.GetValue: string;
var
  Options: TArray<TGpHTMLOptionElement>;
  Idx: Integer;
begin
  Idx := GetSelectedIndex;
  if Idx < 0 then
    Exit('');
  CollectOptionElements(Self, Options);
  if Idx < System.Length(Options) then
    Result := Options[Idx].Value
  else
    Result := '';
end;

procedure TGpHTMLSelectElement.SetValue(const AValue: string);
var
  Options: TArray<TGpHTMLOptionElement>;
  Matched: Boolean;
begin
  FSelectionSet := True;
  CollectOptionElements(Self, Options);
  Matched := False;
  for var O in Options do
  begin
    if (not Matched) and (O.Value = AValue) then
    begin
      O.Selected := True;
      Matched := True;
    end
    else
      O.Selected := False;
  end;
end;

function TGpHTMLSelectElement.GetSelectedIndex: Integer;
var
  Options: TArray<TGpHTMLOptionElement>;
begin
  CollectOptionElements(Self, Options);
  for var I := 0 to High(Options) do
    if Options[I].Selected then
      Exit(I);
  // Single-selects default to the first option when none is selected
  // (the parser sets its selectedness; staged here at read time, unless a
  // selection was explicitly set to none).
  if (System.Length(Options) > 0) and not HasAttribute('multiple') and not FSelectionSet then
    Exit(0);
  Result := -1;
end;

procedure TGpHTMLSelectElement.SetSelectedIndex(const AValue: Integer);
var
  Options: TArray<TGpHTMLOptionElement>;
begin
  FSelectionSet := True;
  CollectOptionElements(Self, Options);
  for var I := 0 to High(Options) do
    Options[I].Selected := (I = AValue);
end;

function TGpHTMLSelectElement.GetDisabled: Boolean;
begin
  Result := HasAttribute('disabled');
end;

procedure TGpHTMLSelectElement.SetDisabled(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('disabled', '')
  else
    RemoveAttribute('disabled');
end;

function TGpHTMLSelectElement.Options: TGpHTMLOptionsCollection;
begin
  Result := TGpHTMLOptionsCollection.Create(Self);
end;

// ---- moved-class expansion reflections (26.d) ----

function TGpHTMLAnchorElement.GetDownload: string;
begin Result := ReflectString(Self, 'download'); end;

procedure TGpHTMLAnchorElement.SetDownload(const AValue: string);
begin ReflectSetString(Self, 'download', AValue); end;

function TGpHTMLAnchorElement.GetPing: string;
begin Result := ReflectString(Self, 'ping'); end;

procedure TGpHTMLAnchorElement.SetPing(const AValue: string);
begin ReflectSetString(Self, 'ping', AValue); end;

function TGpHTMLAnchorElement.GetRel: string;
begin Result := ReflectString(Self, 'rel'); end;

procedure TGpHTMLAnchorElement.SetRel(const AValue: string);
begin ReflectSetString(Self, 'rel', AValue); end;

function TGpHTMLAnchorElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLAnchorElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLImageElement.GetSrcset: string;
begin Result := ReflectString(Self, 'srcset'); end;

procedure TGpHTMLImageElement.SetSrcset(const AValue: string);
begin ReflectSetString(Self, 'srcset', AValue); end;

function TGpHTMLImageElement.GetCrossOrigin: string;
begin Result := ReflectString(Self, 'crossorigin'); end;

procedure TGpHTMLImageElement.SetCrossOrigin(const AValue: string);
begin ReflectSetString(Self, 'crossorigin', AValue); end;

function TGpHTMLImageElement.GetUseMap: string;
begin Result := ReflectString(Self, 'usemap'); end;

procedure TGpHTMLImageElement.SetUseMap(const AValue: string);
begin ReflectSetString(Self, 'usemap', AValue); end;

function TGpHTMLImageElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLImageElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLImageElement.GetIsMap: Boolean;
begin Result := ReflectBoolAttr(Self, 'ismap'); end;

procedure TGpHTMLImageElement.SetIsMap(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'ismap', AValue); end;

function TGpHTMLImageElement.GetWidth: Integer;
begin Result := ReflectLongAttr(Self, 'width', 0); end;

procedure TGpHTMLImageElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLImageElement.GetHeight: Integer;
begin Result := ReflectLongAttr(Self, 'height', 0); end;

procedure TGpHTMLImageElement.SetHeight(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'height', AValue); end;

function TGpHTMLImageElement.GetDecoding: string;
begin Result := ReflectString(Self, 'decoding'); end;

procedure TGpHTMLImageElement.SetDecoding(const AValue: string);
begin ReflectSetString(Self, 'decoding', AValue); end;

function TGpHTMLImageElement.GetLoading: string;
begin Result := ReflectString(Self, 'loading'); end;

procedure TGpHTMLImageElement.SetLoading(const AValue: string);
begin ReflectSetString(Self, 'loading', AValue); end;

function TGpHTMLImageElement.GetFetchPriority: string;
begin Result := ReflectString(Self, 'fetchpriority'); end;

procedure TGpHTMLImageElement.SetFetchPriority(const AValue: string);
begin ReflectSetString(Self, 'fetchpriority', AValue); end;

function TGpHTMLImageElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLImageElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLImageElement.GetLongDesc: string;
begin Result := ReflectString(Self, 'longdesc'); end;

procedure TGpHTMLImageElement.SetLongDesc(const AValue: string);
begin ReflectSetString(Self, 'longdesc', AValue); end;

function TGpHTMLImageElement.GetSizes: string;
begin Result := ReflectString(Self, 'sizes'); end;

procedure TGpHTMLImageElement.SetSizes(const AValue: string);
begin ReflectSetString(Self, 'sizes', AValue); end;

function TGpHTMLImageElement.GetLowSrc: string;
begin Result := ReflectString(Self, 'lowsrc'); end;

procedure TGpHTMLImageElement.SetLowSrc(const AValue: string);
begin ReflectSetString(Self, 'lowsrc', AValue); end;

function TGpHTMLInputElement.GetAccept: string;
begin Result := ReflectString(Self, 'accept'); end;

procedure TGpHTMLInputElement.SetAccept(const AValue: string);
begin ReflectSetString(Self, 'accept', AValue); end;

function TGpHTMLInputElement.GetAlt: string;
begin Result := ReflectString(Self, 'alt'); end;

procedure TGpHTMLInputElement.SetAlt(const AValue: string);
begin ReflectSetString(Self, 'alt', AValue); end;

function TGpHTMLInputElement.GetAutoComplete: string;
begin Result := ReflectString(Self, 'autocomplete'); end;

procedure TGpHTMLInputElement.SetAutoComplete(const AValue: string);
begin ReflectSetString(Self, 'autocomplete', AValue); end;

function TGpHTMLInputElement.GetDirName: string;
begin Result := ReflectString(Self, 'dirname'); end;

procedure TGpHTMLInputElement.SetDirName(const AValue: string);
begin ReflectSetString(Self, 'dirname', AValue); end;

function TGpHTMLInputElement.GetMax: string;
begin Result := ReflectString(Self, 'max'); end;

procedure TGpHTMLInputElement.SetMax(const AValue: string);
begin ReflectSetString(Self, 'max', AValue); end;

function TGpHTMLInputElement.GetMin: string;
begin Result := ReflectString(Self, 'min'); end;

procedure TGpHTMLInputElement.SetMin(const AValue: string);
begin ReflectSetString(Self, 'min', AValue); end;

function TGpHTMLInputElement.GetPattern: string;
begin Result := ReflectString(Self, 'pattern'); end;

procedure TGpHTMLInputElement.SetPattern(const AValue: string);
begin ReflectSetString(Self, 'pattern', AValue); end;

function TGpHTMLInputElement.GetPlaceholder: string;
begin Result := ReflectString(Self, 'placeholder'); end;

procedure TGpHTMLInputElement.SetPlaceholder(const AValue: string);
begin ReflectSetString(Self, 'placeholder', AValue); end;

function TGpHTMLInputElement.GetStep: string;
begin Result := ReflectString(Self, 'step'); end;

procedure TGpHTMLInputElement.SetStep(const AValue: string);
begin ReflectSetString(Self, 'step', AValue); end;

function TGpHTMLInputElement.GetSrc: string;
begin Result := ReflectString(Self, 'src'); end;

procedure TGpHTMLInputElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLInputElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLInputElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLInputElement.GetUseMap: string;
begin Result := ReflectString(Self, 'usemap'); end;

procedure TGpHTMLInputElement.SetUseMap(const AValue: string);
begin ReflectSetString(Self, 'usemap', AValue); end;

function TGpHTMLInputElement.GetMultiple: Boolean;
begin Result := ReflectBoolAttr(Self, 'multiple'); end;

procedure TGpHTMLInputElement.SetMultiple(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'multiple', AValue); end;

function TGpHTMLInputElement.GetRequired: Boolean;
begin Result := ReflectBoolAttr(Self, 'required'); end;

procedure TGpHTMLInputElement.SetRequired(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'required', AValue); end;

function TGpHTMLInputElement.GetMaxLength: Integer;
begin Result := ReflectLongAttr(Self, 'maxlength', -1); end;

procedure TGpHTMLInputElement.SetMaxLength(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'maxlength', AValue); end;

function TGpHTMLInputElement.GetMinLength: Integer;
begin Result := ReflectLongAttr(Self, 'minlength', -1); end;

procedure TGpHTMLInputElement.SetMinLength(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'minlength', AValue); end;

function TGpHTMLInputElement.GetSize: Integer;
begin Result := ReflectLongAttr(Self, 'size', 20); end;

procedure TGpHTMLInputElement.SetSize(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'size', AValue); end;

function TGpHTMLInputElement.GetWidth: Integer;
begin Result := ReflectLongAttr(Self, 'width', 0); end;

procedure TGpHTMLInputElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLInputElement.GetHeight: Integer;
begin Result := ReflectLongAttr(Self, 'height', 0); end;

procedure TGpHTMLInputElement.SetHeight(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'height', AValue); end;

function TGpHTMLButtonElement.GetFormAction: string;
begin Result := ReflectString(Self, 'formaction'); end;

procedure TGpHTMLButtonElement.SetFormAction(const AValue: string);
begin ReflectSetString(Self, 'formaction', AValue); end;

function TGpHTMLButtonElement.GetFormEnctype: string;
begin Result := ReflectString(Self, 'formenctype'); end;

procedure TGpHTMLButtonElement.SetFormEnctype(const AValue: string);
begin ReflectSetString(Self, 'formenctype', AValue); end;

function TGpHTMLButtonElement.GetFormMethod: string;
begin Result := ReflectString(Self, 'formmethod'); end;

procedure TGpHTMLButtonElement.SetFormMethod(const AValue: string);
begin ReflectSetString(Self, 'formmethod', AValue); end;

function TGpHTMLButtonElement.GetFormNoValidate: Boolean;
begin Result := ReflectBoolAttr(Self, 'formnovalidate'); end;

procedure TGpHTMLButtonElement.SetFormNoValidate(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'formnovalidate', AValue); end;

function TGpHTMLButtonElement.GetFormTarget: string;
begin Result := ReflectString(Self, 'formtarget'); end;

procedure TGpHTMLButtonElement.SetFormTarget(const AValue: string);
begin ReflectSetString(Self, 'formtarget', AValue); end;

function TGpHTMLTextAreaElement.GetCols: Integer;
begin
  Result := ReflectLongAttr(Self, 'cols', 20);
  if Result <= 0 then Result := 20;
end;

procedure TGpHTMLTextAreaElement.SetCols(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'cols', AValue); end;

function TGpHTMLTextAreaElement.GetRows: Integer;
begin
  Result := ReflectLongAttr(Self, 'rows', 2);
  if Result <= 0 then Result := 2;
end;

procedure TGpHTMLTextAreaElement.SetRows(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'rows', AValue); end;

function TGpHTMLTextAreaElement.GetMaxLength: Integer;
begin Result := ReflectLongAttr(Self, 'maxlength', -1); end;

procedure TGpHTMLTextAreaElement.SetMaxLength(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'maxlength', AValue); end;

function TGpHTMLTextAreaElement.GetMinLength: Integer;
begin Result := ReflectLongAttr(Self, 'minlength', -1); end;

procedure TGpHTMLTextAreaElement.SetMinLength(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'minlength', AValue); end;

function TGpHTMLTextAreaElement.GetWrap: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(ReflectString(Self, 'wrap'));
  if (Raw = 'hard') or (Raw = 'soft') then
    Result := Raw
  else
    Result := 'soft';
end;

procedure TGpHTMLTextAreaElement.SetWrap(const AValue: string);
begin ReflectSetString(Self, 'wrap', AValue); end;

function TGpHTMLTextAreaElement.GetPlaceholder: string;
begin Result := ReflectString(Self, 'placeholder'); end;

procedure TGpHTMLTextAreaElement.SetPlaceholder(const AValue: string);
begin ReflectSetString(Self, 'placeholder', AValue); end;

function TGpHTMLTextAreaElement.GetRequired: Boolean;
begin Result := ReflectBoolAttr(Self, 'required'); end;

procedure TGpHTMLTextAreaElement.SetRequired(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'required', AValue); end;

function TGpHTMLTextAreaElement.GetAutoComplete: string;
begin Result := ReflectString(Self, 'autocomplete'); end;

procedure TGpHTMLTextAreaElement.SetAutoComplete(const AValue: string);
begin ReflectSetString(Self, 'autocomplete', AValue); end;

function TGpHTMLTextAreaElement.GetDirName: string;
begin Result := ReflectString(Self, 'dirname'); end;

procedure TGpHTMLTextAreaElement.SetDirName(const AValue: string);
begin ReflectSetString(Self, 'dirname', AValue); end;

function TGpHTMLOptionElement.GetDefaultSelected: Boolean;
begin Result := HasAttribute('selected'); end;

procedure TGpHTMLOptionElement.SetDefaultSelected(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'selected', AValue); end;

function TGpHTMLSelectElement.GetMultiple: Boolean;
begin Result := ReflectBoolAttr(Self, 'multiple'); end;

procedure TGpHTMLSelectElement.SetMultiple(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'multiple', AValue); end;

function TGpHTMLSelectElement.GetRequired: Boolean;
begin Result := ReflectBoolAttr(Self, 'required'); end;

procedure TGpHTMLSelectElement.SetRequired(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'required', AValue); end;

function TGpHTMLSelectElement.GetSize: Integer;
begin Result := ReflectLongAttr(Self, 'size', 0); end;

procedure TGpHTMLSelectElement.SetSize(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'size', AValue); end;

function TGpHTMLSelectElement.GetSelectType: string;
begin
  if HasAttribute('multiple') then
    Result := 'select-multiple'
  else
    Result := 'select-one';
end;

function TGpHTMLSelectElement.GetAutoComplete: string;
begin Result := ReflectString(Self, 'autocomplete'); end;

procedure TGpHTMLSelectElement.SetAutoComplete(const AValue: string);
begin ReflectSetString(Self, 'autocomplete', AValue); end;

// ---- remaining element implementations (26.d) ----

function TGpHTMLAreaElement.GetHref: string;
begin Result := ResolvedURLAttr(Self, 'href'); end;

procedure TGpHTMLAreaElement.SetHref(const AValue: string);
begin ReflectSetString(Self, 'href', AValue); end;

function TGpHTMLAreaElement.GetAlt: string;
begin Result := ReflectString(Self, 'alt'); end;

procedure TGpHTMLAreaElement.SetAlt(const AValue: string);
begin ReflectSetString(Self, 'alt', AValue); end;

function TGpHTMLAreaElement.GetCoords: string;
begin Result := ReflectString(Self, 'coords'); end;

procedure TGpHTMLAreaElement.SetCoords(const AValue: string);
begin ReflectSetString(Self, 'coords', AValue); end;

function TGpHTMLAreaElement.GetShape: string;
begin Result := ReflectString(Self, 'shape'); end;

procedure TGpHTMLAreaElement.SetShape(const AValue: string);
begin ReflectSetString(Self, 'shape', AValue); end;

function TGpHTMLAreaElement.GetDownload: string;
begin Result := ReflectString(Self, 'download'); end;

procedure TGpHTMLAreaElement.SetDownload(const AValue: string);
begin ReflectSetString(Self, 'download', AValue); end;

function TGpHTMLAreaElement.GetPing: string;
begin Result := ReflectString(Self, 'ping'); end;

procedure TGpHTMLAreaElement.SetPing(const AValue: string);
begin ReflectSetString(Self, 'ping', AValue); end;

function TGpHTMLAreaElement.GetRel: string;
begin Result := ReflectString(Self, 'rel'); end;

procedure TGpHTMLAreaElement.SetRel(const AValue: string);
begin ReflectSetString(Self, 'rel', AValue); end;

function TGpHTMLAreaElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLAreaElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLAreaElement.GetNoHref: Boolean;
begin Result := ReflectBoolAttr(Self, 'nohref'); end;

procedure TGpHTMLAreaElement.SetNoHref(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'nohref', AValue); end;

function TGpHTMLMediaElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLMediaElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLMediaElement.GetCrossOrigin: string;
begin Result := ReflectString(Self, 'crossorigin'); end;

procedure TGpHTMLMediaElement.SetCrossOrigin(const AValue: string);
begin ReflectSetString(Self, 'crossorigin', AValue); end;

function TGpHTMLMediaElement.GetPreload: string;
begin Result := ReflectString(Self, 'preload'); end;

procedure TGpHTMLMediaElement.SetPreload(const AValue: string);
begin ReflectSetString(Self, 'preload', AValue); end;

function TGpHTMLMediaElement.GetLoop: Boolean;
begin Result := ReflectBoolAttr(Self, 'loop'); end;

procedure TGpHTMLMediaElement.SetLoop(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'loop', AValue); end;

function TGpHTMLMediaElement.GetControls: Boolean;
begin Result := ReflectBoolAttr(Self, 'controls'); end;

procedure TGpHTMLMediaElement.SetControls(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'controls', AValue); end;

function TGpHTMLMediaElement.GetAutoPlay: Boolean;
begin Result := ReflectBoolAttr(Self, 'autoplay'); end;

procedure TGpHTMLMediaElement.SetAutoPlay(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'autoplay', AValue); end;

function TGpHTMLMediaElement.GetMuted: Boolean;
begin Result := ReflectBoolAttr(Self, 'muted'); end;

procedure TGpHTMLMediaElement.SetMuted(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'muted', AValue); end;

function TGpHTMLVideoElement.GetPoster: string;
begin Result := ResolvedURLAttr(Self, 'poster'); end;

procedure TGpHTMLVideoElement.SetPoster(const AValue: string);
begin ReflectSetString(Self, 'poster', AValue); end;

function TGpHTMLVideoElement.GetWidth: Integer;
begin Result := ReflectLongAttr(Self, 'width', 0); end;

procedure TGpHTMLVideoElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLVideoElement.GetHeight: Integer;
begin Result := ReflectLongAttr(Self, 'height', 0); end;

procedure TGpHTMLVideoElement.SetHeight(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'height', AValue); end;

function TGpHTMLBaseElement.GetHref: string;
begin Result := ReflectString(Self, 'href'); end;

procedure TGpHTMLBaseElement.SetHref(const AValue: string);
begin ReflectSetString(Self, 'href', AValue); end;

function TGpHTMLBaseElement.GetTarget: string;
begin Result := ReflectString(Self, 'target'); end;

procedure TGpHTMLBaseElement.SetTarget(const AValue: string);
begin ReflectSetString(Self, 'target', AValue); end;

function TGpHTMLBodyElement.GetBackground: string;
begin Result := ReflectString(Self, 'background'); end;

procedure TGpHTMLBodyElement.SetBackground(const AValue: string);
begin ReflectSetString(Self, 'background', AValue); end;

function TGpHTMLBodyElement.GetBgColor: string;
begin Result := ReflectString(Self, 'bgcolor'); end;

procedure TGpHTMLBodyElement.SetBgColor(const AValue: string);
begin ReflectSetString(Self, 'bgcolor', AValue); end;

function TGpHTMLBodyElement.GetText: string;
begin Result := ReflectString(Self, 'text'); end;

procedure TGpHTMLBodyElement.SetText(const AValue: string);
begin ReflectSetString(Self, 'text', AValue); end;

function TGpHTMLBodyElement.GetLink: string;
begin Result := ReflectString(Self, 'link'); end;

procedure TGpHTMLBodyElement.SetLink(const AValue: string);
begin ReflectSetString(Self, 'link', AValue); end;

function TGpHTMLBodyElement.GetVLink: string;
begin Result := ReflectString(Self, 'vlink'); end;

procedure TGpHTMLBodyElement.SetVLink(const AValue: string);
begin ReflectSetString(Self, 'vlink', AValue); end;

function TGpHTMLBodyElement.GetALink: string;
begin Result := ReflectString(Self, 'alink'); end;

procedure TGpHTMLBodyElement.SetALink(const AValue: string);
begin ReflectSetString(Self, 'alink', AValue); end;

function TGpHTMLBRElement.GetClear: string;
begin Result := ReflectString(Self, 'clear'); end;

procedure TGpHTMLBRElement.SetClear(const AValue: string);
begin ReflectSetString(Self, 'clear', AValue); end;

function TGpHTMLCanvasElement.GetWidth: Integer;
begin
  Result := ReflectLongAttr(Self, 'width', 300);
  if Result < 0 then Result := 300;
end;

procedure TGpHTMLCanvasElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLCanvasElement.GetHeight: Integer;
begin
  Result := ReflectLongAttr(Self, 'height', 150);
  if Result < 0 then Result := 150;
end;

procedure TGpHTMLCanvasElement.SetHeight(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'height', AValue); end;

function TGpHTMLDataElement.GetValue: string;
begin Result := ReflectString(Self, 'value'); end;

procedure TGpHTMLDataElement.SetValue(const AValue: string);
begin ReflectSetString(Self, 'value', AValue); end;

function TGpHTMLDataListElement.Options: TGpHTMLCollection;
begin
  Result := GetElementsByTagName('option');
end;

function TGpHTMLDetailsElement.GetOpen: Boolean;
begin Result := ReflectBoolAttr(Self, 'open'); end;

procedure TGpHTMLDetailsElement.SetOpen(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'open', AValue); end;

function TGpHTMLDialogElement.GetOpen: Boolean;
begin Result := ReflectBoolAttr(Self, 'open'); end;

procedure TGpHTMLDialogElement.SetOpen(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'open', AValue); end;

function TGpHTMLDialogElement.GetReturnValue: string;
begin Result := ReflectString(Self, 'returnvalue'); end;

procedure TGpHTMLDialogElement.SetReturnValue(const AValue: string);
begin ReflectSetString(Self, 'returnvalue', AValue); end;

function TGpHTMLDialogElement.GetClosedBy: string;
begin Result := ReflectString(Self, 'closedby'); end;

procedure TGpHTMLDialogElement.SetClosedBy(const AValue: string);
begin ReflectSetString(Self, 'closedby', AValue); end;

function TGpHTMLDirectoryElement.GetCompact: Boolean;
begin Result := ReflectBoolAttr(Self, 'compact'); end;

procedure TGpHTMLDirectoryElement.SetCompact(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'compact', AValue); end;

function TGpHTMLDivElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLDivElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLDListElement.GetCompact: Boolean;
begin Result := ReflectBoolAttr(Self, 'compact'); end;

procedure TGpHTMLDListElement.SetCompact(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'compact', AValue); end;

function TGpHTMLEmbedElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLEmbedElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLEmbedElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLEmbedElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLEmbedElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLEmbedElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLEmbedElement.GetHeight: string;
begin Result := ReflectString(Self, 'height'); end;

procedure TGpHTMLEmbedElement.SetHeight(const AValue: string);
begin ReflectSetString(Self, 'height', AValue); end;

function TGpHTMLEmbedElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLEmbedElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLFieldSetElement.GetDisabled: Boolean;
begin Result := ReflectBoolAttr(Self, 'disabled'); end;

procedure TGpHTMLFieldSetElement.SetDisabled(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'disabled', AValue); end;

function TGpHTMLFormElement.GetAcceptCharset: string;
begin Result := ReflectString(Self, 'accept-charset'); end;

procedure TGpHTMLFormElement.SetAcceptCharset(const AValue: string);
begin ReflectSetString(Self, 'accept-charset', AValue); end;

function TGpHTMLFormElement.GetAction: string;
begin Result := ResolvedURLAttr(Self, 'action'); end;

procedure TGpHTMLFormElement.SetAction(const AValue: string);
begin ReflectSetString(Self, 'action', AValue); end;

function TGpHTMLFormElement.GetAutoComplete: string;
begin Result := ReflectString(Self, 'autocomplete'); end;

procedure TGpHTMLFormElement.SetAutoComplete(const AValue: string);
begin ReflectSetString(Self, 'autocomplete', AValue); end;

function TGpHTMLFormElement.GetEnctype: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(ReflectString(Self, 'enctype'));
  if (Raw = 'application/x-www-form-urlencoded') or (Raw = 'multipart/form-data') or
     (Raw = 'text/plain') then
    Result := Raw
  else
    Result := 'application/x-www-form-urlencoded';
end;

procedure TGpHTMLFormElement.SetEnctype(const AValue: string);
begin ReflectSetString(Self, 'enctype', AValue); end;

function TGpHTMLFormElement.GetEncoding: string;
begin Result := GetEnctype; end;

procedure TGpHTMLFormElement.SetEncoding(const AValue: string);
begin SetEnctype(AValue); end;

function TGpHTMLFormElement.GetMethod: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(ReflectString(Self, 'method'));
  if (Raw = 'get') or (Raw = 'post') or (Raw = 'dialog') then
    Result := Raw
  else
    Result := 'get';
end;

procedure TGpHTMLFormElement.SetMethod(const AValue: string);
begin ReflectSetString(Self, 'method', AValue); end;

function TGpHTMLFormElement.GetNoValidate: Boolean;
begin Result := ReflectBoolAttr(Self, 'novalidate'); end;

procedure TGpHTMLFormElement.SetNoValidate(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'novalidate', AValue); end;

function TGpHTMLFormElement.GetTarget: string;
begin Result := ReflectString(Self, 'target'); end;

procedure TGpHTMLFormElement.SetTarget(const AValue: string);
begin ReflectSetString(Self, 'target', AValue); end;

function TGpHTMLFormElement.GetRel: string;
begin Result := ReflectString(Self, 'rel'); end;

procedure TGpHTMLFormElement.SetRel(const AValue: string);
begin ReflectSetString(Self, 'rel', AValue); end;

function TGpHTMLFrameElement.GetScrolling: string;
begin Result := ReflectString(Self, 'scrolling'); end;

procedure TGpHTMLFrameElement.SetScrolling(const AValue: string);
begin ReflectSetString(Self, 'scrolling', AValue); end;

function TGpHTMLFrameElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLFrameElement.SetSrc(const AValue: string);
begin
  ReflectSetString(Self, 'src', AValue);
  if Assigned(FFrameLoadHook) then
    FFrameLoadHook(AValue, False);
end;

function TGpHTMLFrameElement.GetFrameBorder: string;
begin Result := ReflectString(Self, 'frameborder'); end;

procedure TGpHTMLFrameElement.SetFrameBorder(const AValue: string);
begin ReflectSetString(Self, 'frameborder', AValue); end;

function TGpHTMLFrameElement.GetLongDesc: string;
begin Result := ReflectString(Self, 'longdesc'); end;

procedure TGpHTMLFrameElement.SetLongDesc(const AValue: string);
begin ReflectSetString(Self, 'longdesc', AValue); end;

function TGpHTMLFrameElement.GetNoResize: Boolean;
begin Result := ReflectBoolAttr(Self, 'noresize'); end;

procedure TGpHTMLFrameElement.SetNoResize(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'noresize', AValue); end;

function TGpHTMLFrameElement.GetMarginHeight: string;
begin Result := ReflectString(Self, 'marginheight'); end;

procedure TGpHTMLFrameElement.SetMarginHeight(const AValue: string);
begin ReflectSetString(Self, 'marginheight', AValue); end;

function TGpHTMLFrameElement.GetMarginWidth: string;
begin Result := ReflectString(Self, 'marginwidth'); end;

procedure TGpHTMLFrameElement.SetMarginWidth(const AValue: string);
begin ReflectSetString(Self, 'marginwidth', AValue); end;

function TGpHTMLFrameSetElement.GetCols: string;
begin Result := ReflectString(Self, 'cols'); end;

procedure TGpHTMLFrameSetElement.SetCols(const AValue: string);
begin ReflectSetString(Self, 'cols', AValue); end;

function TGpHTMLFrameSetElement.GetRows: string;
begin Result := ReflectString(Self, 'rows'); end;

procedure TGpHTMLFrameSetElement.SetRows(const AValue: string);
begin ReflectSetString(Self, 'rows', AValue); end;

function TGpHTMLHeadingElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLHeadingElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLHRElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLHRElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLHRElement.GetColor: string;
begin Result := ReflectString(Self, 'color'); end;

procedure TGpHTMLHRElement.SetColor(const AValue: string);
begin ReflectSetString(Self, 'color', AValue); end;

function TGpHTMLHRElement.GetNoShade: Boolean;
begin Result := ReflectBoolAttr(Self, 'noshade'); end;

procedure TGpHTMLHRElement.SetNoShade(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'noshade', AValue); end;

function TGpHTMLHRElement.GetSize: string;
begin Result := ReflectString(Self, 'size'); end;

procedure TGpHTMLHRElement.SetSize(const AValue: string);
begin ReflectSetString(Self, 'size', AValue); end;

function TGpHTMLHRElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLHRElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLHtmlElement.GetVersion: string;
begin Result := ReflectString(Self, 'version'); end;

procedure TGpHTMLHtmlElement.SetVersion(const AValue: string);
begin ReflectSetString(Self, 'version', AValue); end;

function TGpHTMLIFrameElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLIFrameElement.SetSrc(const AValue: string);
begin
  ReflectSetString(Self, 'src', AValue);
  if Assigned(FFrameLoadHook) then
    FFrameLoadHook(AValue, False);
end;

function TGpHTMLIFrameElement.GetSrcDoc: string;
begin Result := ReflectString(Self, 'srcdoc'); end;

procedure TGpHTMLIFrameElement.SetSrcDoc(const AValue: string);
begin
  ReflectSetString(Self, 'srcdoc', AValue);
  if Assigned(FFrameLoadHook) then
    FFrameLoadHook(AValue, True);
end;

function TGpHTMLIFrameElement.GetAllowFullscreen: Boolean;
begin Result := ReflectBoolAttr(Self, 'allowfullscreen'); end;

procedure TGpHTMLIFrameElement.SetAllowFullscreen(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'allowfullscreen', AValue); end;

function TGpHTMLIFrameElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLIFrameElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLIFrameElement.GetHeight: string;
begin Result := ReflectString(Self, 'height'); end;

procedure TGpHTMLIFrameElement.SetHeight(const AValue: string);
begin ReflectSetString(Self, 'height', AValue); end;

function TGpHTMLIFrameElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLIFrameElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLIFrameElement.GetLoading: string;
begin Result := ReflectString(Self, 'loading'); end;

procedure TGpHTMLIFrameElement.SetLoading(const AValue: string);
begin ReflectSetString(Self, 'loading', AValue); end;

function TGpHTMLIFrameElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLIFrameElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLIFrameElement.GetScrolling: string;
begin Result := ReflectString(Self, 'scrolling'); end;

procedure TGpHTMLIFrameElement.SetScrolling(const AValue: string);
begin ReflectSetString(Self, 'scrolling', AValue); end;

function TGpHTMLIFrameElement.GetFrameBorder: string;
begin Result := ReflectString(Self, 'frameborder'); end;

procedure TGpHTMLIFrameElement.SetFrameBorder(const AValue: string);
begin ReflectSetString(Self, 'frameborder', AValue); end;

function TGpHTMLIFrameElement.GetLongDesc: string;
begin Result := ReflectString(Self, 'longdesc'); end;

procedure TGpHTMLIFrameElement.SetLongDesc(const AValue: string);
begin ReflectSetString(Self, 'longdesc', AValue); end;

function TGpHTMLIFrameElement.GetMarginHeight: string;
begin Result := ReflectString(Self, 'marginheight'); end;

procedure TGpHTMLIFrameElement.SetMarginHeight(const AValue: string);
begin ReflectSetString(Self, 'marginheight', AValue); end;

function TGpHTMLIFrameElement.GetMarginWidth: string;
begin Result := ReflectString(Self, 'marginwidth'); end;

procedure TGpHTMLIFrameElement.SetMarginWidth(const AValue: string);
begin ReflectSetString(Self, 'marginwidth', AValue); end;

function TGpHTMLIFrameElement.GetSandbox: string;
begin Result := ReflectString(Self, 'sandbox'); end;

procedure TGpHTMLIFrameElement.SetSandbox(const AValue: string);
begin ReflectSetString(Self, 'sandbox', AValue); end;

function TGpHTMLIFrameElement.GetAllow: string;
begin Result := ReflectString(Self, 'allow'); end;

procedure TGpHTMLIFrameElement.SetAllow(const AValue: string);
begin ReflectSetString(Self, 'allow', AValue); end;

function TGpHTMLLabelElement.GetHtmlFor: string;
begin Result := ReflectString(Self, 'for'); end;

procedure TGpHTMLLabelElement.SetHtmlFor(const AValue: string);
begin ReflectSetString(Self, 'for', AValue); end;

function TGpHTMLLegendElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLLegendElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLLIElement.GetValue: Integer;
begin Result := ReflectLongAttr(Self, 'value', 0); end;

procedure TGpHTMLLIElement.SetValue(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'value', AValue); end;

function TGpHTMLLIElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLLIElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLLinkElement.GetHref: string;
begin Result := ResolvedURLAttr(Self, 'href'); end;

procedure TGpHTMLLinkElement.SetHref(const AValue: string);
begin ReflectSetString(Self, 'href', AValue); end;

function TGpHTMLLinkElement.GetCrossOrigin: string;
begin Result := ReflectString(Self, 'crossorigin'); end;

procedure TGpHTMLLinkElement.SetCrossOrigin(const AValue: string);
begin ReflectSetString(Self, 'crossorigin', AValue); end;

function TGpHTMLLinkElement.GetRel: string;
begin Result := ReflectString(Self, 'rel'); end;

procedure TGpHTMLLinkElement.SetRel(const AValue: string);
begin ReflectSetString(Self, 'rel', AValue); end;

function TGpHTMLLinkElement.GetMedia: string;
begin Result := ReflectString(Self, 'media'); end;

procedure TGpHTMLLinkElement.SetMedia(const AValue: string);
begin ReflectSetString(Self, 'media', AValue); end;

function TGpHTMLLinkElement.GetHrefLang: string;
begin Result := ReflectString(Self, 'hreflang'); end;

procedure TGpHTMLLinkElement.SetHrefLang(const AValue: string);
begin ReflectSetString(Self, 'hreflang', AValue); end;

function TGpHTMLLinkElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLLinkElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLLinkElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLLinkElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLLinkElement.GetImageSrcset: string;
begin Result := ReflectString(Self, 'imagesrcset'); end;

procedure TGpHTMLLinkElement.SetImageSrcset(const AValue: string);
begin ReflectSetString(Self, 'imagesrcset', AValue); end;

function TGpHTMLLinkElement.GetImageSizes: string;
begin Result := ReflectString(Self, 'imagesizes'); end;

procedure TGpHTMLLinkElement.SetImageSizes(const AValue: string);
begin ReflectSetString(Self, 'imagesizes', AValue); end;

function TGpHTMLLinkElement.GetFetchPriority: string;
begin Result := ReflectString(Self, 'fetchpriority'); end;

procedure TGpHTMLLinkElement.SetFetchPriority(const AValue: string);
begin ReflectSetString(Self, 'fetchpriority', AValue); end;

function TGpHTMLLinkElement.GetCharset: string;
begin Result := ReflectString(Self, 'charset'); end;

procedure TGpHTMLLinkElement.SetCharset(const AValue: string);
begin ReflectSetString(Self, 'charset', AValue); end;

function TGpHTMLLinkElement.GetRev: string;
begin Result := ReflectString(Self, 'rev'); end;

procedure TGpHTMLLinkElement.SetRev(const AValue: string);
begin ReflectSetString(Self, 'rev', AValue); end;

function TGpHTMLLinkElement.GetTarget: string;
begin Result := ReflectString(Self, 'target'); end;

procedure TGpHTMLLinkElement.SetTarget(const AValue: string);
begin ReflectSetString(Self, 'target', AValue); end;

function TGpHTMLLinkElement.GetIntegrity: string;
begin Result := ReflectString(Self, 'integrity'); end;

procedure TGpHTMLLinkElement.SetIntegrity(const AValue: string);
begin ReflectSetString(Self, 'integrity', AValue); end;

function TGpHTMLLinkElement.GetAs: string;
begin Result := ReflectString(Self, 'as'); end;

procedure TGpHTMLLinkElement.SetAs(const AValue: string);
begin ReflectSetString(Self, 'as', AValue); end;

function TGpHTMLLinkElement.GetDisabled: Boolean;
begin Result := ReflectBoolAttr(Self, 'disabled'); end;

procedure TGpHTMLLinkElement.SetDisabled(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'disabled', AValue); end;

function TGpHTMLMenuElement.GetCompact: Boolean;
begin Result := ReflectBoolAttr(Self, 'compact'); end;

procedure TGpHTMLMenuElement.SetCompact(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'compact', AValue); end;

function TGpHTMLMetaElement.GetHttpEquiv: string;
begin Result := ReflectString(Self, 'http-equiv'); end;

procedure TGpHTMLMetaElement.SetHttpEquiv(const AValue: string);
begin ReflectSetString(Self, 'http-equiv', AValue); end;

function TGpHTMLMetaElement.GetContent: string;
begin Result := ReflectString(Self, 'content'); end;

procedure TGpHTMLMetaElement.SetContent(const AValue: string);
begin ReflectSetString(Self, 'content', AValue); end;

function TGpHTMLMetaElement.GetMedia: string;
begin Result := ReflectString(Self, 'media'); end;

procedure TGpHTMLMetaElement.SetMedia(const AValue: string);
begin ReflectSetString(Self, 'media', AValue); end;

function TGpHTMLMetaElement.GetScheme: string;
begin Result := ReflectString(Self, 'scheme'); end;

procedure TGpHTMLMetaElement.SetScheme(const AValue: string);
begin ReflectSetString(Self, 'scheme', AValue); end;

function TGpHTMLMeterElement.GetValue: Double;
var
  MN, MX: Double;
begin
  MN := GetMin;
  MX := GetMax;
  Result := ReflectDoubleAttr(Self, 'value', 0);
  if Result < MN then Result := MN;
  if Result > MX then Result := MX;
end;

procedure TGpHTMLMeterElement.SetValue(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'value', AValue); end;

function TGpHTMLMeterElement.GetMin: Double;
begin Result := ReflectDoubleAttr(Self, 'min', 0); end;

procedure TGpHTMLMeterElement.SetMin(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'min', AValue); end;

function TGpHTMLMeterElement.GetMax: Double;
begin
  Result := ReflectDoubleAttr(Self, 'max', 1);
  if Result < GetMin then Result := GetMin;
end;

procedure TGpHTMLMeterElement.SetMax(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'max', AValue); end;

function TGpHTMLMeterElement.GetLow: Double;
begin Result := ReflectDoubleAttr(Self, 'low', GetMin); end;

procedure TGpHTMLMeterElement.SetLow(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'low', AValue); end;

function TGpHTMLMeterElement.GetHigh: Double;
begin Result := ReflectDoubleAttr(Self, 'high', GetMax); end;

procedure TGpHTMLMeterElement.SetHigh(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'high', AValue); end;

function TGpHTMLMeterElement.GetOptimum: Double;
begin Result := ReflectDoubleAttr(Self, 'optimum', (GetMin + GetMax) / 2); end;

procedure TGpHTMLMeterElement.SetOptimum(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'optimum', AValue); end;

function TGpHTMLModElement.GetCite: string;
begin Result := ReflectString(Self, 'cite'); end;

procedure TGpHTMLModElement.SetCite(const AValue: string);
begin ReflectSetString(Self, 'cite', AValue); end;

function TGpHTMLModElement.GetDateTime: string;
begin Result := ReflectString(Self, 'datetime'); end;

procedure TGpHTMLModElement.SetDateTime(const AValue: string);
begin ReflectSetString(Self, 'datetime', AValue); end;

function TGpHTMLObjectElement.GetData: string;
begin Result := ResolvedURLAttr(Self, 'data'); end;

procedure TGpHTMLObjectElement.SetData(const AValue: string);
begin ReflectSetString(Self, 'data', AValue); end;

function TGpHTMLObjectElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLObjectElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLObjectElement.GetUseMap: string;
begin Result := ReflectString(Self, 'usemap'); end;

procedure TGpHTMLObjectElement.SetUseMap(const AValue: string);
begin ReflectSetString(Self, 'usemap', AValue); end;

function TGpHTMLObjectElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLObjectElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLObjectElement.GetHeight: string;
begin Result := ReflectString(Self, 'height'); end;

procedure TGpHTMLObjectElement.SetHeight(const AValue: string);
begin ReflectSetString(Self, 'height', AValue); end;

function TGpHTMLObjectElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLObjectElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLObjectElement.GetArchive: string;
begin Result := ReflectString(Self, 'archive'); end;

procedure TGpHTMLObjectElement.SetArchive(const AValue: string);
begin ReflectSetString(Self, 'archive', AValue); end;

function TGpHTMLObjectElement.GetCode: string;
begin Result := ReflectString(Self, 'code'); end;

procedure TGpHTMLObjectElement.SetCode(const AValue: string);
begin ReflectSetString(Self, 'code', AValue); end;

function TGpHTMLObjectElement.GetDeclare: Boolean;
begin Result := ReflectBoolAttr(Self, 'declare'); end;

procedure TGpHTMLObjectElement.SetDeclare(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'declare', AValue); end;

function TGpHTMLObjectElement.GetHSpace: Integer;
begin Result := ReflectLongAttr(Self, 'hspace', 0); end;

procedure TGpHTMLObjectElement.SetHSpace(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'hspace', AValue); end;

function TGpHTMLObjectElement.GetVSpace: Integer;
begin Result := ReflectLongAttr(Self, 'vspace', 0); end;

procedure TGpHTMLObjectElement.SetVSpace(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'vspace', AValue); end;

function TGpHTMLObjectElement.GetStandby: string;
begin Result := ReflectString(Self, 'standby'); end;

procedure TGpHTMLObjectElement.SetStandby(const AValue: string);
begin ReflectSetString(Self, 'standby', AValue); end;

function TGpHTMLObjectElement.GetCodeBase: string;
begin Result := ReflectString(Self, 'codebase'); end;

procedure TGpHTMLObjectElement.SetCodeBase(const AValue: string);
begin ReflectSetString(Self, 'codebase', AValue); end;

function TGpHTMLObjectElement.GetCodeType: string;
begin Result := ReflectString(Self, 'codetype'); end;

procedure TGpHTMLObjectElement.SetCodeType(const AValue: string);
begin ReflectSetString(Self, 'codetype', AValue); end;

function TGpHTMLObjectElement.GetBorder: string;
begin Result := ReflectString(Self, 'border'); end;

procedure TGpHTMLObjectElement.SetBorder(const AValue: string);
begin ReflectSetString(Self, 'border', AValue); end;

function TGpHTMLOListElement.GetReversed: Boolean;
begin Result := ReflectBoolAttr(Self, 'reversed'); end;

procedure TGpHTMLOListElement.SetReversed(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'reversed', AValue); end;

function TGpHTMLOListElement.GetStart: Integer;
begin Result := ReflectLongAttr(Self, 'start', 1); end;

procedure TGpHTMLOListElement.SetStart(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'start', AValue); end;

function TGpHTMLOListElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLOListElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLOListElement.GetCompact: Boolean;
begin Result := ReflectBoolAttr(Self, 'compact'); end;

procedure TGpHTMLOListElement.SetCompact(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'compact', AValue); end;

function TGpHTMLOptGroupElement.GetDisabled: Boolean;
begin Result := ReflectBoolAttr(Self, 'disabled'); end;

procedure TGpHTMLOptGroupElement.SetDisabled(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'disabled', AValue); end;

function TGpHTMLOptGroupElement.GetLabel: string;
begin Result := ReflectString(Self, 'label'); end;

procedure TGpHTMLOptGroupElement.SetLabel(const AValue: string);
begin ReflectSetString(Self, 'label', AValue); end;

function TGpHTMLOutputElement.GetValue: string;
begin
  if FValueDirty then
    Exit(FValue);
  Result := TextContent;
end;

procedure TGpHTMLOutputElement.SetValue(const AValue: string);
begin
  FValue := AValue;
  FValueDirty := True;
end;

function TGpHTMLOutputElement.GetDefaultValue: string;
begin Result := TextContent; end;

procedure TGpHTMLOutputElement.SetDefaultValue(const AValue: string);
begin TextContent := AValue; end;

function TGpHTMLParagraphElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLParagraphElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLParamElement.GetValue: string;
begin Result := ReflectString(Self, 'value'); end;

procedure TGpHTMLParamElement.SetValue(const AValue: string);
begin ReflectSetString(Self, 'value', AValue); end;

function TGpHTMLParamElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLParamElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLParamElement.GetValueType: string;
begin Result := ReflectString(Self, 'valuetype'); end;

procedure TGpHTMLParamElement.SetValueType(const AValue: string);
begin ReflectSetString(Self, 'valuetype', AValue); end;

function TGpHTMLPreElement.GetWidth: Integer;
begin Result := ReflectLongAttr(Self, 'width', 0); end;

procedure TGpHTMLPreElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLProgressElement.GetValue: Double;
begin
  Result := ReflectDoubleAttr(Self, 'value', 0);
  if Result < 0 then Result := 0;
  if Result > GetMax then Result := GetMax;
end;

procedure TGpHTMLProgressElement.SetValue(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'value', AValue); end;

function TGpHTMLProgressElement.GetMax: Double;
begin
  Result := ReflectDoubleAttr(Self, 'max', 1);
  if Result <= 0 then Result := 1;
end;

procedure TGpHTMLProgressElement.SetMax(const AValue: Double);
begin ReflectSetDoubleAttr(Self, 'max', AValue); end;

function TGpHTMLProgressElement.GetPosition: Double;
var
  M: Double;
begin
  M := GetMax;
  if M = 0 then
    Exit(-1);
  Result := GetValue / M;
end;

function TGpHTMLQuoteElement.GetCite: string;
begin Result := ReflectString(Self, 'cite'); end;

procedure TGpHTMLQuoteElement.SetCite(const AValue: string);
begin ReflectSetString(Self, 'cite', AValue); end;

function TGpHTMLScriptElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLScriptElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLScriptElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLScriptElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLScriptElement.GetNoModule: Boolean;
begin Result := ReflectBoolAttr(Self, 'nomodule'); end;

procedure TGpHTMLScriptElement.SetNoModule(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'nomodule', AValue); end;

function TGpHTMLScriptElement.GetCharset: string;
begin Result := ReflectString(Self, 'charset'); end;

procedure TGpHTMLScriptElement.SetCharset(const AValue: string);
begin ReflectSetString(Self, 'charset', AValue); end;

function TGpHTMLScriptElement.GetAsync: Boolean;
begin Result := ReflectBoolAttr(Self, 'async'); end;

procedure TGpHTMLScriptElement.SetAsync(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'async', AValue); end;

function TGpHTMLScriptElement.GetDefer: Boolean;
begin Result := ReflectBoolAttr(Self, 'defer'); end;

procedure TGpHTMLScriptElement.SetDefer(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'defer', AValue); end;

function TGpHTMLScriptElement.GetCrossOrigin: string;
begin Result := ReflectString(Self, 'crossorigin'); end;

procedure TGpHTMLScriptElement.SetCrossOrigin(const AValue: string);
begin ReflectSetString(Self, 'crossorigin', AValue); end;

function TGpHTMLScriptElement.GetReferrerPolicy: string;
begin Result := ReflectString(Self, 'referrerpolicy'); end;

procedure TGpHTMLScriptElement.SetReferrerPolicy(const AValue: string);
begin ReflectSetString(Self, 'referrerpolicy', AValue); end;

function TGpHTMLScriptElement.GetText: string;
begin Result := TextContent; end;

procedure TGpHTMLScriptElement.SetText(const AValue: string);
begin TextContent := AValue; end;

function TGpHTMLScriptElement.GetFetchPriority: string;
begin Result := ReflectString(Self, 'fetchpriority'); end;

procedure TGpHTMLScriptElement.SetFetchPriority(const AValue: string);
begin ReflectSetString(Self, 'fetchpriority', AValue); end;

function TGpHTMLScriptElement.GetEvent: string;
begin Result := ReflectString(Self, 'event'); end;

procedure TGpHTMLScriptElement.SetEvent(const AValue: string);
begin ReflectSetString(Self, 'event', AValue); end;

function TGpHTMLScriptElement.GetHtmlFor: string;
begin Result := ReflectString(Self, 'for'); end;

procedure TGpHTMLScriptElement.SetHtmlFor(const AValue: string);
begin ReflectSetString(Self, 'for', AValue); end;

function TGpHTMLScriptElement.GetIntegrity: string;
begin Result := ReflectString(Self, 'integrity'); end;

procedure TGpHTMLScriptElement.SetIntegrity(const AValue: string);
begin ReflectSetString(Self, 'integrity', AValue); end;

function TGpHTMLSlotElement.GetSlotName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLSlotElement.SetSlotName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLSourceElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLSourceElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLSourceElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLSourceElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLSourceElement.GetSrcset: string;
begin Result := ReflectString(Self, 'srcset'); end;

procedure TGpHTMLSourceElement.SetSrcset(const AValue: string);
begin ReflectSetString(Self, 'srcset', AValue); end;

function TGpHTMLSourceElement.GetSizes: string;
begin Result := ReflectString(Self, 'sizes'); end;

procedure TGpHTMLSourceElement.SetSizes(const AValue: string);
begin ReflectSetString(Self, 'sizes', AValue); end;

function TGpHTMLSourceElement.GetMedia: string;
begin Result := ReflectString(Self, 'media'); end;

procedure TGpHTMLSourceElement.SetMedia(const AValue: string);
begin ReflectSetString(Self, 'media', AValue); end;

function TGpHTMLSourceElement.GetWidth: Integer;
begin Result := ReflectLongAttr(Self, 'width', 0); end;

procedure TGpHTMLSourceElement.SetWidth(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'width', AValue); end;

function TGpHTMLSourceElement.GetHeight: Integer;
begin Result := ReflectLongAttr(Self, 'height', 0); end;

procedure TGpHTMLSourceElement.SetHeight(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'height', AValue); end;

function TGpHTMLStyleElement.GetMedia: string;
begin Result := ReflectString(Self, 'media'); end;

procedure TGpHTMLStyleElement.SetMedia(const AValue: string);
begin ReflectSetString(Self, 'media', AValue); end;

function TGpHTMLStyleElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLStyleElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLStyleElement.GetDisabled: Boolean;
begin Result := ReflectBoolAttr(Self, 'disabled'); end;

procedure TGpHTMLStyleElement.SetDisabled(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'disabled', AValue); end;

function TGpHTMLTableElement.GetCaption: TGpHTMLTableCaptionElement;
begin
  Result := nil;
  for var C in ChildNodes do
    if (C.Kind = gpNodeElement) and SameText(C.Name, 'caption') and
       ((C.NamespaceURI = '') or (C.NamespaceURI = 'http://www.w3.org/1999/xhtml')) then
      Exit(TGpHTMLTableCaptionElement(C));
end;

procedure TGpHTMLTableElement.SetCaption(const AValue: TGpHTMLTableCaptionElement);
var
  Current: TGpHTMLTableCaptionElement;
begin
  Current := GetCaption;
  if AValue = Current then
    Exit;
  if AValue = nil then
  begin
    if Current <> nil then
      Current.Remove; // detached, caller-owned (engine convention)
    Exit;
  end;
  if Current <> nil then
    ReplaceChild(AValue, Current)
  else
    InsertBefore(AValue, FirstChild);
end;

function TGpHTMLTableElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableElement.GetBorder: string;
begin Result := ReflectString(Self, 'border'); end;

procedure TGpHTMLTableElement.SetBorder(const AValue: string);
begin ReflectSetString(Self, 'border', AValue); end;

function TGpHTMLTableElement.GetFrame: string;
begin Result := ReflectString(Self, 'frame'); end;

procedure TGpHTMLTableElement.SetFrame(const AValue: string);
begin ReflectSetString(Self, 'frame', AValue); end;

function TGpHTMLTableElement.GetRules: string;
begin Result := ReflectString(Self, 'rules'); end;

procedure TGpHTMLTableElement.SetRules(const AValue: string);
begin ReflectSetString(Self, 'rules', AValue); end;

function TGpHTMLTableElement.GetSummary: string;
begin Result := ReflectString(Self, 'summary'); end;

procedure TGpHTMLTableElement.SetSummary(const AValue: string);
begin ReflectSetString(Self, 'summary', AValue); end;

function TGpHTMLTableElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLTableElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLTableElement.GetBgColor: string;
begin Result := ReflectString(Self, 'bgcolor'); end;

procedure TGpHTMLTableElement.SetBgColor(const AValue: string);
begin ReflectSetString(Self, 'bgcolor', AValue); end;

function TGpHTMLTableElement.GetCellPadding: string;
begin Result := ReflectString(Self, 'cellpadding'); end;

procedure TGpHTMLTableElement.SetCellPadding(const AValue: string);
begin ReflectSetString(Self, 'cellpadding', AValue); end;

function TGpHTMLTableElement.GetCellSpacing: string;
begin Result := ReflectString(Self, 'cellspacing'); end;

procedure TGpHTMLTableElement.SetCellSpacing(const AValue: string);
begin ReflectSetString(Self, 'cellspacing', AValue); end;

function TGpHTMLTableCaptionElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableCaptionElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableCellElement.GetColSpan: Integer;
begin
  Result := ReflectLongAttr(Self, 'colspan', 1);
  if Result < 1 then Result := 1;
end;

procedure TGpHTMLTableCellElement.SetColSpan(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'colspan', AValue); end;

function TGpHTMLTableCellElement.GetRowSpan: Integer;
begin
  Result := ReflectLongAttr(Self, 'rowspan', 1);
  if Result < 1 then Result := 1;
end;

procedure TGpHTMLTableCellElement.SetRowSpan(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'rowspan', AValue); end;

function TGpHTMLTableCellElement.GetHeaders: string;
begin Result := ReflectString(Self, 'headers'); end;

procedure TGpHTMLTableCellElement.SetHeaders(const AValue: string);
begin ReflectSetString(Self, 'headers', AValue); end;

function TGpHTMLTableCellElement.GetAbbr: string;
begin Result := ReflectString(Self, 'abbr'); end;

procedure TGpHTMLTableCellElement.SetAbbr(const AValue: string);
begin ReflectSetString(Self, 'abbr', AValue); end;

function TGpHTMLTableCellElement.GetScope: string;
begin Result := ReflectString(Self, 'scope'); end;

procedure TGpHTMLTableCellElement.SetScope(const AValue: string);
begin ReflectSetString(Self, 'scope', AValue); end;

function TGpHTMLTableCellElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableCellElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableCellElement.GetAxis: string;
begin Result := ReflectString(Self, 'axis'); end;

procedure TGpHTMLTableCellElement.SetAxis(const AValue: string);
begin ReflectSetString(Self, 'axis', AValue); end;

function TGpHTMLTableCellElement.GetHeight: string;
begin Result := ReflectString(Self, 'height'); end;

procedure TGpHTMLTableCellElement.SetHeight(const AValue: string);
begin ReflectSetString(Self, 'height', AValue); end;

function TGpHTMLTableCellElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLTableCellElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLTableCellElement.GetCh: string;
begin Result := ReflectString(Self, 'char'); end;

procedure TGpHTMLTableCellElement.SetCh(const AValue: string);
begin ReflectSetString(Self, 'char', AValue); end;

function TGpHTMLTableCellElement.GetChOff: string;
begin Result := ReflectString(Self, 'charoff'); end;

procedure TGpHTMLTableCellElement.SetChOff(const AValue: string);
begin ReflectSetString(Self, 'charoff', AValue); end;

function TGpHTMLTableCellElement.GetVAlign: string;
begin Result := ReflectString(Self, 'valign'); end;

procedure TGpHTMLTableCellElement.SetVAlign(const AValue: string);
begin ReflectSetString(Self, 'valign', AValue); end;

function TGpHTMLTableCellElement.GetBgColor: string;
begin Result := ReflectString(Self, 'bgcolor'); end;

procedure TGpHTMLTableCellElement.SetBgColor(const AValue: string);
begin ReflectSetString(Self, 'bgcolor', AValue); end;

function TGpHTMLTableCellElement.GetNoWrap: Boolean;
begin Result := ReflectBoolAttr(Self, 'nowrap'); end;

procedure TGpHTMLTableCellElement.SetNoWrap(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'nowrap', AValue); end;

function TGpHTMLTableColElement.GetSpan: Integer;
begin
  Result := ReflectLongAttr(Self, 'span', 1);
  if Result < 1 then Result := 1;
end;

procedure TGpHTMLTableColElement.SetSpan(const AValue: Integer);
begin ReflectSetLongAttr(Self, 'span', AValue); end;

function TGpHTMLTableColElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableColElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableColElement.GetCh: string;
begin Result := ReflectString(Self, 'char'); end;

procedure TGpHTMLTableColElement.SetCh(const AValue: string);
begin ReflectSetString(Self, 'char', AValue); end;

function TGpHTMLTableColElement.GetChOff: string;
begin Result := ReflectString(Self, 'charoff'); end;

procedure TGpHTMLTableColElement.SetChOff(const AValue: string);
begin ReflectSetString(Self, 'charoff', AValue); end;

function TGpHTMLTableColElement.GetVAlign: string;
begin Result := ReflectString(Self, 'valign'); end;

procedure TGpHTMLTableColElement.SetVAlign(const AValue: string);
begin ReflectSetString(Self, 'valign', AValue); end;

function TGpHTMLTableColElement.GetWidth: string;
begin Result := ReflectString(Self, 'width'); end;

procedure TGpHTMLTableColElement.SetWidth(const AValue: string);
begin ReflectSetString(Self, 'width', AValue); end;

function TGpHTMLTableRowElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableRowElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableRowElement.GetCh: string;
begin Result := ReflectString(Self, 'char'); end;

procedure TGpHTMLTableRowElement.SetCh(const AValue: string);
begin ReflectSetString(Self, 'char', AValue); end;

function TGpHTMLTableRowElement.GetChOff: string;
begin Result := ReflectString(Self, 'charoff'); end;

procedure TGpHTMLTableRowElement.SetChOff(const AValue: string);
begin ReflectSetString(Self, 'charoff', AValue); end;

function TGpHTMLTableRowElement.GetVAlign: string;
begin Result := ReflectString(Self, 'valign'); end;

procedure TGpHTMLTableRowElement.SetVAlign(const AValue: string);
begin ReflectSetString(Self, 'valign', AValue); end;

function TGpHTMLTableRowElement.GetBgColor: string;
begin Result := ReflectString(Self, 'bgcolor'); end;

procedure TGpHTMLTableRowElement.SetBgColor(const AValue: string);
begin ReflectSetString(Self, 'bgcolor', AValue); end;

function TGpHTMLTableSectionElement.GetAlign: string;
begin Result := ReflectString(Self, 'align'); end;

procedure TGpHTMLTableSectionElement.SetAlign(const AValue: string);
begin ReflectSetString(Self, 'align', AValue); end;

function TGpHTMLTableSectionElement.GetCh: string;
begin Result := ReflectString(Self, 'char'); end;

procedure TGpHTMLTableSectionElement.SetCh(const AValue: string);
begin ReflectSetString(Self, 'char', AValue); end;

function TGpHTMLTableSectionElement.GetChOff: string;
begin Result := ReflectString(Self, 'charoff'); end;

procedure TGpHTMLTableSectionElement.SetChOff(const AValue: string);
begin ReflectSetString(Self, 'charoff', AValue); end;

function TGpHTMLTableSectionElement.GetVAlign: string;
begin Result := ReflectString(Self, 'valign'); end;

procedure TGpHTMLTableSectionElement.SetVAlign(const AValue: string);
begin ReflectSetString(Self, 'valign', AValue); end;

function TGpHTMLTimeElement.GetDateTime: string;
begin Result := ReflectString(Self, 'datetime'); end;

procedure TGpHTMLTimeElement.SetDateTime(const AValue: string);
begin ReflectSetString(Self, 'datetime', AValue); end;

function TGpHTMLTitleElement.GetText: string;
begin Result := TextContent; end;

procedure TGpHTMLTitleElement.SetText(const AValue: string);
begin TextContent := AValue; end;

function TGpHTMLTrackElement.GetKind: string;
var
  Raw: string;
begin
  Raw := HtmlAsciiLower(ReflectString(Self, 'kind'));
  if (Raw = 'subtitles') or (Raw = 'captions') or (Raw = 'descriptions') or
     (Raw = 'chapters') or (Raw = 'metadata') then
    Result := Raw
  else
    Result := 'subtitles';
end;

procedure TGpHTMLTrackElement.SetKind(const AValue: string);
begin ReflectSetString(Self, 'kind', AValue); end;

function TGpHTMLTrackElement.GetSrc: string;
begin Result := ResolvedURLAttr(Self, 'src'); end;

procedure TGpHTMLTrackElement.SetSrc(const AValue: string);
begin ReflectSetString(Self, 'src', AValue); end;

function TGpHTMLTrackElement.GetSrcLang: string;
begin Result := ReflectString(Self, 'srclang'); end;

procedure TGpHTMLTrackElement.SetSrcLang(const AValue: string);
begin ReflectSetString(Self, 'srclang', AValue); end;

function TGpHTMLTrackElement.GetLabel: string;
begin Result := ReflectString(Self, 'label'); end;

procedure TGpHTMLTrackElement.SetLabel(const AValue: string);
begin ReflectSetString(Self, 'label', AValue); end;

function TGpHTMLTrackElement.GetDefault: Boolean;
begin Result := ReflectBoolAttr(Self, 'default'); end;

procedure TGpHTMLTrackElement.SetDefault(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'default', AValue); end;

function TGpHTMLUListElement.GetType: string;
begin Result := ReflectString(Self, 'type'); end;

procedure TGpHTMLUListElement.SetType(const AValue: string);
begin ReflectSetString(Self, 'type', AValue); end;

function TGpHTMLUListElement.GetCompact: Boolean;
begin Result := ReflectBoolAttr(Self, 'compact'); end;

procedure TGpHTMLUListElement.SetCompact(const AValue: Boolean);
begin ReflectSetBoolAttr(Self, 'compact', AValue); end;

function TGpHTMLAnchorElement.GetRelList: TObject;
begin
  Result := nil;
end;

function TGpHTMLAnchorElement.GetCoords: string;
begin
  Result := ReflectString(Self, 'coords');
end;

procedure TGpHTMLAnchorElement.SetCoords(const AValue: string);
begin
  ReflectSetString(Self, 'coords', AValue);
end;

function TGpHTMLAnchorElement.GetCharset: string;
begin
  Result := ReflectString(Self, 'charset');
end;

procedure TGpHTMLAnchorElement.SetCharset(const AValue: string);
begin
  ReflectSetString(Self, 'charset', AValue);
end;

function TGpHTMLAnchorElement.GetRev: string;
begin
  Result := ReflectString(Self, 'rev');
end;

procedure TGpHTMLAnchorElement.SetRev(const AValue: string);
begin
  ReflectSetString(Self, 'rev', AValue);
end;

function TGpHTMLAnchorElement.GetShape: string;
begin
  Result := ReflectString(Self, 'shape');
end;

procedure TGpHTMLAnchorElement.SetShape(const AValue: string);
begin
  ReflectSetString(Self, 'shape', AValue);
end;

function TGpHTMLAnchorElement.GetTarget: string;
begin
  Result := ReflectString(Self, 'target');
end;

procedure TGpHTMLAnchorElement.SetTarget(const AValue: string);
begin
  ReflectSetString(Self, 'target', AValue);
end;

function TGpHTMLAreaElement.GetRelList: TObject;
begin
  Result := nil;
end;

function TGpHTMLAreaElement.GetTarget: string;
begin
  Result := ReflectString(Self, 'target');
end;

procedure TGpHTMLAreaElement.SetTarget(const AValue: string);
begin
  ReflectSetString(Self, 'target', AValue);
end;

function TGpHTMLBRElement.GetIsPaddingForEmptyEditor: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'ispaddingforemptyeditor');
end;

function TGpHTMLBRElement.GetIsPaddingForEmptyLastLine: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'ispaddingforemptylastline');
end;

function TGpHTMLButtonElement.GetForm: TGpElement;
begin
  Result := FormOwnerOf(Self);
end;

procedure TGpHTMLButtonElement.ActivationBehavior(AEvent: TGpEvent);
var
  F: TGpElement;
begin
  // 28.e/51: mousedown focuses; submit/reset buttons act on click.
  if (AEvent = nil) or Disabled then
    Exit;
  if AEvent.&Type = 'mousedown' then
  begin
    inherited ActivationBehavior(AEvent);
    Exit;
  end;
  if AEvent.&Type <> 'click' then
    Exit;
  F := FormOwnerOf(Self);
  if not (F is TGpHTMLFormElement) then
    Exit;
  if &Type = 'submit' then
    TGpHTMLFormElement(F).RequestSubmit(Self)
  else if &Type = 'reset' then
    TGpHTMLFormElement(F).Reset;
end;

function TGpHTMLButtonElement.GetWillValidate: Boolean;
begin
  Result := False; // barred from constraint validation
end;

function TGpHTMLButtonElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLButtonElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLButtonElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLButtonElement.GetCommandForElement: TGpElement;
begin
  Result := FCommandForElement;
end;

procedure TGpHTMLButtonElement.SetCommandForElement(const AValue: TGpElement);
begin
  FCommandForElement := AValue;
end;

function TGpHTMLButtonElement.GetCommand: string;
begin
  Result := ReflectString(Self, 'command');
end;

procedure TGpHTMLButtonElement.SetCommand(const AValue: string);
begin
  ReflectSetString(Self, 'command', AValue);
end;

function TGpHTMLButtonElement.CheckValidity: Boolean;
begin
  Result := True;
end;

function TGpHTMLButtonElement.ReportValidity: Boolean;
begin
  Result := True;
end;

procedure TGpHTMLButtonElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

function TGpHTMLCanvasElement.GetMozOpaque: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'mozopaque');
end;

procedure TGpHTMLCanvasElement.SetMozOpaque(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'mozopaque', AValue);
end;

function TGpHTMLCanvasElement.GetMozPrintCallback: TObject;
begin
  Result := FMozPrintCallback;
end;

procedure TGpHTMLCanvasElement.SetMozPrintCallback(const AValue: TObject);
begin
  FMozPrintCallback := AValue;
end;

function TGpHTMLCanvasElement.GetContext(AContextId: string; AContextOptions: TObject = nil): TObject;
begin
  Result := nil;
end;

function TGpHTMLCanvasElement.ToDataURL(AType: string = ''; AEncoderOptions: TObject = nil): string;
begin
  Result := '';
end;

procedure TGpHTMLCanvasElement.ToBlob(ACallback: TObject; AType: string = ''; AEncoderOptions: TObject = nil);
begin
end;

function TGpHTMLCanvasElement.CaptureStream(AFrameRate: Double = 0): TObject;
begin
  Result := nil;
end;

procedure TGpHTMLCanvasElement.PrintToPDF(ACanvases: TGpNodeList; AStream: TObject);
begin
end;

function TGpHTMLCanvasElement.TransferControlToOffscreen: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLDialogElement.Show;
begin
  Open := True;
end;

procedure TGpHTMLDialogElement.ShowModal;
begin
  // Top-layer behavior staged; presence/open state only.
  Open := True;
end;

procedure TGpHTMLDialogElement.Close(AReturnValue: string = '');
var
  Ev: TGpEvent;
begin
  if not Open then
    Exit;
  if AReturnValue <> '' then
    ReturnValue := AReturnValue;
  Open := False;
  // close fires after the open attribute is removed (LS dialog-closing
  // steps; Gecko queues it as a task, the engine fires synchronously).
  Ev := TGpEvent.Create('close', False, False, False);
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpHTMLDialogElement.RequestClose(AReturnValue: string = '');
begin
  // Staged: dialogs have no close watcher/cancel event yet, so the
  // request closes directly (PLAN 64.b).
  Close(AReturnValue);
end;

function TGpHTMLEmbedElement.GetSVGDocument: TGpDocument;
begin
  Result := nil;
end;

function TGpHTMLFieldSetElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLFieldSetElement.GetType: string;
begin
  Result := ReflectString(Self, 'type');
end;

function TGpHTMLFieldSetElement.GetElements: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, '');
end;

function TGpHTMLFieldSetElement.GetWillValidate: Boolean;
begin
  Result := False; // barred from constraint validation
end;

function TGpHTMLFieldSetElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLFieldSetElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLFieldSetElement.CheckValidity: Boolean;
begin
  Result := True;
end;

function TGpHTMLFieldSetElement.ReportValidity: Boolean;
begin
  Result := True;
end;

procedure TGpHTMLFieldSetElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

function TGpHTMLFontElement.GetColor: string;
begin
  Result := ReflectString(Self, 'color');
end;

procedure TGpHTMLFontElement.SetColor(const AValue: string);
begin
  ReflectSetString(Self, 'color', AValue);
end;

function TGpHTMLFontElement.GetFace: string;
begin
  Result := ReflectString(Self, 'face');
end;

procedure TGpHTMLFontElement.SetFace(const AValue: string);
begin
  ReflectSetString(Self, 'face', AValue);
end;

function TGpHTMLFontElement.GetSize: string;
begin
  Result := ReflectString(Self, 'size');
end;

procedure TGpHTMLFontElement.SetSize(const AValue: string);
begin
  ReflectSetString(Self, 'size', AValue);
end;

function TGpHTMLFormElement.GetRelList: TObject;
begin
  Result := nil;
end;

function TGpHTMLFormElement.GetElements: TGpHTMLFormControlsCollection;
begin
  if FElementsColl = nil then
    FElementsColl := TGpHTMLFormControlsCollection.Create(Self);
  Result := FElementsColl;
end;

function TGpHTMLFormElement.GetLength: Integer;
begin
  Result := ReflectLongAttr(Self, 'length', 0);
end;

// name content-attribute reflections (51). These shadow TGpNode.Name
// (the node name) on form-associated elements, whose WebIDL `name` is
// the content attribute.
function TGpHTMLInputElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLInputElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLSelectElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLSelectElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLTextAreaElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLTextAreaElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLButtonElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLButtonElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLOutputElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLOutputElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLFieldSetElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLFieldSetElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLObjectElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLObjectElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

function TGpHTMLFormElement.GetName: string;
begin Result := ReflectString(Self, 'name'); end;

procedure TGpHTMLFormElement.SetName(const AValue: string);
begin ReflectSetString(Self, 'name', AValue); end;

// Listed elements of AForm in tree order (51).
procedure CollectListedControls(ANode: TGpNode; AList: TList<TGpElement>);
var
  C: TGpNode;
begin
  if ANode = nil then
    Exit;
  if (ANode.Kind = gpNodeElement) and
     ((ANode is TGpHTMLInputElement) or (ANode is TGpHTMLSelectElement) or
      (ANode is TGpHTMLTextAreaElement) or (ANode is TGpHTMLButtonElement) or
      (ANode is TGpHTMLOutputElement)) then
    AList.Add(TGpElement(ANode));
  for C in ANode.ChildNodes do
    CollectListedControls(C, AList);
end;

function TGpHTMLFormElement.ValidateFormInteractive: TGpElement;
var
  List: TList<TGpElement>;
  El: TGpElement;
  Ev: TGpEvent;
begin
  Result := nil;
  List := TList<TGpElement>.Create;
  try
    CollectListedControls(Self, List);
    for El in List do
    begin
      if El.IsValidityCandidate and not El.IsValid then
      begin
        Ev := TGpEvent.Create('invalid', False, True, False);
        try
          El.DispatchEvent(Ev);
        finally
          Ev.Free;
        end;
        if Result = nil then
          Result := El;
      end;
    end;
  finally
    List.Free;
  end;
end;

procedure AddFormEntry(var AResult: TArray<TGpFormDataEntry>;
  const AName, AValue: string);
begin
  SetLength(AResult, Length(AResult) + 1);
  AResult[High(AResult)].Name := AName;
  AResult[High(AResult)].Value := AValue;
  AResult[High(AResult)].Filename := '';
end;

function TGpHTMLFormElement.GetFormData(ASubmitter: TGpElement = nil): TArray<TGpFormDataEntry>;
var
  List: TList<TGpElement>;
  El: TGpElement;
  I: Integer;

begin
  Result := nil;
  List := TList<TGpElement>.Create;
  try
    CollectListedControls(Self, List);
    for El in List do
    begin
      if El is TGpHTMLInputElement then
      begin
        var Inp := TGpHTMLInputElement(El);
        if Inp.Disabled or (Inp.Name = '') then
          Continue;
        var T := Inp.&Type;
        if (T = 'checkbox') or (T = 'radio') then
        begin
          if Inp.Checked then
          begin
            if Inp.HasAttribute('value') then
              AddFormEntry(Result, Inp.Name, Inp.Value)
            else
              AddFormEntry(Result, Inp.Name, 'on');
          end;
        end
        else if (T = 'submit') or (T = 'button') or (T = 'reset') then
        begin
          if El = ASubmitter then
            AddFormEntry(Result, Inp.Name, Inp.Value);
        end
        else if T = 'image' then
        begin
          if El = ASubmitter then
          begin
            AddFormEntry(Result, Inp.Name + '.x', '0'); // click coordinates staged
            AddFormEntry(Result, Inp.Name + '.y', '0');
          end;
        end
        else if T = 'file' then
          AddFormEntry(Result, Inp.Name, '') // file contents staged (no picker)
        else
          AddFormEntry(Result, Inp.Name, Inp.Value);
      end
      else if El is TGpHTMLSelectElement then
      begin
        var Sel := TGpHTMLSelectElement(El);
        if Sel.Disabled or (Sel.Name = '') then
          Continue;
        var Opts := Sel.GetElementsByTagName('option');
        try
          for I := 0 to Opts.Length - 1 do
          begin
            var Opt := TGpHTMLOptionElement(Opts.Item(I));
            if Opt.Selected then
              AddFormEntry(Result, Sel.Name, Opt.Value);
          end;
        finally
          Opts.Free;
        end;
      end
      else if El is TGpHTMLTextAreaElement then
      begin
        var TA := TGpHTMLTextAreaElement(El);
        if TA.Disabled or (TA.Name = '') then
          Continue;
        var V := StringReplace(TA.Value, #13#10, #10, [rfReplaceAll]);
        V := StringReplace(V, #10, #13#10, [rfReplaceAll]);
        AddFormEntry(Result, TA.Name, V);
      end
      else if El is TGpHTMLButtonElement then
      begin
        var Btn := TGpHTMLButtonElement(El);
        if (El <> ASubmitter) or Btn.Disabled or (Btn.Name = '') then
          Continue;
        AddFormEntry(Result, Btn.Name, Btn.Value);
      end
      else if El is TGpHTMLOutputElement then
      begin
        if El.GetAttributeOrDefault('name', '') <> '' then
          AddFormEntry(Result, El.GetAttributeOrDefault('name', ''), El.TextContent);
      end;
    end;
  finally
    List.Free;
  end;
end;

procedure TGpHTMLFormElement.SubmitForm(ASubmitter: TGpElement);
var
  Doc: TGpDocument;
  Method, ActionUrl, TargetUrl, Encoded: string;
  Entries: TArray<TGpFormDataEntry>;
  Params: TGpUrlSearchParams;
  Entry: TGpFormDataEntry;
  Base, Resolved: TGpUrl;
begin
  Doc := OwnerDocument;
  if Doc = nil then
    Exit;
  Method := LowerCase(Trim(GetMethod));
  ActionUrl := Action; // resolved absolute, '' when no action resolves
  TargetUrl := Self.Target;
  if ASubmitter is TGpHTMLInputElement then
  begin
    var MI := TGpHTMLInputElement(ASubmitter);
    if MI.FormMethod <> '' then
      Method := LowerCase(Trim(MI.FormMethod));
    if MI.FormAction <> '' then
    begin
      ActionUrl := MI.FormAction;
      if TGpUrl.TryParse(Doc.URL, Base) and TGpUrl.TryResolve(Base, ActionUrl, Resolved) then
        ActionUrl := Resolved.Serialize;
    end;
    if MI.FormTarget <> '' then
      TargetUrl := MI.FormTarget;
  end
  else if ASubmitter is TGpHTMLButtonElement then
  begin
    var MB := TGpHTMLButtonElement(ASubmitter);
    if MB.FormMethod <> '' then
      Method := LowerCase(Trim(MB.FormMethod));
    if MB.FormAction <> '' then
    begin
      ActionUrl := MB.FormAction;
      if TGpUrl.TryParse(Doc.URL, Base) and TGpUrl.TryResolve(Base, ActionUrl, Resolved) then
        ActionUrl := Resolved.Serialize;
    end;
    if MB.FormTarget <> '' then
      TargetUrl := MB.FormTarget;
  end;
  if ActionUrl = '' then
    ActionUrl := Doc.URL;
  if Method = 'dialog' then
    Exit; // dialog submission staged (no navigation)
  if Method <> 'post' then
    Method := 'get';
  Entries := GetFormData(ASubmitter);
  Params := TGpUrlSearchParams.Create;
  try
    for Entry in Entries do
      Params.Append(Entry.Name, Entry.Value);
    Encoded := Params.Serialize;
  finally
    Params.Free;
  end;
  if Method = 'get' then
  begin
    if Encoded <> '' then
    begin
      if Pos('?', ActionUrl) > 0 then
        ActionUrl := ActionUrl + '&' + Encoded
      else
        ActionUrl := ActionUrl + '?' + Encoded;
    end;
    GpRequestDocumentNavigation(Doc, ActionUrl, TargetUrl, Doc.URL);
  end
  else
    // POST: the body rides on the navigation request (51); the loader
    // itself is GET-only today, so the browsing context loads the
    // action URL and the body is staged (see BrowsingContext).
    GpRequestDocumentNavigation(Doc, ActionUrl, TargetUrl, Doc.URL,
      gpNavKindNavigate, 'POST', Encoded);
end;

procedure TGpHTMLFormElement.Submit;
begin
  // Legacy submit(): navigates without validation or the submit event.
  SubmitForm(nil);
end;

procedure TGpHTMLFormElement.RequestSubmit(ASubmitter: TGpElement = nil);
var
  Init: TGpSubmitEventInit;
  Ev: TGpSubmitEvent;
  FirstInvalid: TGpElement;
  SkipValidation: Boolean;
begin
  // 28.e/49/51: interactive validation (unless novalidate), then the
  // cancelable bubbling submit event, then navigation with form data.
  SkipValidation := NoValidate or
    ((ASubmitter <> nil) and ASubmitter.HasAttribute('formnovalidate'));
  if not SkipValidation then
  begin
    FirstInvalid := ValidateFormInteractive;
    if FirstInvalid <> nil then
    begin
      FirstInvalid.Focus;
      Exit;
    end;
  end;
  Init := TGpSubmitEventInit.Default;
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.Submitter := ASubmitter;
  Ev := TGpSubmitEvent.Create('submit', Init);
  try
    if not DispatchEvent(Ev) then
      Exit;
  finally
    Ev.Free;
  end;
  SubmitForm(ASubmitter);
end;

procedure TGpHTMLFormElement.Reset;
var
  Ev: TGpEvent;
  List: TList<TGpElement>;
  El: TGpElement;

  procedure ResetOptions(ASelect: TGpHTMLSelectElement);
  var
    Opts: TGpHTMLCollection;
    I: Integer;
  begin
    Opts := ASelect.GetElementsByTagName('option');
    try
      for I := 0 to Opts.Length - 1 do
      begin
        var Opt := TGpHTMLOptionElement(Opts.Item(I));
        Opt.Selected := Opt.DefaultSelected;
      end;
    finally
      Opts.Free;
    end;
  end;

begin
  // 51: cancelable reset event first, then restore default values.
  Ev := TGpEvent.Create('reset', True, True, False);
  try
    if not DispatchEvent(Ev) then
      Exit;
  finally
    Ev.Free;
  end;
  List := TList<TGpElement>.Create;
  try
    CollectListedControls(Self, List);
    for El in List do
    begin
      if El is TGpHTMLInputElement then
      begin
        var Inp := TGpHTMLInputElement(El);
        Inp.Value := Inp.DefaultValue;
        Inp.Checked := Inp.DefaultChecked;
        Inp.FUserEditedSinceFocus := False;
        Inp.SelectionStart := Inp.SelectionStart; // clamp to new length
        Inp.SelectionEnd := Inp.SelectionEnd;
      end
      else if El is TGpHTMLTextAreaElement then
      begin
        var TA := TGpHTMLTextAreaElement(El);
        TA.Value := TA.DefaultValue;
        TA.FUserEditedSinceFocus := False;
        TA.SelectionStart := TA.SelectionStart;
        TA.SelectionEnd := TA.SelectionEnd;
      end
      else if El is TGpHTMLSelectElement then
        ResetOptions(TGpHTMLSelectElement(El));
    end;
  finally
    List.Free;
  end;
end;

function TGpHTMLFormElement.CheckValidity: Boolean;
begin
  // Fires invalid events on invalid candidates (51); novalidate does
  // not bar programmatic checkValidity.
  Result := ValidateFormInteractive = nil;
end;

function TGpHTMLFormElement.ReportValidity: Boolean;
var
  FirstInvalid: TGpElement;
begin
  if NoValidate then
    Exit(True);
  FirstInvalid := ValidateFormInteractive;
  if FirstInvalid <> nil then
  begin
    FirstInvalid.Focus;
    Exit(False);
  end;
  Result := True;
end;

function TGpHTMLFrameElement.GetContentDocument: TGpDocument;
begin
  Result := FContentDocument;
end;

function TGpHTMLFrameElement.GetContentWindow: TObject;
begin
  Result := FContentWindow;
end;

function TGpHTMLIFrameElement.GetContentDocument: TGpDocument;
begin
  Result := FContentDocument;
end;

function TGpHTMLIFrameElement.GetContentWindow: TObject;
begin
  Result := FContentWindow;
end;

destructor TGpHTMLFrameElement.Destroy;
begin
  if Assigned(FFrameDestroyHook) then
    FFrameDestroyHook();
  inherited Destroy;
end;

destructor TGpHTMLIFrameElement.Destroy;
begin
  if Assigned(FFrameDestroyHook) then
    FFrameDestroyHook();
  inherited Destroy;
end;

procedure GpAttachFrameContext(AElement: TGpElement; AContext: TObject; ADocument: TGpDocument;
  const ALoadHook: TGpFrameLoadHook; const ADestroyHook: TProc);
begin
  if AElement is TGpHTMLIFrameElement then
  begin
    TGpHTMLIFrameElement(AElement).FContentWindow := AContext;
    TGpHTMLIFrameElement(AElement).FContentDocument := ADocument;
    TGpHTMLIFrameElement(AElement).FFrameLoadHook := ALoadHook;
    TGpHTMLIFrameElement(AElement).FFrameDestroyHook := ADestroyHook;
  end
  else if AElement is TGpHTMLFrameElement then
  begin
    TGpHTMLFrameElement(AElement).FContentWindow := AContext;
    TGpHTMLFrameElement(AElement).FContentDocument := ADocument;
    TGpHTMLFrameElement(AElement).FFrameLoadHook := ALoadHook;
    TGpHTMLFrameElement(AElement).FFrameDestroyHook := ADestroyHook;
  end;
end;

procedure GpDetachFrameContext(AElement: TGpElement);
begin
  GpAttachFrameContext(AElement, nil, nil, nil);
end;

procedure GpSetFrameContentDocument(AElement: TGpElement; ADocument: TGpDocument);
begin
  if AElement is TGpHTMLIFrameElement then
    TGpHTMLIFrameElement(AElement).FContentDocument := ADocument
  else if AElement is TGpHTMLFrameElement then
    TGpHTMLFrameElement(AElement).FContentDocument := ADocument;
end;

function GpFrameContentDocument(AElement: TGpElement): TGpDocument;
begin
  Result := nil;
  if AElement is TGpHTMLIFrameElement then
    Result := TGpHTMLIFrameElement(AElement).FContentDocument
  else if AElement is TGpHTMLFrameElement then
    Result := TGpHTMLFrameElement(AElement).FContentDocument;
end;

function GpFrameContextObject(AElement: TGpElement): TObject;
begin
  Result := nil;
  if AElement is TGpHTMLIFrameElement then
    Result := TGpHTMLIFrameElement(AElement).FContentWindow
  else if AElement is TGpHTMLFrameElement then
    Result := TGpHTMLFrameElement(AElement).FContentWindow;
end;

function TGpHTMLIFrameElement.GetFeaturePolicy: TObject;
begin
  Result := nil;
end;

function TGpHTMLIFrameElement.GetSVGDocument: TGpDocument;
begin
  Result := nil;
end;

function TGpHTMLImageElement.GetNaturalWidth: Integer;
begin
  Result := ReflectLongAttr(Self, 'naturalwidth', 0);
end;

function TGpHTMLImageElement.GetNaturalHeight: Integer;
begin
  Result := ReflectLongAttr(Self, 'naturalheight', 0);
end;

function TGpHTMLImageElement.GetComplete: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'complete');
end;

function TGpHTMLImageElement.GetHspace: Integer;
begin
  Result := ReflectLongAttr(Self, 'hspace', 0);
end;

procedure TGpHTMLImageElement.SetHspace(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'hspace', AValue);
end;

function TGpHTMLImageElement.GetVspace: Integer;
begin
  Result := ReflectLongAttr(Self, 'vspace', 0);
end;

procedure TGpHTMLImageElement.SetVspace(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'vspace', AValue);
end;

function TGpHTMLImageElement.GetBorder: string;
begin
  Result := ReflectString(Self, 'border');
end;

procedure TGpHTMLImageElement.SetBorder(const AValue: string);
begin
  ReflectSetString(Self, 'border', AValue);
end;

function TGpHTMLImageElement.GetCurrentSrc: string;
begin
  Result := ReflectString(Self, 'currentsrc');
end;

function TGpHTMLImageElement.GetX: Integer;
begin
  Result := ReflectLongAttr(Self, 'x', 0);
end;

function TGpHTMLImageElement.GetY: Integer;
begin
  Result := ReflectLongAttr(Self, 'y', 0);
end;

function TGpHTMLImageElement.Decode: TObject;
begin
  Result := nil;
end;

function TGpHTMLImageElement.RecognizeCurrentImageText: TObject;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetAlpha: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'alpha');
end;

procedure TGpHTMLInputElement.SetAlpha(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'alpha', AValue);
end;

function TGpHTMLInputElement.GetCapture: string;
begin
  Result := ReflectString(Self, 'capture');
end;

procedure TGpHTMLInputElement.SetCapture(const AValue: string);
begin
  ReflectSetString(Self, 'capture', AValue);
end;

function TGpHTMLInputElement.GetColorSpace: string;
begin
  Result := ReflectString(Self, 'colorspace');
end;

procedure TGpHTMLInputElement.SetColorSpace(const AValue: string);
begin
  ReflectSetString(Self, 'colorspace', AValue);
end;

function TGpHTMLInputElement.GetForm: TGpElement;
begin
  Result := FormOwnerOf(Self);
end;

procedure TGpHTMLInputElement.ActivationBehavior(AEvent: TGpEvent);
var
  T: string;
  F: TGpElement;
  WasChecked: Boolean;
begin
  // 28.e/51 activation behavior: mousedown focuses (inherited), keydown
  // edits text-like controls, click toggles/submits/resets.
  if (AEvent = nil) or Disabled then
    Exit;
  if AEvent.&Type = 'mousedown' then
  begin
    inherited ActivationBehavior(AEvent);
    Exit;
  end;
  if (AEvent.&Type = 'keydown') and (AEvent is TGpKeyboardEvent) then
  begin
    EditableKeyDownDefault(Self, TGpKeyboardEvent(AEvent).Key);
    Exit;
  end;
  if AEvent.&Type <> 'click' then
    Exit;
  T := &Type;
  if T = 'checkbox' then
  begin
    Checked := not Checked;
    FireControlInputEvent(Self, '', '');
    FireControlChangeEvent(Self);
  end
  else if T = 'radio' then
  begin
    WasChecked := GetChecked;
    Checked := True;
    UncheckRadioGroup(Self);
    if not WasChecked then
    begin
      FireControlInputEvent(Self, '', '');
      FireControlChangeEvent(Self);
    end;
  end
  else if (T = 'submit') or (T = 'image') then
  begin
    F := FormOwnerOf(Self);
    if F is TGpHTMLFormElement then
      TGpHTMLFormElement(F).RequestSubmit(Self);
  end
  else if T = 'reset' then
  begin
    F := FormOwnerOf(Self);
    if F is TGpHTMLFormElement then
      TGpHTMLFormElement(F).Reset;
  end;
  // button/file etc.: activation staged (no picker).
end;

function TGpHTMLInputElement.GetFiles: TObject;
begin
  Result := FFiles;
end;

procedure TGpHTMLInputElement.SetFiles(const AValue: TObject);
begin
  FFiles := AValue;
end;

function TGpHTMLInputElement.GetFormAction: string;
begin
  Result := ReflectString(Self, 'formaction');
end;

procedure TGpHTMLInputElement.SetFormAction(const AValue: string);
begin
  ReflectSetString(Self, 'formaction', AValue);
end;

function TGpHTMLInputElement.GetFormEnctype: string;
begin
  Result := ReflectString(Self, 'formenctype');
end;

procedure TGpHTMLInputElement.SetFormEnctype(const AValue: string);
begin
  ReflectSetString(Self, 'formenctype', AValue);
end;

function TGpHTMLInputElement.GetFormMethod: string;
begin
  Result := ReflectString(Self, 'formmethod');
end;

procedure TGpHTMLInputElement.SetFormMethod(const AValue: string);
begin
  ReflectSetString(Self, 'formmethod', AValue);
end;

function TGpHTMLInputElement.GetFormNoValidate: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'formnovalidate');
end;

procedure TGpHTMLInputElement.SetFormNoValidate(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'formnovalidate', AValue);
end;

function TGpHTMLInputElement.GetFormTarget: string;
begin
  Result := ReflectString(Self, 'formtarget');
end;

procedure TGpHTMLInputElement.SetFormTarget(const AValue: string);
begin
  ReflectSetString(Self, 'formtarget', AValue);
end;

function TGpHTMLInputElement.GetIndeterminate: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'indeterminate');
end;

procedure TGpHTMLInputElement.SetIndeterminate(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'indeterminate', AValue);
end;

function TGpHTMLInputElement.GetList: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetValueAsDate: TObject;
begin
  Result := FValueAsDate;
end;

procedure TGpHTMLInputElement.SetValueAsDate(const AValue: TObject);
begin
  FValueAsDate := AValue;
end;

function TGpHTMLInputElement.GetValueAsNumber: Double;
begin
  Result := ReflectDoubleAttr(Self, 'valueasnumber', 0);
end;

procedure TGpHTMLInputElement.SetValueAsNumber(const AValue: Double);
begin
  ReflectSetDoubleAttr(Self, 'valueasnumber', AValue);
end;

function TGpHTMLInputElement.GetWillValidate: Boolean;
begin
  Result := IsValidityCandidate;
end;

function TGpHTMLInputElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLInputElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLInputElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetSelectionStart: Integer;
begin
  // Caret fields (51), clamped to the current value length.
  Result := ClampSelection(FSelStart, Length(GetValue));
end;

procedure TGpHTMLInputElement.SetSelectionStart(const AValue: Integer);
begin
  FSelStart := ClampSelection(AValue, Length(GetValue));
  if FSelEnd < FSelStart then
    FSelEnd := FSelStart;
end;

function TGpHTMLInputElement.GetSelectionEnd: Integer;
begin
  Result := ClampSelection(FSelEnd, Length(GetValue));
end;

procedure TGpHTMLInputElement.SetSelectionEnd(const AValue: Integer);
begin
  FSelEnd := ClampSelection(AValue, Length(GetValue));
  if FSelStart > FSelEnd then
    FSelStart := FSelEnd;
end;

function TGpHTMLInputElement.GetSelectionDirection: string;
begin
  Result := ReflectString(Self, 'selectiondirection');
end;

procedure TGpHTMLInputElement.SetSelectionDirection(const AValue: string);
begin
  ReflectSetString(Self, 'selectiondirection', AValue);
end;

function TGpHTMLInputElement.GetControllers: TObject;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetTextLength: Integer;
begin
  Result := ReflectLongAttr(Self, 'textlength', 0);
end;

function TGpHTMLInputElement.GetHasBeenTypePassword: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'hasbeentypepassword');
end;

function TGpHTMLInputElement.GetPreviewValue: string;
begin
  Result := ReflectString(Self, 'previewvalue');
end;

procedure TGpHTMLInputElement.SetPreviewValue(const AValue: string);
begin
  ReflectSetString(Self, 'previewvalue', AValue);
end;

function TGpHTMLInputElement.GetAutofillState: string;
begin
  Result := ReflectString(Self, 'autofillstate');
end;

procedure TGpHTMLInputElement.SetAutofillState(const AValue: string);
begin
  ReflectSetString(Self, 'autofillstate', AValue);
end;

function TGpHTMLInputElement.GetLastInteractiveValue: string;
begin
  Result := ReflectString(Self, 'lastinteractivevalue');
end;

function TGpHTMLInputElement.GetRevealPassword: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'revealpassword');
end;

procedure TGpHTMLInputElement.SetRevealPassword(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'revealpassword', AValue);
end;

function TGpHTMLInputElement.GetWebkitEntries: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetWebkitdirectory: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'webkitdirectory');
end;

procedure TGpHTMLInputElement.SetWebkitdirectory(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'webkitdirectory', AValue);
end;

function TGpHTMLInputElement.GetDateTimeBoxElement: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetEyeDropper: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'eyedropper');
end;

procedure TGpHTMLInputElement.SetEyeDropper(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'eyedropper', AValue);
end;

procedure TGpHTMLInputElement.StepUp(AN: Integer = 1);
begin
  InputApplyStep(Self, AN);
end;

procedure TGpHTMLInputElement.StepDown(AN: Integer = 1);
begin
  InputApplyStep(Self, -AN);
end;

function TGpHTMLInputElement.CheckValidity: Boolean;
begin
  // 31.a validity subset (see IsValid); barred controls are valid.
  Result := (not IsValidityCandidate) or IsValid;
end;

function TGpHTMLInputElement.ReportValidity: Boolean;
begin
  Result := CheckValidity; // no interactive reporting UI yet (51)
end;

procedure TGpHTMLInputElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

procedure TGpHTMLInputElement.Select;
begin
  EditableSelectAll(Self);
end;

procedure TGpHTMLInputElement.SetRangeText(AReplacement: string);
var
  V: string;
  S, E: Integer;
begin
  // One-arg form: replace the current selection, "preserve" mode anchored
  // at the selection itself (Gecko passes Some(start), Some(end)).
  if EditableParts(Self, V, S, E) then
    EditableSetRangeText(Self, AReplacement, S, E, 'preserve');
end;

procedure TGpHTMLInputElement.SetRangeText(AReplacement: string; AStart: Integer; AEnd: Integer; const ASelectionMode: string);
begin
  EditableSetRangeText(Self, AReplacement, AStart, AEnd, ASelectionMode);
end;

procedure TGpHTMLInputElement.SetSelectionRange(AStart: Integer; AEnd: Integer; ADirection: string = '');
begin
  // Direction is staged (always forward); out-of-range clamps.
  SelectionStart := AStart;
  SelectionEnd := AEnd;
  if SelectionStart > SelectionEnd then
    SelectionEnd := SelectionStart;
end;

procedure TGpHTMLInputElement.CommitPendingChange;
begin
  if FUserEditedSinceFocus then
  begin
    FUserEditedSinceFocus := False;
    FireControlChangeEvent(Self);
  end;
end;

function TGpHTMLInputElement.ExecEditingCommand(const ACommand: string;
  AShowUI: Boolean; const AValue: string): Boolean;
begin
  Result := EditableExecCommand(Self, ACommand);
end;

function TGpHTMLInputElement.SupportsEditingCommand(const ACommand: string): Boolean;
begin
  Result := InputIsTextLike(GetInputType) and not Disabled and
    ((ACommand = 'copy') or (ACommand = 'selectall') or not GetReadOnly);
end;

function TGpHTMLInputElement.DropText(const AText: string): Boolean;
begin
  Result := EditableInsertAtCaret(Self, AText, 'insertFromDrop');
end;

procedure TGpHTMLInputElement.ShowPicker;
begin
end;

function TGpHTMLInputElement.MozGetFileNameArray: TArray<string>;
begin
  Result := nil;
end;

procedure TGpHTMLInputElement.MozSetFileNameArray(AFileNames: TArray<string>);
begin
end;

procedure TGpHTMLInputElement.MozSetFileArray(AFiles: TGpNodeList);
begin
end;

procedure TGpHTMLInputElement.MozSetDirectory(ADirectoryPath: string);
begin
end;

procedure TGpHTMLInputElement.MozSetDndFilesAndDirectories(AList: TGpNodeList);
begin
end;

function TGpHTMLInputElement.GetFilesAndDirectories: TObject;
begin
  Result := nil;
end;

function TGpHTMLInputElement.MozIsTextField(AAExcludePassword: Boolean): Boolean;
begin
  Result := False;
end;

function TGpHTMLInputElement.GetAutocompleteInfo: TObject;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetDateTimeInputBoxValue: TObject;
begin
  Result := nil;
end;

function TGpHTMLInputElement.GetMinimum: Double;
begin
  Result := 0;
end;

function TGpHTMLInputElement.GetMaximum: Double;
begin
  Result := 0;
end;

procedure TGpHTMLInputElement.OpenDateTimePicker(AInitialValue: TObject = nil);
begin
end;

procedure TGpHTMLInputElement.CloseDateTimePicker;
begin
end;

procedure TGpHTMLInputElement.SetOpenState(AAIsOpen: Boolean);
begin
end;

procedure TGpHTMLInputElement.SetFocusState(AAIsFocused: Boolean);
begin
end;

procedure TGpHTMLInputElement.UpdateValidityState;
begin
end;

function TGpHTMLInputElement.GetStepBase: Double;
begin
  Result := 0;
end;

function TGpHTMLInputElement.GetStepAsDouble: Double;
begin
  Result := ReflectDoubleAttr(Self, 'step', 1);
end;

function TGpHTMLInputElement.GetColor: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLInputElement.SetUserInputColor(AAColor: TObject);
begin
end;

function IsLabelableElement(AElement: TGpElement): Boolean;
var
  LName, T: string;
begin
  Result := False;
  if AElement = nil then
    Exit;
  LName := LowerCase(AElement.LocalName);
  if (LName = 'button') or (LName = 'select') or (LName = 'textarea') or
     (LName = 'meter') or (LName = 'output') or (LName = 'progress') then
    Exit(True);
  if LName = 'input' then
  begin
    T := LowerCase(AElement.GetAttributeOrDefault('type', 'text'));
    Result := T <> 'hidden';
  end;
end;

function FindLabelableDescendant(ANode: TGpNode): TGpElement;
var
  C: TGpNode;
begin
  Result := nil;
  for C in ANode.ChildNodes do
  begin
    if (C.Kind = gpNodeElement) and IsLabelableElement(TGpElement(C)) then
      Exit(TGpElement(C));
    Result := FindLabelableDescendant(C);
    if Result <> nil then
      Exit;
  end;
end;

function TGpHTMLLabelElement.GetControl: TGpElement;
var
  Doc: TGpDocument;
  ForId: string;
begin
  Result := nil;
  ForId := GetAttributeOrDefault('for', '');
  if ForId <> '' then
  begin
    Doc := OwnerDocument;
    if Doc <> nil then
    begin
      var Found := Doc.GetElementById(ForId);
      if IsLabelableElement(Found) then
        Exit(Found);
    end;
    Exit(nil); // for= present but no labelable match: no control
  end;
  Result := FindLabelableDescendant(Self);
end;

function TGpHTMLLabelElement.GetForm: TGpElement;
var
  Ctl: TGpElement;
  E: TGpElement;
begin
  // The labeled control's form owner when it has one, else the label's
  // own ancestor form (51).
  Result := nil;
  Ctl := GetControl;
  E := Ctl;
  while E <> nil do
  begin
    if E is TGpHTMLFormElement then
      Exit(E);
    E := E.ParentElement;
  end;
  E := Self;
  while E <> nil do
  begin
    if E is TGpHTMLFormElement then
      Exit(E);
    E := E.ParentElement;
  end;
end;

procedure TGpHTMLLabelElement.ActivationBehavior(AEvent: TGpEvent);
var
  Ctl: TGpElement;
begin
  // 51: clicking a label fires a click on its labeled control, unless
  // the click already targeted the control itself.
  if (AEvent = nil) or (AEvent.&Type <> 'click') then
    Exit;
  Ctl := GetControl;
  if (Ctl = nil) or (AEvent.Target = Ctl) then
    Exit;
  if Ctl.HasAttribute('disabled') then
    Exit;
  Ctl.Click;
end;

procedure GpUserEditControl(AElement: TGpElement; const ANewValue: string);
var
  V: string;
  S, E: Integer;
begin
  // Simulated typing (51): replace the whole value, caret to the end,
  // mark pending-change, fire input (never change - that waits for blur).
  if AElement = nil then
    Exit;
  if not EditableParts(AElement, V, S, E) then
    Exit;
  EditableSetValue(AElement, ANewValue, Length(ANewValue), Length(ANewValue));
  FireControlInputEvent(AElement, '', 'insertText');
end;

function GpUserSelectOption(ASelect: TGpElement; AIndex: Integer): Boolean;
var
  Sel: TGpHTMLSelectElement;
begin
  Result := False;
  if not (ASelect is TGpHTMLSelectElement) then
    Exit;
  Sel := TGpHTMLSelectElement(ASelect);
  if (AIndex < 0) or (AIndex >= Sel.Length) then
    Exit;
  Sel.SelectedIndex := AIndex;
  FireControlInputEvent(Sel, '', '');
  FireControlChangeEvent(Sel);
  Result := True;
end;

function TGpHTMLLegendElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLLinkElement.GetRelList: TObject;
begin
  Result := nil;
end;

function TGpHTMLLinkElement.GetSizes: TObject;
begin
  Result := nil;
end;

function TGpHTMLLinkElement.GetBlocking: TObject;
begin
  Result := nil;
end;

function TGpHTMLMapElement.GetAreas: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, 'area');
end;

function TGpHTMLMarqueeElement.GetBehavior: string;
begin
  Result := ReflectString(Self, 'behavior');
end;

procedure TGpHTMLMarqueeElement.SetBehavior(const AValue: string);
begin
  ReflectSetString(Self, 'behavior', AValue);
end;

function TGpHTMLMarqueeElement.GetBgColor: string;
begin
  Result := ReflectString(Self, 'bgcolor');
end;

procedure TGpHTMLMarqueeElement.SetBgColor(const AValue: string);
begin
  ReflectSetString(Self, 'bgcolor', AValue);
end;

function TGpHTMLMarqueeElement.GetDirection: string;
begin
  Result := ReflectString(Self, 'direction');
end;

procedure TGpHTMLMarqueeElement.SetDirection(const AValue: string);
begin
  ReflectSetString(Self, 'direction', AValue);
end;

function TGpHTMLMarqueeElement.GetHeight: string;
begin
  Result := ReflectString(Self, 'height');
end;

procedure TGpHTMLMarqueeElement.SetHeight(const AValue: string);
begin
  ReflectSetString(Self, 'height', AValue);
end;

function TGpHTMLMarqueeElement.GetHspace: Integer;
begin
  Result := ReflectLongAttr(Self, 'hspace', 0);
end;

procedure TGpHTMLMarqueeElement.SetHspace(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'hspace', AValue);
end;

function TGpHTMLMarqueeElement.GetLoop: Integer;
begin
  Result := ReflectLongAttr(Self, 'loop', 0);
end;

procedure TGpHTMLMarqueeElement.SetLoop(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'loop', AValue);
end;

function TGpHTMLMarqueeElement.GetScrollAmount: Integer;
begin
  Result := ReflectLongAttr(Self, 'scrollamount', 0);
end;

procedure TGpHTMLMarqueeElement.SetScrollAmount(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'scrollamount', AValue);
end;

function TGpHTMLMarqueeElement.GetScrollDelay: Integer;
begin
  Result := ReflectLongAttr(Self, 'scrolldelay', 0);
end;

procedure TGpHTMLMarqueeElement.SetScrollDelay(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'scrolldelay', AValue);
end;

function TGpHTMLMarqueeElement.GetTrueSpeed: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'truespeed');
end;

procedure TGpHTMLMarqueeElement.SetTrueSpeed(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'truespeed', AValue);
end;

function TGpHTMLMarqueeElement.GetVspace: Integer;
begin
  Result := ReflectLongAttr(Self, 'vspace', 0);
end;

procedure TGpHTMLMarqueeElement.SetVspace(const AValue: Integer);
begin
  ReflectSetLongAttr(Self, 'vspace', AValue);
end;

function TGpHTMLMarqueeElement.GetWidth: string;
begin
  Result := ReflectString(Self, 'width');
end;

procedure TGpHTMLMarqueeElement.SetWidth(const AValue: string);
begin
  ReflectSetString(Self, 'width', AValue);
end;

procedure TGpHTMLMarqueeElement.Start;
begin
end;

procedure TGpHTMLMarqueeElement.Stop;
begin
end;

function TGpHTMLMediaElement.GetError: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetCurrentSrc: string;
begin
  Result := ResolvedURLAttr(Self, 'src');
end;

function TGpHTMLMediaElement.GetNetworkState: Integer;
begin
  Result := ReflectLongAttr(Self, 'networkstate', 0);
end;

function TGpHTMLMediaElement.GetBuffered: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetReadyState: Integer;
begin
  Result := ReflectLongAttr(Self, 'readystate', 0);
end;

function TGpHTMLMediaElement.GetSeeking: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'seeking');
end;

function TGpHTMLMediaElement.GetCurrentTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'currenttime', 0);
end;

procedure TGpHTMLMediaElement.SetCurrentTime(const AValue: Double);
begin
  ReflectSetDoubleAttr(Self, 'currenttime', AValue);
end;

function TGpHTMLMediaElement.GetDuration: Double;
begin
  Result := ReflectDoubleAttr(Self, 'duration', 0);
end;

function TGpHTMLMediaElement.GetIsEncrypted: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'isencrypted');
end;

function TGpHTMLMediaElement.GetPaused: Boolean;
begin
  // Playback is staged: media is always paused.
  Result := True;
end;

function TGpHTMLMediaElement.GetDefaultPlaybackRate: Double;
begin
  Result := ReflectDoubleAttr(Self, 'defaultplaybackrate', 1);
end;

procedure TGpHTMLMediaElement.SetDefaultPlaybackRate(const AValue: Double);
begin
  ReflectSetDoubleAttr(Self, 'defaultplaybackrate', AValue);
end;

function TGpHTMLMediaElement.GetPlaybackRate: Double;
begin
  Result := ReflectDoubleAttr(Self, 'playbackrate', 1);
end;

procedure TGpHTMLMediaElement.SetPlaybackRate(const AValue: Double);
begin
  ReflectSetDoubleAttr(Self, 'playbackrate', AValue);
end;

function TGpHTMLMediaElement.GetPlayed: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetSeekable: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetEnded: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'ended');
end;

function TGpHTMLMediaElement.GetVolume: Double;
begin
  Result := ReflectDoubleAttr(Self, 'volume', 1);
end;

procedure TGpHTMLMediaElement.SetVolume(const AValue: Double);
begin
  ReflectSetDoubleAttr(Self, 'volume', AValue);
end;

function TGpHTMLMediaElement.GetLoading: string;
begin
  Result := ReflectString(Self, 'loading');
end;

procedure TGpHTMLMediaElement.SetLoading(const AValue: string);
begin
  ReflectSetString(Self, 'loading', AValue);
end;

function TGpHTMLMediaElement.GetAudioTracks: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetVideoTracks: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetTextTracks: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetMozMediaSourceObject: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetSrcObject: TObject;
begin
  Result := FSrcObject;
end;

procedure TGpHTMLMediaElement.SetSrcObject(const AValue: TObject);
begin
  FSrcObject := AValue;
end;

function TGpHTMLMediaElement.GetPreservesPitch: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'preservespitch');
end;

procedure TGpHTMLMediaElement.SetPreservesPitch(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'preservespitch', AValue);
end;

function TGpHTMLMediaElement.GetMozFragmentEnd: Double;
begin
  Result := ReflectDoubleAttr(Self, 'mozfragmentend', 0);
end;

function TGpHTMLMediaElement.GetMediaKeys: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.GetOnencrypted: TGpEventListener;
begin
  Result := FOnencrypted;
end;

procedure TGpHTMLMediaElement.SetOnencrypted(const AValue: TGpEventListener);
begin
  FOnencrypted := AValue;
end;

function TGpHTMLMediaElement.GetOnwaitingforkey: TGpEventListener;
begin
  Result := FOnwaitingforkey;
end;

procedure TGpHTMLMediaElement.SetOnwaitingforkey(const AValue: TGpEventListener);
begin
  FOnwaitingforkey := AValue;
end;

function TGpHTMLMediaElement.GetComputedVolume: Double;
begin
  Result := ReflectDoubleAttr(Self, 'computedvolume', 1);
end;

function TGpHTMLMediaElement.GetComputedMuted: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'computedmuted');
end;

function TGpHTMLMediaElement.GetIsSuspendedByInactiveDocOrDocShell: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'issuspendedbyinactivedocordocshell');
end;

function TGpHTMLMediaElement.GetIsInViewPort: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'isinviewport');
end;

function TGpHTMLMediaElement.GetMutedReasons: Integer;
begin
  Result := ReflectLongAttr(Self, 'mutedreasons', 0);
end;

function TGpHTMLMediaElement.GetIsVideoDecodingSuspended: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'isvideodecodingsuspended');
end;

function TGpHTMLMediaElement.GetTotalVideoPlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'totalvideoplaytime', 0);
end;

function TGpHTMLMediaElement.GetTotalVideoHDRPlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'totalvideohdrplaytime', 0);
end;

function TGpHTMLMediaElement.GetVisiblePlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'visibleplaytime', 0);
end;

function TGpHTMLMediaElement.GetInvisiblePlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'invisibleplaytime', 0);
end;

function TGpHTMLMediaElement.GetTotalAudioPlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'totalaudioplaytime', 0);
end;

function TGpHTMLMediaElement.GetAudiblePlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'audibleplaytime', 0);
end;

function TGpHTMLMediaElement.GetInaudiblePlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'inaudibleplaytime', 0);
end;

function TGpHTMLMediaElement.GetMutedPlayTime: Double;
begin
  Result := ReflectDoubleAttr(Self, 'mutedplaytime', 0);
end;

function TGpHTMLMediaElement.GetSinkId: string;
begin
  Result := ReflectString(Self, 'sinkid');
end;

function TGpHTMLMediaElement.GetAllowedToPlay: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'allowedtoplay');
end;

function TGpHTMLMediaElement.GetMozAudioCaptured: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'mozaudiocaptured');
end;

procedure TGpHTMLMediaElement.Load;
begin
end;

function TGpHTMLMediaElement.CanPlayType(AType: string): string;
begin
  Result := '';
end;

procedure TGpHTMLMediaElement.FastSeek(ATime: Double);
begin
end;

procedure TGpHTMLMediaElement.UpdateCueDisplay;
begin
end;

function TGpHTMLMediaElement.Play: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLMediaElement.Pause;
begin
end;

function TGpHTMLMediaElement.AddTextTrack(AKind: TObject; ALabel: string = ''; ALanguage: string = ''): TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.MozRequestDebugInfo: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLMediaElement.MozEnableDebugLog;
begin
end;

function TGpHTMLMediaElement.MozRequestDebugLog: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.MozGetMetadata: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.SetMediaKeys(AMediaKeys: TObject): TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.SeekToNextFrame: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLMediaElement.SetVisible(AAVisible: Boolean);
begin
end;

function TGpHTMLMediaElement.HasSuspendTaint: Boolean;
begin
  Result := False;
end;

procedure TGpHTMLMediaElement.SetFormatDiagnosticsReportForMimeType(AMimeType: string; AError: TObject);
begin
end;

procedure TGpHTMLMediaElement.SetDecodeError(AError: string);
begin
end;

procedure TGpHTMLMediaElement.SetAudioSinkFailedStartup;
begin
end;

function TGpHTMLMediaElement.SetSinkId(ASinkId: string): TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.CaptureStream: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.MozCaptureStream: TObject;
begin
  Result := nil;
end;

function TGpHTMLMediaElement.MozCaptureStreamUntilEnded: TObject;
begin
  Result := nil;
end;

function TGpHTMLMeterElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLObjectElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLObjectElement.GetContentDocument: TGpDocument;
begin
  Result := nil;
end;

function TGpHTMLObjectElement.GetContentWindow: TObject;
begin
  Result := nil;
end;

function TGpHTMLObjectElement.GetWillValidate: Boolean;
begin
  Result := False; // barred from constraint validation
end;

function TGpHTMLObjectElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLObjectElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLObjectElement.CheckValidity: Boolean;
begin
  Result := True;
end;

function TGpHTMLObjectElement.ReportValidity: Boolean;
begin
  Result := True;
end;

procedure TGpHTMLObjectElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

function TGpHTMLObjectElement.GetSVGDocument: TGpDocument;
begin
  Result := nil;
end;

function TGpHTMLOptGroupElement.GetRenderedLabel: string;
begin
  Result := ReflectString(Self, 'renderedlabel');
end;

function TGpHTMLOptionElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLOptionElement.GetRenderedLabel: string;
begin
  Result := ReflectString(Self, 'renderedlabel');
end;

function TGpHTMLOutputElement.GetHtmlFor: TObject;
begin
  Result := nil;
end;

function TGpHTMLOutputElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLOutputElement.GetType: string;
begin
  Result := ReflectString(Self, 'type');
  if Result = '' then
    Result := 'text';
end;

function TGpHTMLOutputElement.GetWillValidate: Boolean;
begin
  Result := False; // barred from constraint validation
end;

function TGpHTMLOutputElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLOutputElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLOutputElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLOutputElement.CheckValidity: Boolean;
begin
  Result := True;
end;

function TGpHTMLOutputElement.ReportValidity: Boolean;
begin
  Result := True;
end;

procedure TGpHTMLOutputElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

function TGpHTMLProgressElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLScriptElement.GetBlocking: TObject;
begin
  Result := nil;
end;

function TGpHTMLScriptElement.GetInnerText: string;
begin
  Result := ReflectString(Self, 'innertext');
end;

procedure TGpHTMLScriptElement.SetInnerText(const AValue: string);
begin
  ReflectSetString(Self, 'innertext', AValue);
end;

function TGpHTMLScriptElement.Supports(AType: string): Boolean;
begin
  Result := False;
end;

function TGpHTMLSelectElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLSelectElement.GetSelectedOptions: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, '');
end;

function TGpHTMLSelectElement.GetWillValidate: Boolean;
begin
  Result := IsValidityCandidate;
end;

function TGpHTMLSelectElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLSelectElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLSelectElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLSelectElement.GetIsCombobox: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'iscombobox');
end;

function TGpHTMLSelectElement.GetOpenInParentProcess: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'openinparentprocess');
end;

procedure TGpHTMLSelectElement.SetOpenInParentProcess(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'openinparentprocess', AValue);
end;

function TGpHTMLSelectElement.GetPreviewValue: string;
begin
  Result := ReflectString(Self, 'previewvalue');
end;

procedure TGpHTMLSelectElement.SetPreviewValue(const AValue: string);
begin
  ReflectSetString(Self, 'previewvalue', AValue);
end;

function TGpHTMLSelectElement.GetAutofillState: string;
begin
  Result := ReflectString(Self, 'autofillstate');
end;

procedure TGpHTMLSelectElement.SetAutofillState(const AValue: string);
begin
  ReflectSetString(Self, 'autofillstate', AValue);
end;

function TGpHTMLSelectElement.Item(AIndex: Integer): TGpHTMLOptionElement;
var
  Options: TArray<TGpHTMLOptionElement>;
begin
  CollectOptionElements(Self, Options);
  if (AIndex < 0) or (AIndex >= System.Length(Options)) then
    Exit(nil);
  Result := Options[AIndex];
end;

function TGpHTMLSelectElement.NamedItem(AName: string): TGpHTMLOptionElement;
begin
  Result := nil;
end;

procedure TGpHTMLSelectElement.Add(AElement: TObject; ABefore: TObject = nil);
begin
  if (AElement is TGpElement) and ((ABefore = nil) or (ABefore is TGpElement)) then
    SelectAddOption(Self, TGpElement(AElement), TGpElement(ABefore));
end;

function TGpHTMLSelectElement.CheckValidity: Boolean;
begin
  Result := (not IsValidityCandidate) or IsValid;
end;

function TGpHTMLSelectElement.ReportValidity: Boolean;
begin
  Result := CheckValidity; // no interactive reporting UI yet (51)
end;

procedure TGpHTMLSelectElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

procedure TGpHTMLSelectElement.ShowPicker;
begin
  // No picker UI yet; programmatic focus is the staged behavior (PLAN 64.b).
  Focus;
end;

procedure TGpHTMLSelectElement.UserFinishedInteracting(AChanged: Boolean);
begin
end;

function TGpHTMLSelectElement.GetListItems(AGroup: TGpHTMLOptGroupElement = nil): TGpElementList;
begin
  Result := nil;
end;

function TGpHTMLSelectElement.GetAutocompleteInfo: TObject;
begin
  Result := nil;
end;

function TGpHTMLStyleElement.GetBlocking: TObject;
begin
  Result := nil;
end;

procedure TGpHTMLStyleElement.SetDevtoolsAsTriggeringPrincipal;
begin
end;

// 64.b deleteRow/deleteCell shared tail: index -1 means the last item;
// out-of-range is a no-op (the spec throws IndexSizeError; the engine is
// tolerant). DiscardChild disposes like TGpHTMLOptionsCollection.Remove.
procedure DeleteItemAtIndex(AIndex: Integer; AItems: TGpHTMLCollection);
var
  Item: TGpElement;
begin
  if AIndex = -1 then
    AIndex := AItems.Length - 1;
  if (AIndex < 0) or (AIndex >= AItems.Length) then
    Exit;
  Item := AItems.Item(AIndex);
  if (Item <> nil) and (Item.Parent <> nil) then
    Item.Parent.DiscardChild(Item);
end;

function TGpHTMLTableElement.GetTHead: TGpHTMLTableSectionElement;
begin
  // First thead child wins (the parser does not populate the cache field);
  // the cache covers sections assigned without tree insertion.
  for var C in ChildNodes do
    if (C.Kind = gpNodeElement) and SameText(C.Name, 'thead') and
       ((C.NamespaceURI = '') or (C.NamespaceURI = 'http://www.w3.org/1999/xhtml')) then
      Exit(TGpHTMLTableSectionElement(C));
  Result := FTHead;
end;

procedure TGpHTMLTableElement.SetTHead(const AValue: TGpHTMLTableSectionElement);
begin
  FTHead := AValue;
end;

function TGpHTMLTableElement.GetTFoot: TGpHTMLTableSectionElement;
begin
  for var C in ChildNodes do
    if (C.Kind = gpNodeElement) and SameText(C.Name, 'tfoot') and
       ((C.NamespaceURI = '') or (C.NamespaceURI = 'http://www.w3.org/1999/xhtml')) then
      Exit(TGpHTMLTableSectionElement(C));
  Result := FTFoot;
end;

procedure TGpHTMLTableElement.SetTFoot(const AValue: TGpHTMLTableSectionElement);
begin
  FTFoot := AValue;
end;

function TGpHTMLTableElement.GetTBodies: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, '');
end;

function TGpHTMLTableElement.GetRows: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, 'tr');
end;

function TGpHTMLTableElement.CreateCaption: TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableElement.DeleteCaption;
var
  C: TGpHTMLTableCaptionElement;
begin
  C := GetCaption;
  if C <> nil then
    DiscardChild(C);
end;

function TGpHTMLTableElement.CreateTHead: TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableElement.DeleteTHead;
var
  H: TGpHTMLTableSectionElement;
begin
  H := GetTHead;
  if H = nil then
    Exit;
  if H.Parent = Self then
    DiscardChild(H);
  if FTHead = H then
    FTHead := nil;
end;

function TGpHTMLTableElement.CreateTFoot: TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableElement.DeleteTFoot;
var
  F: TGpHTMLTableSectionElement;
begin
  F := GetTFoot;
  if F = nil then
    Exit;
  if F.Parent = Self then
    DiscardChild(F);
  if FTFoot = F then
    FTFoot := nil;
end;

function TGpHTMLTableElement.CreateTBody: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLTableElement.InsertRow(AIndex: Integer = -1): TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableElement.DeleteRow(AIndex: Integer);
var
  Rows: TGpHTMLCollection;
begin
  Rows := GetRows;
  try
    DeleteItemAtIndex(AIndex, Rows);
  finally
    Rows.Free;
  end;
end;

function IsHtmlTableCellElement(AElement: TGpElement): Boolean;
begin
  Result := ((AElement.NamespaceURI = '') or
    (AElement.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
    (SameText(AElement.Name, 'td') or SameText(AElement.Name, 'th'));
end;

function TGpHTMLTableRowElement.GetCells: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByPredicate(Self, IsHtmlTableCellElement);
end;

function TGpHTMLTableRowElement.InsertCell(AIndex: Integer = -1): TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableRowElement.DeleteCell(AIndex: Integer);
var
  Cells: TGpHTMLCollection;
begin
  Cells := GetCells;
  try
    DeleteItemAtIndex(AIndex, Cells);
  finally
    Cells.Free;
  end;
end;

function TGpHTMLTableSectionElement.GetRows: TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, 'tr');
end;

function TGpHTMLTableSectionElement.InsertRow(AIndex: Integer = -1): TGpElement;
begin
  Result := nil;
end;

procedure TGpHTMLTableSectionElement.DeleteRow(AIndex: Integer);
var
  Rows: TGpHTMLCollection;
begin
  Rows := GetRows;
  try
    DeleteItemAtIndex(AIndex, Rows);
  finally
    Rows.Free;
  end;
end;

function TGpHTMLTextAreaElement.GetForm: TGpElement;
begin
  Result := nil;
end;

function TGpHTMLTextAreaElement.GetType: string;
begin
  Result := ReflectString(Self, 'type');
end;

function TGpHTMLTextAreaElement.GetTextLength: Integer;
begin
  Result := ReflectLongAttr(Self, 'textlength', 0);
end;

function TGpHTMLTextAreaElement.GetWillValidate: Boolean;
begin
  Result := IsValidityCandidate;
end;

function TGpHTMLTextAreaElement.GetValidity: TObject;
begin
  Result := ValidityStateObject;
end;

function TGpHTMLTextAreaElement.GetValidationMessage: string;
begin
  Result := GpValidationMessageFor(Self);
end;

function TGpHTMLTextAreaElement.GetLabels: TGpNodeList;
begin
  Result := nil;
end;

function TGpHTMLTextAreaElement.GetSelectionStart: Integer;
begin
  Result := ClampSelection(FSelStart, Length(GetValue));
end;

procedure TGpHTMLTextAreaElement.SetSelectionStart(const AValue: Integer);
begin
  FSelStart := ClampSelection(AValue, Length(GetValue));
  if FSelEnd < FSelStart then
    FSelEnd := FSelStart;
end;

function TGpHTMLTextAreaElement.GetSelectionEnd: Integer;
begin
  Result := ClampSelection(FSelEnd, Length(GetValue));
end;

procedure TGpHTMLTextAreaElement.SetSelectionEnd(const AValue: Integer);
begin
  FSelEnd := ClampSelection(AValue, Length(GetValue));
  if FSelStart > FSelEnd then
    FSelStart := FSelEnd;
end;

function TGpHTMLTextAreaElement.GetSelectionDirection: string;
begin
  Result := ReflectString(Self, 'selectiondirection');
end;

procedure TGpHTMLTextAreaElement.SetSelectionDirection(const AValue: string);
begin
  ReflectSetString(Self, 'selectiondirection', AValue);
end;

function TGpHTMLTextAreaElement.GetControllers: TObject;
begin
  Result := nil;
end;

function TGpHTMLTextAreaElement.GetPreviewValue: string;
begin
  Result := ReflectString(Self, 'previewvalue');
end;

procedure TGpHTMLTextAreaElement.SetPreviewValue(const AValue: string);
begin
  ReflectSetString(Self, 'previewvalue', AValue);
end;

function TGpHTMLTextAreaElement.GetAutofillState: string;
begin
  Result := ReflectString(Self, 'autofillstate');
end;

procedure TGpHTMLTextAreaElement.SetAutofillState(const AValue: string);
begin
  ReflectSetString(Self, 'autofillstate', AValue);
end;

function TGpHTMLTextAreaElement.CheckValidity: Boolean;
begin
  Result := (not IsValidityCandidate) or IsValid;
end;

function TGpHTMLTextAreaElement.ReportValidity: Boolean;
begin
  Result := CheckValidity; // no interactive reporting UI yet (51)
end;

procedure TGpHTMLTextAreaElement.SetCustomValidity(AError: string);
begin
  SetCustomValidityMessage(AError);
end;

procedure TGpHTMLTextAreaElement.Select;
begin
  EditableSelectAll(Self);
end;

procedure TGpHTMLTextAreaElement.SetRangeText(AReplacement: string);
var
  V: string;
  S, E: Integer;
begin
  if EditableParts(Self, V, S, E) then
    EditableSetRangeText(Self, AReplacement, S, E, 'preserve');
end;

procedure TGpHTMLTextAreaElement.SetRangeText(AReplacement: string; AStart: Integer; AEnd: Integer; const ASelectionMode: string);
begin
  EditableSetRangeText(Self, AReplacement, AStart, AEnd, ASelectionMode);
end;

procedure TGpHTMLTextAreaElement.SetSelectionRange(AStart: Integer; AEnd: Integer; ADirection: string = '');
begin
  SelectionStart := AStart;
  SelectionEnd := AEnd;
  if SelectionStart > SelectionEnd then
    SelectionEnd := SelectionStart;
end;

procedure TGpHTMLTextAreaElement.CommitPendingChange;
begin
  if FUserEditedSinceFocus then
  begin
    FUserEditedSinceFocus := False;
    FireControlChangeEvent(Self);
  end;
end;

function TGpHTMLTextAreaElement.ExecEditingCommand(const ACommand: string;
  AShowUI: Boolean; const AValue: string): Boolean;
begin
  Result := EditableExecCommand(Self, ACommand);
end;

function TGpHTMLTextAreaElement.SupportsEditingCommand(const ACommand: string): Boolean;
begin
  Result := not Disabled and
    ((ACommand = 'copy') or (ACommand = 'selectall') or not GetReadOnly);
end;

function TGpHTMLTextAreaElement.DropText(const AText: string): Boolean;
begin
  Result := EditableInsertAtCaret(Self, AText, 'insertFromDrop');
end;

procedure TGpHTMLTextAreaElement.ActivationBehavior(AEvent: TGpEvent);
begin
  // 51: mousedown focuses (inherited); keydown edits text.
  if (AEvent = nil) or Disabled then
    Exit;
  if AEvent.&Type = 'mousedown' then
  begin
    inherited ActivationBehavior(AEvent);
    Exit;
  end;
  if (AEvent.&Type = 'keydown') and (AEvent is TGpKeyboardEvent) then
    EditableKeyDownDefault(Self, TGpKeyboardEvent(AEvent).Key);
end;

function TGpHTMLTextAreaElement.GetAutocompleteInfo: TObject;
begin
  Result := nil;
end;

function TGpHTMLTrackElement.GetReadyState: Integer;
begin
  Result := ReflectLongAttr(Self, 'readystate', 0);
end;

function TGpHTMLTrackElement.GetTrack: TObject;
begin
  Result := nil;
end;

function TGpHTMLVideoElement.GetVideoWidth: Integer;
begin
  Result := ReflectLongAttr(Self, 'videowidth', 0);
end;

function TGpHTMLVideoElement.GetVideoHeight: Integer;
begin
  Result := ReflectLongAttr(Self, 'videoheight', 0);
end;

function TGpHTMLVideoElement.GetMozParsedFrames: Integer;
begin
  Result := ReflectLongAttr(Self, 'mozparsedframes', 0);
end;

function TGpHTMLVideoElement.GetMozDecodedFrames: Integer;
begin
  Result := ReflectLongAttr(Self, 'mozdecodedframes', 0);
end;

function TGpHTMLVideoElement.GetMozPresentedFrames: Integer;
begin
  Result := ReflectLongAttr(Self, 'mozpresentedframes', 0);
end;

function TGpHTMLVideoElement.GetMozPaintedFrames: Integer;
begin
  Result := ReflectLongAttr(Self, 'mozpaintedframes', 0);
end;

function TGpHTMLVideoElement.GetMozFrameDelay: Double;
begin
  Result := ReflectDoubleAttr(Self, 'mozframedelay', 0);
end;

function TGpHTMLVideoElement.GetMozHasAudio: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'mozhasaudio');
end;

function TGpHTMLVideoElement.GetIsCloningElementVisually: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'iscloningelementvisually');
end;

function TGpHTMLVideoElement.GetOnenterpictureinpicture: TGpEventListener;
begin
  Result := FOnenterpictureinpicture;
end;

procedure TGpHTMLVideoElement.SetOnenterpictureinpicture(const AValue: TGpEventListener);
begin
  FOnenterpictureinpicture := AValue;
end;

function TGpHTMLVideoElement.GetOnleavepictureinpicture: TGpEventListener;
begin
  Result := FOnleavepictureinpicture;
end;

procedure TGpHTMLVideoElement.SetOnleavepictureinpicture(const AValue: TGpEventListener);
begin
  FOnleavepictureinpicture := AValue;
end;

function TGpHTMLVideoElement.GetDisablePictureInPicture: Boolean;
begin
  Result := ReflectBoolAttr(Self, 'disablepictureinpicture');
end;

procedure TGpHTMLVideoElement.SetDisablePictureInPicture(const AValue: Boolean);
begin
  ReflectSetBoolAttr(Self, 'disablepictureinpicture', AValue);
end;

function TGpHTMLVideoElement.CloneElementVisually(ATarget: TGpHTMLVideoElement): TObject;
begin
  Result := nil;
end;

procedure TGpHTMLVideoElement.StopCloningElementVisually;
begin
end;

function TGpHTMLVideoElement.GetVideoPlaybackQuality: TObject;
begin
  Result := nil;
end;

function TGpHTMLVideoElement.RequestPictureInPicture: TObject;
begin
  Result := nil;
end;

function TGpHTMLVideoElement.RequestVideoFrameCallback(ACallback: TObject): Integer;
begin
  Result := 0;
end;

procedure TGpHTMLVideoElement.CancelVideoFrameCallback(AHandle: Integer);
begin
end;

// ---- hand-written computed members (26.f) ----

function TGpHTMLOptionElement.GetIndex: Integer;
var
  Sel: TGpNode;
  Options: TArray<TGpHTMLOptionElement>;
begin
  Result := -1;
  Sel := Parent;
  while (Sel <> nil) and not (Sel is TGpHTMLSelectElement) do
    Sel := Sel.Parent;
  if Sel = nil then
    Exit;
  CollectOptionElements(Sel, Options);
  for var I := 0 to High(Options) do
    if Options[I] = Self then
      Exit(I);
end;

function TGpHTMLSelectElement.GetLength: Integer;
var
  Options: TArray<TGpHTMLOptionElement>;
begin
  CollectOptionElements(Self, Options);
  Result := System.Length(Options);
end;

procedure TGpHTMLSelectElement.SetLength(const AValue: Integer);
var
  Options: TArray<TGpHTMLOptionElement>;
begin
  // Staged: truncating only (growth by creating anonymous options is not
  // implemented). Excess options are detached and freed (engine-internal
  // nodes created by the parser for this select).
  if AValue < 0 then
    Exit;
  CollectOptionElements(Self, Options);
  for var I := High(Options) downto AValue do
  begin
    Options[I].Remove;
    Options[I].Free;
  end;
  FSelectionSet := True;
end;

function TGpHTMLTableCellElement.GetCellIndex: Integer;
var
  P: TGpNode;
begin
  Result := -1;
  P := Parent;
  if P = nil then
    Exit;
  Result := 0;
  for var C in P.ChildNodes do
  begin
    if C = Self then
      Exit;
    if (C.Kind = gpNodeElement) and
       ((C.NamespaceURI = '') or (C.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
       (SameText(C.Name, 'td') or SameText(C.Name, 'th')) then
      Inc(Result);
  end;
  Result := -1;
end;

procedure CollectRowElements(const ARoot: TGpNode; var AList: TArray<TGpHTMLTableRowElement>);
begin
  if ARoot = nil then
    Exit;
  for var C in ARoot.ChildNodes do
  begin
    if C is TGpHTMLTableRowElement then
    begin
      SetLength(AList, Length(AList) + 1);
      AList[High(AList)] := TGpHTMLTableRowElement(C);
    end;
    CollectRowElements(C, AList);
  end;
end;

function RowIndexWithin(const ASelf: TGpHTMLTableRowElement; const AScope: TGpNode): Integer;
var
  Rows: TArray<TGpHTMLTableRowElement>;
begin
  Result := -1;
  if AScope = nil then
    Exit;
  CollectRowElements(AScope, Rows);
  for var I := 0 to High(Rows) do
    if Rows[I] = ASelf then
      Exit(I);
end;

function IsHtmlNamedNode(const N: TGpNode; const AName: string): Boolean;
begin
  Result := (N <> nil) and (N.Kind = gpNodeElement) and
    ((N.NamespaceURI = '') or (N.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
    SameText(N.Name, AName);
end;

function TGpHTMLTableRowElement.GetRowIndex: Integer;
var
  Anc: TGpNode;
begin
  Result := -1;
  Anc := Parent;
  while (Anc <> nil) and not IsHtmlNamedNode(Anc, 'table') do
    Anc := Anc.Parent;
  if Anc <> nil then
    Result := RowIndexWithin(Self, Anc);
end;

function TGpHTMLTableRowElement.GetSectionRowIndex: Integer;
var
  Anc: TGpNode;
begin
  Result := -1;
  Anc := Parent;
  while (Anc <> nil) and not (IsHtmlNamedNode(Anc, 'tbody') or
        IsHtmlNamedNode(Anc, 'thead') or IsHtmlNamedNode(Anc, 'tfoot')) do
    Anc := Anc.Parent;
  if Anc <> nil then
    Result := RowIndexWithin(Self, Anc)
  else
    Result := GetRowIndex;
end;

function IsKnownPlainHtmlTag(const ALowerName: string): Boolean;
const
  // Known HTML elements without their own interface in this engine
  // (HTMLElement in browsers): the factory leaves them to the plain
  // TGpElement fallback instead of HTMLUnknownElement.
  Plain: array[0..27] of string = ('search', 'acronym', 'applet', 'basefont',
    'bgsound', 'big', 'blink', 'center', 'command', 'content', 'isindex',
    'keygen', 'listing', 'menuitem', 'multicol', 'nextid', 'nobr', 'noembed',
    'noframes', 'plaintext', 'rb', 'rtc', 'shadow', 'spacer', 'strike', 'tt',
    'xmp', 'element');
begin
  // 'image' is deliberately absent: createElement('image') yields an
  // HTMLUnknownElement in browsers (the parser rewrites <image> to <img>).
  for var T in Plain do
    if T = ALowerName then
      Exit(True);
  Result := False;
end;

function GpCreateHtmlElementForTag(const ATagName: string;
  const ANamespaceURI: string): TGpElement;
var
  LowerName: string;
  IsHTML: Boolean;
begin
  Result := nil;
  IsHTML := (ANamespaceURI = '') or (ANamespaceURI = 'http://www.w3.org/1999/xhtml');
  if not IsHTML then
    Exit;
  LowerName := LowerCase(ATagName);
  if LowerName = 'template' then
    Result := TGpTemplateElement.Create
  else if LowerName = 'a' then
    Result := TGpHTMLAnchorElement.Create(ATagName)
  else if LowerName = 'area' then
    Result := TGpHTMLAreaElement.Create(ATagName)
  else if LowerName = 'audio' then
    Result := TGpHTMLAudioElement.Create(ATagName)
  else if LowerName = 'base' then
    Result := TGpHTMLBaseElement.Create(ATagName)
  else if LowerName = 'body' then
    Result := TGpHTMLBodyElement.Create(ATagName)
  else if LowerName = 'br' then
    Result := TGpHTMLBRElement.Create(ATagName)
  else if LowerName = 'button' then
    Result := TGpHTMLButtonElement.Create(ATagName)
  else if LowerName = 'canvas' then
    Result := TGpHTMLCanvasElement.Create(ATagName)
  else if LowerName = 'caption' then
    Result := TGpHTMLTableCaptionElement.Create(ATagName)
  else if LowerName = 'col' then
    Result := TGpHTMLTableColElement.Create(ATagName)
  else if LowerName = 'data' then
    Result := TGpHTMLDataElement.Create(ATagName)
  else if LowerName = 'datalist' then
    Result := TGpHTMLDataListElement.Create(ATagName)
  else if (LowerName = 'del') or (LowerName = 'ins') then
    Result := TGpHTMLModElement.Create(ATagName)
  else if LowerName = 'details' then
    Result := TGpHTMLDetailsElement.Create(ATagName)
  else if LowerName = 'dialog' then
    Result := TGpHTMLDialogElement.Create(ATagName)
  else if LowerName = 'dir' then
    Result := TGpHTMLDirectoryElement.Create(ATagName)
  else if LowerName = 'div' then
    Result := TGpHTMLDivElement.Create(ATagName)
  else if LowerName = 'dl' then
    Result := TGpHTMLDListElement.Create(ATagName)
  else if LowerName = 'embed' then
    Result := TGpHTMLEmbedElement.Create(ATagName)
  else if LowerName = 'fieldset' then
    Result := TGpHTMLFieldSetElement.Create(ATagName)
  else if LowerName = 'font' then
    Result := TGpHTMLFontElement.Create(ATagName)
  else if LowerName = 'form' then
    Result := TGpHTMLFormElement.Create(ATagName)
  else if LowerName = 'frame' then
    Result := TGpHTMLFrameElement.Create(ATagName)
  else if LowerName = 'frameset' then
    Result := TGpHTMLFrameSetElement.Create(ATagName)
  else if (LowerName = 'h1') or (LowerName = 'h2') or (LowerName = 'h3') or
          (LowerName = 'h4') or (LowerName = 'h5') or (LowerName = 'h6') or
          (LowerName = 'hgroup') then
    Result := TGpHTMLHeadingElement.Create(ATagName)
  else if LowerName = 'head' then
    Result := TGpHTMLHeadElement.Create(ATagName)
  else if LowerName = 'hr' then
    Result := TGpHTMLHRElement.Create(ATagName)
  else if LowerName = 'html' then
    Result := TGpHTMLHtmlElement.Create(ATagName)
  else if LowerName = 'iframe' then
    Result := TGpHTMLIFrameElement.Create(ATagName)
  else if LowerName = 'img' then
    Result := TGpHTMLImageElement.Create(ATagName)
  else if LowerName = 'input' then
    Result := TGpHTMLInputElement.Create(ATagName)
  else if LowerName = 'label' then
    Result := TGpHTMLLabelElement.Create(ATagName)
  else if LowerName = 'legend' then
    Result := TGpHTMLLegendElement.Create(ATagName)
  else if LowerName = 'li' then
    Result := TGpHTMLLIElement.Create(ATagName)
  else if LowerName = 'link' then
    Result := TGpHTMLLinkElement.Create(ATagName)
  else if LowerName = 'map' then
    Result := TGpHTMLMapElement.Create(ATagName)
  else if LowerName = 'marquee' then
    Result := TGpHTMLMarqueeElement.Create(ATagName)
  else if LowerName = 'menu' then
    Result := TGpHTMLMenuElement.Create(ATagName)
  else if LowerName = 'meta' then
    Result := TGpHTMLMetaElement.Create(ATagName)
  else if LowerName = 'meter' then
    Result := TGpHTMLMeterElement.Create(ATagName)
  else if LowerName = 'object' then
    Result := TGpHTMLObjectElement.Create(ATagName)
  else if LowerName = 'ol' then
    Result := TGpHTMLOListElement.Create(ATagName)
  else if LowerName = 'optgroup' then
    Result := TGpHTMLOptGroupElement.Create(ATagName)
  else if LowerName = 'option' then
    Result := TGpHTMLOptionElement.Create(ATagName)
  else if LowerName = 'output' then
    Result := TGpHTMLOutputElement.Create(ATagName)
  else if LowerName = 'p' then
    Result := TGpHTMLParagraphElement.Create(ATagName)
  else if LowerName = 'param' then
    Result := TGpHTMLParamElement.Create(ATagName)
  else if LowerName = 'picture' then
    Result := TGpHTMLPictureElement.Create(ATagName)
  else if LowerName = 'pre' then
    Result := TGpHTMLPreElement.Create(ATagName)
  else if LowerName = 'progress' then
    Result := TGpHTMLProgressElement.Create(ATagName)
  else if (LowerName = 'blockquote') or (LowerName = 'q') then
    Result := TGpHTMLQuoteElement.Create(ATagName)
  else if LowerName = 'script' then
    Result := TGpHTMLScriptElement.Create(ATagName)
  else if LowerName = 'select' then
    Result := TGpHTMLSelectElement.Create(ATagName)
  else if LowerName = 'selectedcontent' then
    Result := TGpHTMLSelectedContentElement.Create(ATagName)
  else if LowerName = 'slot' then
    Result := TGpHTMLSlotElement.Create(ATagName)
  else if LowerName = 'source' then
    Result := TGpHTMLSourceElement.Create(ATagName)
  else if LowerName = 'span' then
    Result := TGpHTMLSpanElement.Create(ATagName)
  else if LowerName = 'style' then
    Result := TGpHTMLStyleElement.Create(ATagName)
  else if LowerName = 'table' then
    Result := TGpHTMLTableElement.Create(ATagName)
  else if (LowerName = 'tbody') or (LowerName = 'thead') or (LowerName = 'tfoot') then
    Result := TGpHTMLTableSectionElement.Create(ATagName)
  else if (LowerName = 'td') or (LowerName = 'th') then
    Result := TGpHTMLTableCellElement.Create(ATagName)
  else if LowerName = 'textarea' then
    Result := TGpHTMLTextAreaElement.Create(ATagName)
  else if LowerName = 'time' then
    Result := TGpHTMLTimeElement.Create(ATagName)
  else if LowerName = 'title' then
    Result := TGpHTMLTitleElement.Create(ATagName)
  else if LowerName = 'tr' then
    Result := TGpHTMLTableRowElement.Create(ATagName)
  else if LowerName = 'track' then
    Result := TGpHTMLTrackElement.Create(ATagName)
  else if LowerName = 'ul' then
    Result := TGpHTMLUListElement.Create(ATagName)
  else if LowerName = 'video' then
    Result := TGpHTMLVideoElement.Create(ATagName)
  else if (Pos('-', LowerName) = 0) and not IsKnownPlainHtmlTag(LowerName) then
    Result := TGpHTMLUnknownElement.Create(ATagName);
  if Result = nil then
    Exit;
  // Dispatched subclasses are built through the single-argument constructor
  // (lowercased name, empty namespace); restore the explicit namespace.
  if ANamespaceURI <> '' then
    Result.NamespaceURI := ANamespaceURI;
end;

end.
