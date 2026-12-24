{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.CssTypedOM;

interface

uses
  System.SysUtils, System.Math, System.Generics.Collections, Gp.Css, Gp.Cssom,
  Gp.Dom, Gp.Events, Gp.Base, Gp.Task, Gp.Color, Gp.Geometry;

type
  // Forward declarations
  TGpCSSUnitValue = class;
  TGpCSSMathSum = class;
  TGpCSSNumericArray = class;
  TGpCSSStyleValue = class;
  TGpCSSNumericValue = class;
  TGpCSSMathValue = class;
  TGpCSSColorValue = class;

  TGpCSSNumericType = record
    Length: Integer;
    Angle: Integer;
    Time: Integer;
    Frequency: Integer;
    Resolution: Integer;
    Flex: Integer;
    Percent: Integer;
    PercentHint: string;
  end;

  TGpCSSMathOperator = (gmoSum, gmoProduct, gmoNegate, gmoInvert, gmoMin,
    gmoMax, gmoClamp);

  TGpCSSMatrixComponentOptions = record
    Is2D: Boolean;
    constructor Create(const AIs2D: Boolean);
  end;

  TGpCSSStyleValue = class(TObject)
  public
    function CssText: string; virtual;
    class function Parse(const AProperty, ACssText: string): TGpCSSStyleValue; static;
    class function ParseAll(const AProperty, ACssText: string): TArray<TGpCSSStyleValue>; static;
  end;

  TGpCSSNumericValue = class(TGpCSSStyleValue)
  public
    function Add(const AValues: TArray<TObject>): TGpCSSNumericValue;
    function Sub(const AValues: TArray<TObject>): TGpCSSNumericValue;
    function Mul(const AValue: TObject): TGpCSSNumericValue;
    function IDiv(const AValue: TObject): TGpCSSNumericValue;
    function Min(const AValues: TArray<TObject>): TGpCSSNumericValue;
    function Max(const AValues: TArray<TObject>): TGpCSSNumericValue;
    function Equals(const AValues: TArray<TObject>): Boolean; reintroduce;
    function ToUnit(const AUnit: string): TGpCSSUnitValue;
    function ToSum(const AUnits: TArray<string>): TGpCSSMathSum;
    function Type_: TGpCSSNumericType;
    class function Parse(const ACssText: string): TGpCSSNumericValue; static;
  end;

  TGpCSSUnitValue = class(TGpCSSNumericValue)
  private
    FValue: Double;
    FUnit: string;
  public
    constructor Create(const AValue: Double; const AUnit: string);
    function CssText: string; override;
    property Value: Double read FValue write FValue;
    property Unit_: string read FUnit write FUnit;
  end;

  TGpCSSMathValue = class(TGpCSSNumericValue)
  private
    FOperator: TGpCSSMathOperator;
  public
    property Operator: TGpCSSMathOperator read FOperator write FOperator;
  end;

  TGpCSSMathSum = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    function CssText: string; override;
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathProduct = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    function CssText: string; override;
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathNegate = class(TGpCSSMathValue)
  private
    FValue: TGpCSSNumericValue;
  public
    constructor Create(const AArg: TObject);
    function CssText: string; override;
    property Value: TGpCSSNumericValue read FValue;
  end;

  TGpCSSMathInvert = class(TGpCSSMathValue)
  private
    FValue: TGpCSSNumericValue;
  public
    constructor Create(const AArg: TObject);
    function CssText: string; override;
    property Value: TGpCSSNumericValue read FValue;
  end;

  TGpCSSMathMin = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    function CssText: string; override;
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathMax = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    function CssText: string; override;
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathClamp = class(TGpCSSMathValue)
  private
    FLower, FValue, FUpper: TGpCSSNumericValue;
  public
    constructor Create(const ALower, AValue, AUpper: TObject);
    function CssText: string; override;
    property Lower: TGpCSSNumericValue read FLower;
    property Value: TGpCSSNumericValue read FValue;
    property Upper: TGpCSSNumericValue read FUpper;
  end;

  TGpCSSColorValue = class(TGpCSSStyleValue)
  public
    class function Parse(const ACssText: string): TGpCSSColorValue; static;
  end;

  TGpCSSColor = class(TGpCSSColorValue)
  private
    FColorSpace: string;
    FChannels: TArray<TGpCSSNumericValue>;
    FAlpha: Double;
  public
    constructor Create(const AColorSpace: string; const AChannels: TArray<TObject>;
      const AAlpha: Double = 1.0);
    function CssText: string; override;
    property ColorSpace: string read FColorSpace write FColorSpace;
    property Channels: TArray<TGpCSSNumericValue> read FChannels;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSRGB = class(TGpCSSColorValue)
  private
    FR, FG, FB: TObject;
    FAlpha: Double;
  public
    constructor Create(const AR, AG, AB: TObject; const AAlpha: Double = 1.0);
    destructor Destroy; override;
    function CssText: string; override;
    property R: TObject read FR write FR;
    property G: TObject read FG write FG;
    property B: TObject read FB write FB;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSHSL = class(TGpCSSColorValue)
  private
    FH, FSat, FL, FAlpha: Double;
  public
    constructor Create(const AH, ASat, AL: Double; const AAlpha: Double = 1.0);
    function CssText: string; override;
    property H: Double read FH write FH;
    property S: Double read FSat write FSat;
    property L: Double read FL write FL;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSHWB = class(TGpCSSColorValue)
  private
    FH: Double;
    FW, FB: TObject;
    FAlpha: Double;
  public
    constructor Create(const AH: Double; const AW, AB, AAlpha: TObject);
    function CssText: string; override;
    property H: Double read FH write FH;
    property W: TObject read FW write FW;
    property B: TObject read FB write FB;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSLab = class(TGpCSSColorValue)
  private
    FL: Double;
    FA, FB: TObject;
    FAlpha: Double;
  public
    constructor Create(const AL: Double; const AA, AB: TObject; const AAlpha: Double = 1.0);
    function CssText: string; override;
    property L: Double read FL write FL;
    property A: TObject read FA write FA;
    property B: TObject read FB write FB;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSLCH = class(TGpCSSColorValue)
  private
    FL, FC: Double;
    FH: TObject;
    FAlpha: Double;
  public
    constructor Create(const AL, AC: Double; const AH: TObject; const AAlpha: Double = 1.0);
    function CssText: string; override;
    property L: Double read FL write FL;
    property C: Double read FC write FC;
    property H: TObject read FH write FH;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSOKLab = class(TGpCSSColorValue)
  private
    FL: Double;
    FA, FB: TObject;
    FAlpha: Double;
  public
    constructor Create(const AL: Double; const AA, AB: TObject; const AAlpha: Double = 1.0);
    function CssText: string; override;
    property L: Double read FL write FL;
    property A: TObject read FA write FA;
    property B: TObject read FB write FB;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSOKLCH = class(TGpCSSColorValue)
  private
    FL, FC: Double;
    FH: TObject;
    FAlpha: Double;
  public
    constructor Create(const AL, AC: Double; const AH: TObject; const AAlpha: Double = 1.0);
    function CssText: string; override;
    property L: Double read FL write FL;
    property C: Double read FC write FC;
    property H: TObject read FH write FH;
    property Alpha: Double read FAlpha write FAlpha;
  end;

  TGpCSSKeywordValue = class(TGpCSSStyleValue)
  private
    FValue: string;
  public
    constructor Create(const AValue: string);
    function CssText: string; override;
    property Value: string read FValue write FValue;
  end;

  TGpCSSImageValue = class(TGpCSSStyleValue)
  end;

  TGpCSSUnparsedValue = class(TGpCSSStyleValue)
  private
    FMembers: TArray<TObject>;
    function GetLength: Integer;
  public
    constructor Create(const AMembers: TArray<TObject>);
    function CssText: string; override;
    function Item(AIndex: Integer): TObject;
    property Length: Integer read GetLength;
  end;

  TGpCSSVariableReferenceValue = class(TObject)
  private
    FVariable: string;
    FFallback: TGpCSSUnparsedValue;
  public
    constructor Create(const AVariable: string; const AFallback: TGpCSSUnparsedValue = nil);
    property Variable: string read FVariable write FVariable;
    property Fallback: TGpCSSUnparsedValue read FFallback;
  end;

  TGpCSSTransformComponent = class(TObject)
  private
    FIs2D: Boolean;
  public
    function CssText: string; virtual;
    function ToMatrix: TObject; virtual;
    property Is2D: Boolean read FIs2D write FIs2D;
  end;

  TGpCSSTransformValue = class(TGpCSSStyleValue)
  private
    FComponents: TArray<TGpCSSTransformComponent>;
    FIs2D: Boolean;
    function GetLength: Integer;
  public
    constructor Create(const ATransforms: TArray<TGpCSSTransformComponent>);
    function CssText: string; override;
    function Item(AIndex: Integer): TGpCSSTransformComponent;
    property Length: Integer read GetLength;
    property Is2D: Boolean read FIs2D write FIs2D;
    function ToMatrix: TObject;
  end;

  TGpCSSMatrixComponent = class(TGpCSSTransformComponent)
  private
    FMatrix: TObject;
  public
    constructor Create(const AMatrix: TObject; const AOptions: TGpCSSMatrixComponentOptions);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property Matrix: TObject read FMatrix write FMatrix;
  end;

  TGpCSSTranslate = class(TGpCSSTransformComponent)
  private
    FX, FY, FZ: TGpCSSNumericValue;
  public
    constructor Create(const AX, AY: TGpCSSNumericValue; const AZ: TGpCSSNumericValue = nil);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property X: TGpCSSNumericValue read FX write FX;
    property Y: TGpCSSNumericValue read FY write FY;
    property Z: TGpCSSNumericValue read FZ write FZ;
  end;

  TGpCSSRotate = class(TGpCSSTransformComponent)
  private
    FX, FY, FZ: TObject;
    FAngle: TGpCSSNumericValue;
  public
    constructor Create(const AAngle: TGpCSSNumericValue); overload;
    constructor Create(const AX, AY, AZ: TObject; const AAngle: TGpCSSNumericValue); overload;
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property X: TObject read FX write FX;
    property Y: TObject read FY write FY;
    property Z: TObject read FZ write FZ;
    property Angle: TGpCSSNumericValue read FAngle write FAngle;
  end;

  TGpCSSScale = class(TGpCSSTransformComponent)
  private
    FX, FY, FZ: TObject;
  public
    constructor Create(const AX, AY: TObject; const AZ: TObject = nil);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property X: TObject read FX write FX;
    property Y: TObject read FY write FY;
    property Z: TObject read FZ write FZ;
  end;

  TGpCSSSkew = class(TGpCSSTransformComponent)
  private
    FAX, FAY: TGpCSSNumericValue;
  public
    constructor Create(const AAX, AAY: TGpCSSNumericValue);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property AX: TGpCSSNumericValue read FAX write FAX;
    property AY: TGpCSSNumericValue read FAY write FAY;
  end;

  TGpCSSSkewX = class(TGpCSSTransformComponent)
  private
    FAX: TGpCSSNumericValue;
  public
    constructor Create(const AAX: TGpCSSNumericValue);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property AX: TGpCSSNumericValue read FAX write FAX;
  end;

  TGpCSSSkewY = class(TGpCSSTransformComponent)
  private
    FAY: TGpCSSNumericValue;
  public
    constructor Create(const AAY: TGpCSSNumericValue);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property AY: TGpCSSNumericValue read FAY write FAY;
  end;

  TGpCSSPerspective = class(TGpCSSTransformComponent)
  private
    FLength: TObject;
  public
    constructor Create(const ALength: TObject);
    function CssText: string; override;
    function ToMatrix: TObject; override;
    property Length: TObject read FLength write FLength;
  end;

  TGpCSSNumericArray = class(TObject)
  private
    FItems: TArray<TGpCSSNumericValue>;
    function GetLength: Integer;
  public
    constructor Create(const AItems: TArray<TGpCSSNumericValue>);
    function Item(AIndex: Integer): TGpCSSNumericValue;
    property Length: Integer read GetLength;
  end;

  TGpStylePropertyMapReadOnly = class(TObject)
  private
    FItems: TDictionary<string, TArray<TGpCSSStyleValue>>;
    function GetSize: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function Get(const AProperty: string): TGpCSSStyleValue;
    function GetAll(const AProperty: string): TArray<TGpCSSStyleValue>;
    function Has(const AProperty: string): Boolean;
    property Size: Integer read GetSize;
  end;

  TGpStylePropertyMap = class(TGpStylePropertyMapReadOnly)
  public
    procedure SetValue(const AProperty: string; const AValues: TArray<TObject>);
    procedure Append(const AProperty: string; const AValues: TArray<TObject>);
    procedure Delete(const AProperty: string);
    procedure Clear;
  end;

implementation

{ PLAN 64.e helpers. Pascal no-exception convention: invalid operands,
  non-convertible units and unparseable text yield nil/False. Math
  constructors borrow their operand objects; callers own them. }

function GpFmtNumber(const AValue: Double): string;
var
  Fmt: TFormatSettings;
begin
  Fmt := TFormatSettings.Create;
  Fmt.DecimalSeparator := '.';
  Fmt.ThousandSeparator := #0;
  Result := FloatToStrF(AValue, ffGeneral, 15, 0, Fmt);
end;

function IsDigitChar(const C: Char): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsAlphaChar(const C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z'));
end;

function IsAlphaNumChar(const C: Char): Boolean;
begin
  Result := IsAlphaChar(C) or IsDigitChar(C);
end;

function IsOneOf(const AValue: string; const AList: TArray<string>): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Length(AList) - 1 do
  begin
    if AList[I] = AValue then
    begin
      Result := True;
      Break;
    end;
  end;
end;

function UnitCategoryOf(const AUnit: string): string;
begin
  Result := LowerCase(AUnit);
  if Result = '' then
    Result := 'number'
  else if Result = '%' then
    Result := 'percent'
  else if IsOneOf(Result, ['px', 'in', 'cm', 'mm', 'q', 'pt', 'pc']) then
    Result := 'length'
  else if IsOneOf(Result, ['deg', 'grad', 'rad', 'turn']) then
    Result := 'angle'
  else if IsOneOf(Result, ['s', 'ms']) then
    Result := 'time'
  else if IsOneOf(Result, ['hz', 'khz']) then
    Result := 'frequency'
  else if IsOneOf(Result, ['dpi', 'dpcm', 'dppx']) then
    Result := 'resolution'
  else if Result = 'fr' then
    Result := 'flex'
  else if IsOneOf(Result, ['em', 'rem', 'ex', 'ch', 'cap', 'ic', 'lh', 'rlh',
    'rcap', 'rch', 'rex', 'ric',
    'vw', 'vh', 'vi', 'vb', 'vmin', 'vmax',
    'dvw', 'dvh', 'dvi', 'dvb', 'dvmin', 'dvmax',
    'svw', 'svh', 'svi', 'svb', 'svmin', 'svmax',
    'lvw', 'lvh', 'lvi', 'lvb', 'lvmin', 'lvmax',
    'cqw', 'cqh', 'cqi', 'cqb', 'cqmin', 'cqmax']) then
    Result := 'length'
  else
    Result := 'other';
end;

{ Factor to the category base unit (px, deg, s, Hz, dpi); 0 = no absolute
  conversion (relative or unknown units convert only to themselves). }
function UnitFactorToBase(const AUnit: string; out ACategory: string): Double;
var
  U: string;
begin
  U := LowerCase(AUnit);
  ACategory := UnitCategoryOf(U);
  Result := 0;
  if U = 'px' then Result := 1
  else if U = 'in' then Result := 96
  else if U = 'cm' then Result := 96 / 2.54
  else if U = 'mm' then Result := 96 / 25.4
  else if U = 'q' then Result := 96 / 101.6
  else if U = 'pt' then Result := 96 / 72
  else if U = 'pc' then Result := 96 / 6
  else if U = 'deg' then Result := 1
  else if U = 'grad' then Result := 360 / 400
  else if U = 'rad' then Result := 180 / Pi
  else if U = 'turn' then Result := 360
  else if U = 's' then Result := 1
  else if U = 'ms' then Result := 0.001
  else if U = 'hz' then Result := 1
  else if U = 'khz' then Result := 1000
  else if U = 'dpi' then Result := 1
  else if U = 'dpcm' then Result := 2.54
  else if U = 'dppx' then Result := 96;
end;

function TryConvertUnitValue(const AValue: TGpCSSUnitValue; const AUnit: string;
  out AResult: TGpCSSUnitValue): Boolean;
var
  SrcUnit, DstUnit, SrcCat, DstCat: string;
  SrcFactor, DstFactor: Double;
begin
  Result := False;
  AResult := nil;
  if AValue = nil then Exit;
  SrcUnit := LowerCase(AValue.Unit_);
  DstUnit := LowerCase(AUnit);
  if SrcUnit = DstUnit then
  begin
    AResult := TGpCSSUnitValue.Create(AValue.Value, AUnit);
    Result := True;
    Exit;
  end;
  SrcFactor := UnitFactorToBase(SrcUnit, SrcCat);
  DstFactor := UnitFactorToBase(DstUnit, DstCat);
  if (SrcFactor <> 0) and (DstFactor <> 0) and (SrcCat = DstCat) then
  begin
    AResult := TGpCSSUnitValue.Create(AValue.Value * SrcFactor / DstFactor, AUnit);
    Result := True;
  end;
end;

function CoerceNumeric(const AValue: TObject): TGpCSSNumericValue;
begin
  if AValue is TGpCSSNumericValue then
    Result := TGpCSSNumericValue(AValue)
  else
    Result := nil;
end;

function ConvertNumericArray(const AValues: TArray<TObject>): TArray<TGpCSSNumericValue>;
var
  I: Integer;
  V: TGpCSSNumericValue;
begin
  SetLength(Result, 0);
  for I := 0 to Length(AValues) - 1 do
  begin
    V := CoerceNumeric(AValues[I]);
    if V <> nil then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[Length(Result) - 1] := V;
    end;
  end;
end;

function NumericToObjectArray(const AValues: TArray<TGpCSSNumericValue>): TArray<TObject>;
var
  I: Integer;
begin
  SetLength(Result, Length(AValues));
  for I := 0 to Length(AValues) - 1 do
    Result[I] := AValues[I];
end;

procedure MergeTypeMax(var ADst: TGpCSSNumericType; const ASrc: TGpCSSNumericType);
begin
  if ASrc.Length > ADst.Length then ADst.Length := ASrc.Length;
  if ASrc.Angle > ADst.Angle then ADst.Angle := ASrc.Angle;
  if ASrc.Time > ADst.Time then ADst.Time := ASrc.Time;
  if ASrc.Frequency > ADst.Frequency then ADst.Frequency := ASrc.Frequency;
  if ASrc.Resolution > ADst.Resolution then ADst.Resolution := ASrc.Resolution;
  if ASrc.Flex > ADst.Flex then ADst.Flex := ASrc.Flex;
  if ASrc.Percent > ADst.Percent then ADst.Percent := ASrc.Percent;
end;

procedure MergeTypeSum(var ADst: TGpCSSNumericType; const ASrc: TGpCSSNumericType);
begin
  Inc(ADst.Length, ASrc.Length);
  Inc(ADst.Angle, ASrc.Angle);
  Inc(ADst.Time, ASrc.Time);
  Inc(ADst.Frequency, ASrc.Frequency);
  Inc(ADst.Resolution, ASrc.Resolution);
  Inc(ADst.Flex, ASrc.Flex);
  Inc(ADst.Percent, ASrc.Percent);
end;

function PercentHintOf(const AType: TGpCSSNumericType): string;
var
  Candidates: Integer;
  Hint: string;
begin
  Result := '';
  if AType.Percent = 0 then Exit;
  Candidates := 0;
  Hint := '';
  if AType.Length > 0 then begin Inc(Candidates); Hint := 'length'; end;
  if AType.Angle > 0 then begin Inc(Candidates); Hint := 'angle'; end;
  if AType.Time > 0 then begin Inc(Candidates); Hint := 'time'; end;
  if AType.Frequency > 0 then begin Inc(Candidates); Hint := 'frequency'; end;
  if AType.Resolution > 0 then begin Inc(Candidates); Hint := 'resolution'; end;
  if AType.Flex > 0 then begin Inc(Candidates); Hint := 'flex'; end;
  if Candidates = 1 then
    Result := Hint
  else
    Result := 'percent';
end;

function NumericTypeOf(const AValue: TGpCSSNumericValue): TGpCSSNumericType;
var
  Cat: string;
  I: Integer;
  Child: TGpCSSNumericType;
begin
  Result := Default(TGpCSSNumericType);
  if AValue = nil then Exit;
  if AValue is TGpCSSUnitValue then
  begin
    Cat := UnitCategoryOf(TGpCSSUnitValue(AValue).Unit_);
    if Cat = 'length' then Result.Length := 1
    else if Cat = 'angle' then Result.Angle := 1
    else if Cat = 'time' then Result.Time := 1
    else if Cat = 'frequency' then Result.Frequency := 1
    else if Cat = 'resolution' then Result.Resolution := 1
    else if Cat = 'flex' then Result.Flex := 1
    else if Cat = 'percent' then Result.Percent := 1;
    Result.PercentHint := PercentHintOf(Result);
    Exit;
  end;
  if AValue is TGpCSSMathSum then
  begin
    for I := 0 to Length(TGpCSSMathSum(AValue).Values) - 1 do
    begin
      Child := NumericTypeOf(TGpCSSMathSum(AValue).Values[I]);
      MergeTypeMax(Result, Child);
    end;
  end
  else if AValue is TGpCSSMathProduct then
  begin
    for I := 0 to Length(TGpCSSMathProduct(AValue).Values) - 1 do
    begin
      Child := NumericTypeOf(TGpCSSMathProduct(AValue).Values[I]);
      MergeTypeSum(Result, Child);
    end;
  end
  else if AValue is TGpCSSMathMin then
  begin
    for I := 0 to Length(TGpCSSMathMin(AValue).Values) - 1 do
    begin
      Child := NumericTypeOf(TGpCSSMathMin(AValue).Values[I]);
      MergeTypeMax(Result, Child);
    end;
  end
  else if AValue is TGpCSSMathMax then
  begin
    for I := 0 to Length(TGpCSSMathMax(AValue).Values) - 1 do
    begin
      Child := NumericTypeOf(TGpCSSMathMax(AValue).Values[I]);
      MergeTypeMax(Result, Child);
    end;
  end
  else if AValue is TGpCSSMathNegate then
  begin
    Result := NumericTypeOf(TGpCSSMathNegate(AValue).Value);
  end
  else if AValue is TGpCSSMathInvert then
  begin
    Result := NumericTypeOf(TGpCSSMathInvert(AValue).Value);
    Result.Length := -Result.Length;
    Result.Angle := -Result.Angle;
    Result.Time := -Result.Time;
    Result.Frequency := -Result.Frequency;
    Result.Resolution := -Result.Resolution;
    Result.Flex := -Result.Flex;
    Result.Percent := -Result.Percent;
  end
  else if AValue is TGpCSSMathClamp then
  begin
    Child := NumericTypeOf(TGpCSSMathClamp(AValue).Lower);
    MergeTypeMax(Result, Child);
    Child := NumericTypeOf(TGpCSSMathClamp(AValue).Value);
    MergeTypeMax(Result, Child);
    Child := NumericTypeOf(TGpCSSMathClamp(AValue).Upper);
    MergeTypeMax(Result, Child);
  end;
  Result.PercentHint := PercentHintOf(Result);
end;

function TypesEqual(const ALeft, ARight: TGpCSSNumericType): Boolean;
begin
  Result := (ALeft.Length = ARight.Length) and (ALeft.Angle = ARight.Angle) and
    (ALeft.Time = ARight.Time) and (ALeft.Frequency = ARight.Frequency) and
    (ALeft.Resolution = ARight.Resolution) and (ALeft.Flex = ARight.Flex) and
    (ALeft.Percent = ARight.Percent);
end;

function FlattenToUnitTerms(const AValue: TGpCSSNumericValue;
  out ATerms: TArray<TGpCSSNumericValue>): Boolean;
var
  I, J: Integer;
  ChildTerms: TArray<TGpCSSNumericValue>;
begin
  ATerms := nil;
  if AValue is TGpCSSUnitValue then
  begin
    SetLength(ATerms, 1);
    ATerms[0] := AValue;
    Result := True;
  end
  else if AValue is TGpCSSMathSum then
  begin
    Result := True;
    for I := 0 to Length(TGpCSSMathSum(AValue).Values) - 1 do
    begin
      if not FlattenToUnitTerms(TGpCSSMathSum(AValue).Values[I], ChildTerms) then
      begin
        Result := False;
        Exit;
      end;
      SetLength(ATerms, Length(ATerms) + Length(ChildTerms));
      for J := 0 to Length(ChildTerms) - 1 do
        ATerms[Length(ATerms) - Length(ChildTerms) + J] := ChildTerms[J];
    end;
  end
  else
    Result := False;
end;

function NegateValue(const AValue: TGpCSSNumericValue): TGpCSSNumericValue;
begin
  if AValue is TGpCSSUnitValue then
    Result := TGpCSSUnitValue.Create(-TGpCSSUnitValue(AValue).Value,
      TGpCSSUnitValue(AValue).Unit_)
  else if AValue is TGpCSSMathNegate then
    Result := TGpCSSMathNegate(AValue).Value
  else
    Result := TGpCSSMathNegate.Create(AValue);
end;

function NumericEquals(const ALeft, ARight: TGpCSSNumericValue): Boolean; forward;

function NumericArrayEquals(const ALeft, ARight: TArray<TGpCSSNumericValue>): Boolean;
var
  I, J: Integer;
  Used: TArray<Boolean>;
  Found: Boolean;
begin
  Result := False;
  if Length(ALeft) <> Length(ARight) then Exit;
  SetLength(Used, Length(ARight));
  for I := 0 to Length(Used) - 1 do Used[I] := False;
  for I := 0 to Length(ALeft) - 1 do
  begin
    Found := False;
    for J := 0 to Length(ARight) - 1 do
    begin
      if not Used[J] and NumericEquals(ALeft[I], ARight[J]) then
      begin
        Used[J] := True;
        Found := True;
        Break;
      end;
    end;
    if not Found then Exit;
  end;
  Result := True;
end;

function NumericEquals(const ALeft, ARight: TGpCSSNumericValue): Boolean;
var
  Converted: TGpCSSUnitValue;
  Tol: Double;
begin
  Result := False;
  if (ALeft = nil) or (ARight = nil) then Exit;
  if (ALeft is TGpCSSUnitValue) and (ARight is TGpCSSUnitValue) then
  begin
    if LowerCase(TGpCSSUnitValue(ALeft).Unit_) = LowerCase(TGpCSSUnitValue(ARight).Unit_) then
    begin
      Tol := 1e-9 * Max(1, Abs(TGpCSSUnitValue(ALeft).Value));
      Result := Abs(TGpCSSUnitValue(ALeft).Value - TGpCSSUnitValue(ARight).Value) <= Tol;
    end
    else if TryConvertUnitValue(TGpCSSUnitValue(ARight), TGpCSSUnitValue(ALeft).Unit_, Converted) then
    begin
      Tol := 1e-9 * Max(1, Abs(TGpCSSUnitValue(ALeft).Value));
      Result := Abs(TGpCSSUnitValue(ALeft).Value - Converted.Value) <= Tol;
    end;
    Exit;
  end;
  if (ALeft is TGpCSSMathSum) and (ARight is TGpCSSMathSum) then
  begin
    Result := NumericArrayEquals(TGpCSSMathSum(ALeft).Values, TGpCSSMathSum(ARight).Values);
    Exit;
  end;
  if (ALeft is TGpCSSMathProduct) and (ARight is TGpCSSMathProduct) then
  begin
    Result := NumericArrayEquals(TGpCSSMathProduct(ALeft).Values, TGpCSSMathProduct(ARight).Values);
    Exit;
  end;
  if (ALeft is TGpCSSMathMin) and (ARight is TGpCSSMathMin) then
  begin
    Result := NumericArrayEquals(TGpCSSMathMin(ALeft).Values, TGpCSSMathMin(ARight).Values);
    Exit;
  end;
  if (ALeft is TGpCSSMathMax) and (ARight is TGpCSSMathMax) then
  begin
    Result := NumericArrayEquals(TGpCSSMathMax(ALeft).Values, TGpCSSMathMax(ARight).Values);
    Exit;
  end;
  if (ALeft is TGpCSSMathNegate) and (ARight is TGpCSSMathNegate) then
  begin
    Result := NumericEquals(TGpCSSMathNegate(ALeft).Value, TGpCSSMathNegate(ARight).Value);
    Exit;
  end;
  if (ALeft is TGpCSSMathInvert) and (ARight is TGpCSSMathInvert) then
  begin
    Result := NumericEquals(TGpCSSMathInvert(ALeft).Value, TGpCSSMathInvert(ARight).Value);
    Exit;
  end;
  if (ALeft is TGpCSSMathClamp) and (ARight is TGpCSSMathClamp) then
  begin
    Result := NumericEquals(TGpCSSMathClamp(ALeft).Lower, TGpCSSMathClamp(ARight).Lower) and
      NumericEquals(TGpCSSMathClamp(ALeft).Value, TGpCSSMathClamp(ARight).Value) and
      NumericEquals(TGpCSSMathClamp(ALeft).Upper, TGpCSSMathClamp(ARight).Upper);
  end;
end;

function NumericObjectCssText(const AValue: TObject): string;
begin
  if AValue is TGpCSSNumericValue then
    Result := TGpCSSNumericValue(AValue).CssText
  else
    Result := '';
end;

function JoinNumericCssText(const AValues: TArray<TGpCSSNumericValue>;
  const ASeparator: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Length(AValues) - 1 do
  begin
    if I > 0 then Result := Result + ASeparator;
    Result := Result + AValues[I].CssText;
  end;
end;

function JoinObjectCssText(const AValues: TArray<TObject>;
  const ASeparator: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Length(AValues) - 1 do
  begin
    if I > 0 then Result := Result + ASeparator;
    if AValues[I] is TGpCSSStyleValue then
      Result := Result + TGpCSSStyleValue(AValues[I]).CssText;
  end;
end;

function ResolveTransformNumber(const AValue: TGpCSSNumericValue;
  const AKind: string; out AResult: Double): Boolean;
var
  U: string;
begin
  Result := False;
  AResult := 0;
  if not (AValue is TGpCSSNumericValue) then Exit;
  if not (AValue is TGpCSSUnitValue) then Exit;
  U := LowerCase(TGpCSSUnitValue(AValue).Unit_);
  if AKind = 'length' then
  begin
    if IsOneOf(U, ['', 'px']) then
    begin
      AResult := TGpCSSUnitValue(AValue).Value;
      Result := True;
    end;
  end
  else if AKind = 'angle' then
  begin
    if IsOneOf(U, ['', 'deg']) then
    begin
      AResult := TGpCSSUnitValue(AValue).Value;
      Result := True;
    end;
  end;
end;

function ResolveTransformObject(const AValue: TObject; const AKind: string;
  out AResult: Double): Boolean;
begin
  Result := ResolveTransformNumber(CoerceNumeric(AValue), AKind, AResult);
end;

function MultiplyMatrices(const A, B: TGpDOMMatrix): TGpDOMMatrix;
var
  AM, BM: TArray<TArray<Double>>;
  I, J, K: Integer;
  Sum: Double;
begin
  SetLength(AM, 4);
  SetLength(BM, 4);
  for I := 0 to 3 do
  begin
    SetLength(AM[I], 4);
    SetLength(BM[I], 4);
  end;
  AM[0, 0] := A.M11; AM[0, 1] := A.M12; AM[0, 2] := A.M13; AM[0, 3] := A.M14;
  AM[1, 0] := A.M21; AM[1, 1] := A.M22; AM[1, 2] := A.M23; AM[1, 3] := A.M24;
  AM[2, 0] := A.M31; AM[2, 1] := A.M32; AM[2, 2] := A.M33; AM[2, 3] := A.M34;
  AM[3, 0] := A.M41; AM[3, 1] := A.M42; AM[3, 2] := A.M43; AM[3, 3] := A.M44;
  BM[0, 0] := B.M11; BM[0, 1] := B.M12; BM[0, 2] := B.M13; BM[0, 3] := B.M14;
  BM[1, 0] := B.M21; BM[1, 1] := B.M22; BM[1, 2] := B.M23; BM[1, 3] := B.M24;
  BM[2, 0] := B.M31; BM[2, 1] := B.M32; BM[2, 2] := B.M33; BM[2, 3] := B.M34;
  BM[3, 0] := B.M41; BM[3, 1] := B.M42; BM[3, 2] := B.M43; BM[3, 3] := B.M44;
  Result := TGpDOMMatrix.Create;
  for I := 0 to 3 do
  begin
    for J := 0 to 3 do
    begin
      Sum := 0;
      for K := 0 to 3 do
        Sum := Sum + AM[I, K] * BM[K, J];
      case I * 4 + J of
        0: Result.M11 := Sum;
        1: Result.M12 := Sum;
        2: Result.M13 := Sum;
        3: Result.M14 := Sum;
        4: Result.M21 := Sum;
        5: Result.M22 := Sum;
        6: Result.M23 := Sum;
        7: Result.M24 := Sum;
        8: Result.M31 := Sum;
        9: Result.M32 := Sum;
        10: Result.M33 := Sum;
        11: Result.M34 := Sum;
        12: Result.M41 := Sum;
        13: Result.M42 := Sum;
        14: Result.M43 := Sum;
        15: Result.M44 := Sum;
      end;
    end;
  end;
  Result.Is2D := A.Is2D and B.Is2D;
end;

function CombineAddSub(const ASelf: TGpCSSNumericValue;
  const AValues: TArray<TObject>; const AIsAdd: Boolean): TGpCSSNumericValue;
var
  Operands, SignedTerms: TArray<TGpCSSNumericValue>;
  Terms: TArray<TGpCSSNumericValue>;
  Signs: TArray<Double>;
  I, J: Integer;
  FlatOk: Boolean;
  SameUnit: string;
  Cat: string;
  Total: Double;
  Sign: Double;
begin
  Result := nil;
  if Length(AValues) = 0 then
  begin
    Result := ASelf;
    Exit;
  end;
  SetLength(Operands, Length(AValues) + 1);
  Operands[0] := ASelf;
  for I := 0 to Length(AValues) - 1 do
  begin
    Operands[I + 1] := CoerceNumeric(AValues[I]);
    if Operands[I + 1] = nil then Exit;
  end;
  FlatOk := True;
  SignedTerms := nil;
  for I := 0 to Length(Operands) - 1 do
  begin
    Sign := 1;
    if (not AIsAdd) and (I > 0) then Sign := -1;
    if not FlattenToUnitTerms(Operands[I], Terms) then
    begin
      FlatOk := False;
      Break;
    end;
    SetLength(SignedTerms, Length(SignedTerms) + Length(Terms));
    SetLength(Signs, Length(Signs) + Length(Terms));
    for J := 0 to Length(Terms) - 1 do
    begin
      SignedTerms[Length(SignedTerms) - Length(Terms) + J] := Terms[J];
      Signs[Length(Signs) - Length(Terms) + J] := Sign;
    end;
  end;
  if FlatOk then
  begin
    SameUnit := LowerCase(TGpCSSUnitValue(SignedTerms[0]).Unit_);
    for I := 1 to Length(SignedTerms) - 1 do
    begin
      if LowerCase(TGpCSSUnitValue(SignedTerms[I]).Unit_) <> SameUnit then Break;
    end;
    if I = Length(SignedTerms) then
    begin
      Total := 0;
      for I := 0 to Length(SignedTerms) - 1 do
        Total := Total + Signs[I] * TGpCSSUnitValue(SignedTerms[I]).Value;
      Result := TGpCSSUnitValue.Create(Total, TGpCSSUnitValue(SignedTerms[0]).Unit_);
      Exit;
    end;
    Cat := UnitCategoryOf(TGpCSSUnitValue(SignedTerms[0]).Unit_);
    for I := 0 to Length(SignedTerms) - 1 do
    begin
      if UnitCategoryOf(TGpCSSUnitValue(SignedTerms[I]).Unit_) <> Cat then Break;
    end;
    if (I = Length(SignedTerms)) and (Cat <> 'other') and (Cat <> 'number') then
    begin
      for I := 0 to Length(SignedTerms) - 1 do
      begin
        if Signs[I] < 0 then
          SignedTerms[I] := TGpCSSUnitValue.Create(-TGpCSSUnitValue(SignedTerms[I]).Value,
            TGpCSSUnitValue(SignedTerms[I]).Unit_);
      end;
      Result := TGpCSSMathSum.Create(NumericToObjectArray(SignedTerms));
    end;
    Exit;
  end;
  for I := 1 to Length(Operands) - 1 do
  begin
    if not TypesEqual(NumericTypeOf(ASelf), NumericTypeOf(Operands[I])) then Exit;
  end;
  if AIsAdd then
    Result := TGpCSSMathSum.Create(NumericToObjectArray(Operands))
  else
  begin
    Operands[0] := ASelf;
    for I := 1 to Length(Operands) - 1 do
      Operands[I] := NegateValue(Operands[I]);
    Result := TGpCSSMathSum.Create(NumericToObjectArray(Operands));
  end;
end;

{ Recursive-descent parser for a single CSSNumericValue: a number,
  dimension, percentage, or calc()/min()/max()/clamp() expression. }
type
  TGpNumericParser = class
  private
    FText: string;
    FPos: Integer;
    function PeekChar: Char;
    procedure SkipWs;
    function ParseExpr: TGpCSSNumericValue;
    function ParseTerm: TGpCSSNumericValue;
    function ParseFactor: TGpCSSNumericValue;
    function ParseNumberToken: TGpCSSNumericValue;
    function ParseFunctionCall(const AName: string): TGpCSSNumericValue;
  public
    constructor Create(const AText: string);
    function ParseValue: TGpCSSNumericValue;
  end;

constructor TGpNumericParser.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
  FPos := 1;
end;

function TGpNumericParser.PeekChar: Char;
begin
  if FPos > Length(FText) then
    Result := #0
  else
    Result := FText[FPos];
end;

procedure TGpNumericParser.SkipWs;
begin
  while (FPos <= Length(FText)) and ((FText[FPos] = #9) or (FText[FPos] = #10) or
    (FText[FPos] = #12) or (FText[FPos] = #13) or (FText[FPos] = ' ')) do
    Inc(FPos);
end;

function TGpNumericParser.ParseNumberToken: TGpCSSNumericValue;
var
  StartPos, EndPos, UnitStart: Integer;
  NumStr, UnitName: string;
  Num: Double;
  Fmt: TFormatSettings;
begin
  Result := nil;
  StartPos := FPos;
  if (PeekChar = '+') or (PeekChar = '-') then Inc(FPos);
  while IsDigitChar(PeekChar) or (PeekChar = '.') do Inc(FPos);
  if ((PeekChar = 'e') or (PeekChar = 'E')) and (FPos < Length(FText)) and
    (IsDigitChar(FText[FPos + 1]) or
      (((FText[FPos + 1] = '+') or (FText[FPos + 1] = '-')) and
        (FPos + 1 < Length(FText)) and IsDigitChar(FText[FPos + 2]))) then
  begin
    Inc(FPos);
    if (PeekChar = '+') or (PeekChar = '-') then Inc(FPos);
    while IsDigitChar(PeekChar) do Inc(FPos);
  end;
  EndPos := FPos - 1;
  if EndPos < StartPos then Exit;
  NumStr := Copy(FText, StartPos, EndPos - StartPos + 1);
  Fmt := TFormatSettings.Create;
  Fmt.DecimalSeparator := '.';
  Fmt.ThousandSeparator := #0;
  if not TryStrToFloat(NumStr, Num, Fmt) then Exit;
  UnitName := '';
  if PeekChar = '%' then
  begin
    Inc(FPos);
    UnitName := '%';
  end
  else if IsAlphaChar(PeekChar) or (PeekChar = '_') then
  begin
    UnitStart := FPos;
    while IsAlphaNumChar(PeekChar) or (PeekChar = '-') or (PeekChar = '_') do Inc(FPos);
    UnitName := LowerCase(Copy(FText, UnitStart, FPos - UnitStart));
  end;
  Result := TGpCSSUnitValue.Create(Num, UnitName);
end;

function TGpNumericParser.ParseFactor: TGpCSSNumericValue;
var
  C: Char;
  IdentStart: Integer;
  Ident: string;
  Inner: TGpCSSNumericValue;
begin
  Result := nil;
  SkipWs;
  C := PeekChar;
  if (C = '+') or (C = '-') then
  begin
    Inc(FPos);
    Inner := ParseFactor;
    if Inner = nil then Exit;
    if C = '-' then
      Result := NegateValue(Inner)
    else
      Result := Inner;
    Exit;
  end;
  if C = '(' then
  begin
    Inc(FPos);
    Result := ParseExpr;
    if Result = nil then Exit;
    SkipWs;
    if PeekChar <> ')' then
    begin
      Result := nil;
      Exit;
    end;
    Inc(FPos);
    Exit;
  end;
  if IsAlphaChar(C) then
  begin
    IdentStart := FPos;
    while IsAlphaNumChar(PeekChar) or (PeekChar = '-') do Inc(FPos);
    Ident := LowerCase(Copy(FText, IdentStart, FPos - IdentStart));
    SkipWs;
    if PeekChar <> '(' then Exit;
    Result := ParseFunctionCall(Ident);
    Exit;
  end;
  if IsDigitChar(C) or (C = '.') then
    Result := ParseNumberToken;
end;

function TGpNumericParser.ParseFunctionCall(const AName: string): TGpCSSNumericValue;
var
  Args: TArray<TGpCSSNumericValue>;
  Rest: TArray<TObject>;
  I: Integer;
begin
  Result := nil;
  Inc(FPos); // '('
  SetLength(Args, 0);
  SkipWs;
  if PeekChar <> ')' then
  begin
    while True do
    begin
      SetLength(Args, Length(Args) + 1);
      Args[Length(Args) - 1] := ParseExpr;
      if Args[Length(Args) - 1] = nil then Exit;
      SkipWs;
      if PeekChar = ',' then
      begin
        Inc(FPos);
        Continue;
      end;
      Break;
    end;
  end;
  if PeekChar <> ')' then Exit;
  Inc(FPos);
  if AName = 'calc' then
  begin
    if Length(Args) = 1 then Result := Args[0];
    Exit;
  end;
  if (AName = 'min') or (AName = 'max') then
  begin
    if Length(Args) = 0 then Exit;
    if Length(Args) = 1 then
    begin
      Result := Args[0];
      Exit;
    end;
    SetLength(Rest, Length(Args) - 1);
    for I := 1 to Length(Args) - 1 do Rest[I - 1] := Args[I];
    if AName = 'min' then
      Result := Args[0].Min(Rest)
    else
      Result := Args[0].Max(Rest);
    if Result is TGpCSSUnitValue then
    begin
      for I := 0 to Length(Args) - 1 do Args[I].Free;
    end;
    Exit;
  end;
  if AName = 'clamp' then
  begin
    if Length(Args) = 3 then
      Result := TGpCSSMathClamp.Create(Args[0], Args[1], Args[2]);
    Exit;
  end;
end;

{ Parser-owned operands folded into a fresh unit value are no longer
  referenced by the result; math results borrow their operands instead. }
procedure DropIfFolded(const ASelf, AOther, AResult: TGpCSSNumericValue);
begin
  if (AResult is TGpCSSUnitValue) and (AResult <> ASelf) and (AResult <> AOther) then
  begin
    ASelf.Free;
    AOther.Free;
  end;
end;

function TGpNumericParser.ParseTerm: TGpCSSNumericValue;
var
  Left, Right: TGpCSSNumericValue;
  Op: Char;
begin
  Result := ParseFactor;
  if Result = nil then Exit;
  while True do
  begin
    SkipWs;
    Op := PeekChar;
    if (Op <> '*') and (Op <> '/') then Break;
    Inc(FPos);
    Left := Result;
    Right := ParseFactor;
    if Right = nil then Exit(nil);
    if Op = '*' then
      Result := Left.Mul(TObject(Right))
    else
      Result := Left.IDiv(TObject(Right));
    if Result = nil then Exit;
    DropIfFolded(Left, Right, Result);
  end;
end;

function TGpNumericParser.ParseExpr: TGpCSSNumericValue;
var
  Left, Right: TGpCSSNumericValue;
  Vals: TArray<TObject>;
begin
  Result := ParseTerm;
  if Result = nil then Exit;
  while True do
  begin
    SkipWs;
    if (PeekChar <> '+') and (PeekChar <> '-') then Break;
    Left := Result;
    if PeekChar = '+' then
    begin
      Inc(FPos);
      Right := ParseTerm;
      if Right = nil then Exit(nil);
      Vals := TArray<TObject>.Create(Right);
      Result := Left.Add(Vals);
    end
    else
    begin
      Inc(FPos);
      Right := ParseTerm;
      if Right = nil then Exit(nil);
      Vals := TArray<TObject>.Create(Right);
      Result := Left.Sub(Vals);
    end;
    if Result = nil then Exit;
    DropIfFolded(Left, Right, Result);
  end;
end;

function TGpNumericParser.ParseValue: TGpCSSNumericValue;
begin
  FPos := 1;
  Result := ParseExpr;
  if Result <> nil then
  begin
    SkipWs;
    if FPos <= Length(FText) then Result := nil;
  end;
end;

function TGpCSSStyleValue.CssText: string;
begin
  Result := '';
end;

function IsColorProperty(const AProperty: string): Boolean;
begin
  Result := IsOneOf(AProperty, ['color', 'background-color', 'border-color',
    'outline-color', 'fill', 'stroke', 'caret-color',
    'text-decoration-color', 'column-rule-color', 'accent-color']);
end;

function IsSingleIdent(const AText: string): Boolean;
var
  I: Integer;
begin
  Result := Length(AText) > 0;
  if not Result then Exit;
  if not (IsAlphaChar(AText[1]) or (AText[1] = '_') or (AText[1] = '-')) then
  begin
    Result := False;
    Exit;
  end;
  for I := 1 to Length(AText) do
  begin
    if not (IsAlphaNumChar(AText[I]) or (AText[I] = '-') or (AText[I] = '_')) then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

class function TGpCSSStyleValue.Parse(const AProperty, ACssText: string): TGpCSSStyleValue;
var
  S: string;
  NV: TGpCSSNumericValue;
begin
  Result := nil;
  S := Trim(ACssText);
  if (S = '') or (Trim(AProperty) = '') then Exit;
  if IsColorProperty(LowerCase(Trim(AProperty))) then
  begin
    Result := TGpCSSColorValue.Parse(S);
    if Result <> nil then Exit;
  end;
  NV := TGpCSSNumericValue.Parse(S);
  if NV <> nil then
  begin
    Result := NV;
    Exit;
  end;
  if IsSingleIdent(S) then
    Result := TGpCSSKeywordValue.Create(S);
end;

class function TGpCSSStyleValue.ParseAll(const AProperty, ACssText: string): TArray<TGpCSSStyleValue>;
var
  Parts: TArray<string>;
  Start, I, Depth: Integer;
  Part: string;
  V: TGpCSSStyleValue;
begin
  Result := nil;
  if Trim(ACssText) = '' then Exit;
  SetLength(Parts, 0);
  Start := 1;
  Depth := 0;
  for I := 1 to Length(ACssText) do
  begin
    if ACssText[I] = '(' then Inc(Depth)
    else if ACssText[I] = ')' then Dec(Depth)
    else if (ACssText[I] = ',') and (Depth = 0) then
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[Length(Parts) - 1] := Trim(Copy(ACssText, Start, I - Start));
      Start := I + 1;
    end;
  end;
  SetLength(Parts, Length(Parts) + 1);
  Parts[Length(Parts) - 1] := Trim(Copy(ACssText, Start, Length(ACssText) - Start + 1));
  SetLength(Result, 0);
  for I := 0 to Length(Parts) - 1 do
  begin
    Part := Parts[I];
    if Part = '' then
    begin
      Result := nil;
      Exit;
    end;
    V := TGpCSSStyleValue.Parse(AProperty, Part);
    if V = nil then
    begin
      Result := nil;
      Exit;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[Length(Result) - 1] := V;
  end;
end;

function MinMaxImpl(const ASelf: TGpCSSNumericValue; const AValues: TArray<TObject>;
  const AIsMin: Boolean): TGpCSSNumericValue; forward;

function TGpCSSNumericValue.Add(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := CombineAddSub(Self, AValues, True);
end;

function TGpCSSNumericValue.Sub(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := CombineAddSub(Self, AValues, False);
end;

function TGpCSSNumericValue.Mul(const AValue: TObject): TGpCSSNumericValue;
var
  Other: TGpCSSNumericValue;
  Operands: TArray<TGpCSSNumericValue>;
begin
  Result := nil;
  Other := CoerceNumeric(AValue);
  if Other = nil then Exit;
  if (Self is TGpCSSUnitValue) and (Other is TGpCSSUnitValue) then
  begin
    if LowerCase(TGpCSSUnitValue(Self).Unit_) = '' then
      Result := TGpCSSUnitValue.Create(TGpCSSUnitValue(Self).Value *
        TGpCSSUnitValue(Other).Value, TGpCSSUnitValue(Other).Unit_)
    else if LowerCase(TGpCSSUnitValue(Other).Unit_) = '' then
      Result := TGpCSSUnitValue.Create(TGpCSSUnitValue(Self).Value *
        TGpCSSUnitValue(Other).Value, TGpCSSUnitValue(Self).Unit_);
    Exit;
  end;
  if (Self is TGpCSSUnitValue) and (LowerCase(TGpCSSUnitValue(Self).Unit_) = '') then
  begin
    SetLength(Operands, 2);
    Operands[0] := Self;
    Operands[1] := Other;
    Result := TGpCSSMathProduct.Create(NumericToObjectArray(Operands));
  end
  else if (Other is TGpCSSUnitValue) and (LowerCase(TGpCSSUnitValue(Other).Unit_) = '') then
  begin
    SetLength(Operands, 2);
    Operands[0] := Self;
    Operands[1] := Other;
    Result := TGpCSSMathProduct.Create(NumericToObjectArray(Operands));
  end;
end;

function TGpCSSNumericValue.IDiv(const AValue: TObject): TGpCSSNumericValue;
var
  Divisor: TGpCSSUnitValue;
  Operands: TArray<TGpCSSNumericValue>;
begin
  Result := nil;
  if not (AValue is TGpCSSUnitValue) then Exit;
  Divisor := TGpCSSUnitValue(AValue);
  if (LowerCase(Divisor.Unit_) <> '') or (Divisor.Value = 0) then Exit;
  if Self is TGpCSSUnitValue then
    Result := TGpCSSUnitValue.Create(TGpCSSUnitValue(Self).Value / Divisor.Value,
      TGpCSSUnitValue(Self).Unit_)
  else
  begin
    SetLength(Operands, 2);
    Operands[0] := Self;
    Operands[1] := TGpCSSUnitValue.Create(1 / Divisor.Value, '');
    Result := TGpCSSMathProduct.Create(NumericToObjectArray(Operands));
  end;
end;

function TGpCSSNumericValue.Min(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := MinMaxImpl(Self, AValues, True);
end;

function TGpCSSNumericValue.Max(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := MinMaxImpl(Self, AValues, False);
end;

function TGpCSSNumericValue.Equals(const AValues: TArray<TObject>): Boolean;
var
  I: Integer;
  V: TGpCSSNumericValue;
begin
  Result := False;
  if Length(AValues) = 0 then Exit;
  for I := 0 to Length(AValues) - 1 do
  begin
    V := CoerceNumeric(AValues[I]);
    if (V = nil) or not NumericEquals(Self, V) then Exit;
  end;
  Result := True;
end;

function TGpCSSNumericValue.ToUnit(const AUnit: string): TGpCSSUnitValue;
var
  Inner: TGpCSSUnitValue;
  I: Integer;
  Terms: TArray<TGpCSSNumericValue>;
  Converted: TArray<TGpCSSNumericValue>;
  Total: Double;
begin
  Result := nil;
  if Self is TGpCSSUnitValue then
  begin
    TryConvertUnitValue(TGpCSSUnitValue(Self), AUnit, Result);
    Exit;
  end;
  if Self is TGpCSSMathNegate then
  begin
    Inner := TGpCSSNumericValue(TGpCSSMathNegate(Self).Value).ToUnit(AUnit);
    if Inner <> nil then
      Result := TGpCSSUnitValue.Create(-Inner.Value, Inner.Unit_);
    Exit;
  end;
  if Self is TGpCSSMathInvert then
  begin
    Inner := TGpCSSNumericValue(TGpCSSMathInvert(Self).Value).ToUnit(AUnit);
    if (Inner <> nil) and (Inner.Value <> 0) then
      Result := TGpCSSUnitValue.Create(1 / Inner.Value, Inner.Unit_);
    Exit;
  end;
  if Self is TGpCSSMathSum then
  begin
    if not FlattenToUnitTerms(Self, Terms) then Exit;
    SetLength(Converted, 0);
    for I := 0 to Length(Terms) - 1 do
    begin
      if not TryConvertUnitValue(TGpCSSUnitValue(Terms[I]), AUnit, Inner) then Exit;
      SetLength(Converted, Length(Converted) + 1);
      Converted[Length(Converted) - 1] := Inner;
    end;
    Total := 0;
    for I := 0 to Length(Converted) - 1 do
      Total := Total + TGpCSSUnitValue(Converted[I]).Value;
    if Length(Converted) > 0 then
      Result := TGpCSSUnitValue.Create(Total, AUnit);
  end;
end;

function TGpCSSNumericValue.ToSum(const AUnits: TArray<string>): TGpCSSMathSum;
var
  I, J: Integer;
  Terms: TArray<TGpCSSNumericValue>;
  Converted: TArray<TGpCSSNumericValue>;
  Inner: TGpCSSUnitValue;
  Found: Boolean;
begin
  Result := nil;
  if Length(AUnits) = 0 then Exit;
  if Self is TGpCSSUnitValue then
  begin
    for I := 0 to Length(AUnits) - 1 do
    begin
      if TryConvertUnitValue(TGpCSSUnitValue(Self), AUnits[I], Inner) then
      begin
        SetLength(Converted, 1);
        Converted[0] := Inner;
        Result := TGpCSSMathSum.Create(NumericToObjectArray(Converted));
        Exit;
      end;
    end;
    Exit;
  end;
  if Self is TGpCSSMathSum then
  begin
    if not FlattenToUnitTerms(Self, Terms) then Exit;
    SetLength(Converted, 0);
    for I := 0 to Length(Terms) - 1 do
    begin
      Found := False;
      for J := 0 to Length(AUnits) - 1 do
      begin
        if TryConvertUnitValue(TGpCSSUnitValue(Terms[I]), AUnits[J], Inner) then
        begin
          SetLength(Converted, Length(Converted) + 1);
          Converted[Length(Converted) - 1] := Inner;
          Found := True;
          Break;
        end;
      end;
      if not Found then Exit;
    end;
    Result := TGpCSSMathSum.Create(NumericToObjectArray(Converted));
  end;
end;

function TGpCSSNumericValue.Type_: TGpCSSNumericType;
begin
  Result := NumericTypeOf(Self);
end;

class function TGpCSSNumericValue.Parse(const ACssText: string): TGpCSSNumericValue;
var
  P: TGpNumericParser;
begin
  P := TGpNumericParser.Create(ACssText);
  try
    Result := P.ParseValue;
  finally
    P.Free;
  end;
end;

function MinMaxImpl(const ASelf: TGpCSSNumericValue; const AValues: TArray<TObject>;
  const AIsMin: Boolean): TGpCSSNumericValue;
var
  Operands: TArray<TGpCSSNumericValue>;
  I: Integer;
  Best: Double;
  BestUnit: string;
  UnitOk: Boolean;
begin
  Result := nil;
  if Length(AValues) = 0 then Exit;
  SetLength(Operands, Length(AValues) + 1);
  Operands[0] := ASelf;
  for I := 0 to Length(AValues) - 1 do
  begin
    Operands[I + 1] := CoerceNumeric(AValues[I]);
    if Operands[I + 1] = nil then Exit;
  end;
  UnitOk := True;
  for I := 0 to Length(Operands) - 1 do
  begin
    if not (Operands[I] is TGpCSSUnitValue) then
    begin
      UnitOk := False;
      Break;
    end;
  end;
  if UnitOk then
  begin
    BestUnit := TGpCSSUnitValue(Operands[0]).Unit_;
    for I := 1 to Length(Operands) - 1 do
    begin
      if LowerCase(TGpCSSUnitValue(Operands[I]).Unit_) <>
        LowerCase(BestUnit) then
      begin
        UnitOk := False;
        Break;
      end;
    end;
  end;
  if UnitOk then
  begin
    Best := TGpCSSUnitValue(Operands[0]).Value;
    for I := 1 to Length(Operands) - 1 do
    begin
      if AIsMin then
      begin
        if TGpCSSUnitValue(Operands[I]).Value < Best then
          Best := TGpCSSUnitValue(Operands[I]).Value;
      end
      else if TGpCSSUnitValue(Operands[I]).Value > Best then
        Best := TGpCSSUnitValue(Operands[I]).Value;
    end;
    Result := TGpCSSUnitValue.Create(Best, BestUnit);
    Exit;
  end;
  for I := 1 to Length(Operands) - 1 do
  begin
    if not TypesEqual(NumericTypeOf(ASelf), NumericTypeOf(Operands[I])) then Exit;
  end;
  if AIsMin then
    Result := TGpCSSMathMin.Create(NumericToObjectArray(Operands))
  else
    Result := TGpCSSMathMax.Create(NumericToObjectArray(Operands));
end;

constructor TGpCSSUnitValue.Create(const AValue: Double; const AUnit: string);
begin
  inherited Create;
  FValue := AValue;
  FUnit := AUnit;
end;

constructor TGpCSSMathSum.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoSum;
  FValues := ConvertNumericArray(AArgs);
end;

constructor TGpCSSMathProduct.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoProduct;
  FValues := ConvertNumericArray(AArgs);
end;

constructor TGpCSSMathNegate.Create(const AArg: TObject);
begin
  inherited Create;
  FOperator := gmoNegate;
  FValue := CoerceNumeric(AArg);
end;

constructor TGpCSSMathInvert.Create(const AArg: TObject);
begin
  inherited Create;
  FOperator := gmoInvert;
  FValue := CoerceNumeric(AArg);
end;

constructor TGpCSSMathMin.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoMin;
  FValues := ConvertNumericArray(AArgs);
end;

constructor TGpCSSMathMax.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoMax;
  FValues := ConvertNumericArray(AArgs);
end;

constructor TGpCSSMathClamp.Create(const ALower, AValue, AUpper: TObject);
begin
  inherited Create;
  FOperator := gmoClamp;
  FLower := CoerceNumeric(ALower);
  FValue := CoerceNumeric(AValue);
  FUpper := CoerceNumeric(AUpper);
end;

function TGpCSSUnitValue.CssText: string;
begin
  Result := GpFmtNumber(FValue) + FUnit;
end;

function TGpCSSMathSum.CssText: string;
begin
  Result := 'calc(' + JoinNumericCssText(FValues, ' + ') + ')';
end;

function TGpCSSMathProduct.CssText: string;
begin
  Result := 'calc(' + JoinNumericCssText(FValues, ' * ') + ')';
end;

function TGpCSSMathNegate.CssText: string;
begin
  if FValue <> nil then
    Result := 'calc(-' + FValue.CssText + ')'
  else
    Result := 'calc(-)';
end;

function TGpCSSMathInvert.CssText: string;
begin
  if FValue <> nil then
    Result := 'calc(1 / ' + FValue.CssText + ')'
  else
    Result := 'calc(1 / )';
end;

function TGpCSSMathMin.CssText: string;
begin
  Result := 'min(' + JoinNumericCssText(FValues, ', ') + ')';
end;

function TGpCSSMathMax.CssText: string;
begin
  Result := 'max(' + JoinNumericCssText(FValues, ', ') + ')';
end;

function TGpCSSMathClamp.CssText: string;
begin
  Result := 'clamp(' + NumericObjectCssText(FLower) + ', ' +
    NumericObjectCssText(FValue) + ', ' + NumericObjectCssText(FUpper) + ')';
end;

function TGpCSSKeywordValue.CssText: string;
begin
  Result := FValue;
end;

function TGpCSSUnparsedValue.CssText: string;
begin
  Result := JoinObjectCssText(FMembers, ' ');
end;

function SplitCssArgs(const AText: string): TArray<string>;
var
  Start, I: Integer;
begin
  SetLength(Result, 0);
  Start := 1;
  for I := 1 to Length(AText) + 1 do
  begin
    if (I > Length(AText)) or (AText[I] = ',') or (AText[I] = ' ') or (AText[I] = #9) then
    begin
      if I > Start then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[Length(Result) - 1] := Copy(AText, Start, I - Start);
      end;
      Start := I + 1;
    end;
  end;
end;

function TryParseCssNumberText(const AText: string; out AValue: Double): Boolean;
var
  I: Integer;
  NumStr: string;
  Fmt: TFormatSettings;
begin
  I := 1;
  if (Length(AText) > 0) and ((AText[1] = '+') or (AText[1] = '-')) then Inc(I);
  while (I <= Length(AText)) and (IsDigitChar(AText[I]) or (AText[I] = '.')) do Inc(I);
  if (I <= Length(AText)) and ((AText[I] = 'e') or (AText[I] = 'E')) then
  begin
    Inc(I);
    if (I <= Length(AText)) and ((AText[I] = '+') or (AText[I] = '-')) then Inc(I);
    while (I <= Length(AText)) and IsDigitChar(AText[I]) do Inc(I);
  end;
  if I <= 1 then
  begin
    Result := False;
    Exit;
  end;
  NumStr := Copy(AText, 1, I - 1);
  Fmt := TFormatSettings.Create;
  Fmt.DecimalSeparator := '.';
  Fmt.ThousandSeparator := #0;
  Result := TryStrToFloat(NumStr, AValue, Fmt);
end;

class function TGpCSSColorValue.Parse(const ACssText: string): TGpCSSColorValue;
var
  S, Lower, Inner: string;
  OpenPos, ClosePos: Integer;
  Args: TArray<string>;
  H, Sat, L, Alpha: Double;
  Col: TGpColor;
  Ch: TArray<TGpCSSNumericValue>;
begin
  Result := nil;
  S := Trim(ACssText);
  Lower := LowerCase(S);
  if (Pos('hsl(', Lower) = 1) or (Pos('hsla(', Lower) = 1) then
  begin
    OpenPos := Pos('(', S);
    ClosePos := LastDelimiter(')', S);
    if (OpenPos = 0) or (ClosePos <= OpenPos) then Exit;
    Inner := Copy(S, OpenPos + 1, ClosePos - OpenPos - 1);
    Args := SplitCssArgs(Inner);
    if Length(Args) < 3 then Exit;
    Alpha := 1.0;
    if not TryParseCssNumberText(Args[0], H) then Exit;
    if not TryParseCssNumberText(Args[1], Sat) then Exit;
    if not TryParseCssNumberText(Args[2], L) then Exit;
    if Length(Args) > 3 then
      TryParseCssNumberText(Args[3], Alpha);
    Result := TGpCSSHSL.Create(H, Sat, L, Alpha);
    Exit;
  end;
  if not TGpColor.TryParseCssColor(S, Col) then Exit;
  SetLength(Ch, 3);
  Ch[0] := TGpCSSUnitValue.Create(Col.R * 255, '');
  Ch[1] := TGpCSSUnitValue.Create(Col.G * 255, '');
  Ch[2] := TGpCSSUnitValue.Create(Col.B * 255, '');
  Result := TGpCSSRGB.Create(Ch[0], Ch[1], Ch[2], Col.A);
end;

function TGpCSSColor.CssText: string;
begin
  Result := 'color(' + FColorSpace + ' ' + JoinNumericCssText(FChannels, ' ') + ')';
end;

function TGpCSSRGB.CssText: string;
var
  Head: string;
begin
  Head := NumericObjectCssText(FR) + ', ' + NumericObjectCssText(FG) + ', ' +
    NumericObjectCssText(FB);
  if FAlpha <> 1.0 then
    Result := 'rgba(' + Head + ', ' + GpFmtNumber(FAlpha) + ')'
  else
    Result := 'rgb(' + Head + ')';
end;

function TGpCSSHSL.CssText: string;
begin
  if FAlpha <> 1.0 then
    Result := 'hsla(' + GpFmtNumber(FH) + ', ' + GpFmtNumber(FSat) + '%, ' +
      GpFmtNumber(FL) + '%, ' + GpFmtNumber(FAlpha) + ')'
  else
    Result := 'hsl(' + GpFmtNumber(FH) + ', ' + GpFmtNumber(FSat) + '%, ' +
      GpFmtNumber(FL) + '%)';
end;

function TGpCSSHWB.CssText: string;
begin
  Result := 'hwb(' + GpFmtNumber(FH) + ', ' + NumericObjectCssText(FW) + ', ' +
    NumericObjectCssText(FB) + ')';
end;

function TGpCSSLab.CssText: string;
begin
  Result := 'lab(' + GpFmtNumber(FL) + ', ' + NumericObjectCssText(FA) + ', ' +
    NumericObjectCssText(FB) + ')';
end;

function TGpCSSLCH.CssText: string;
begin
  Result := 'lch(' + GpFmtNumber(FL) + ', ' + GpFmtNumber(FC) + ', ' +
    NumericObjectCssText(FH) + ')';
end;

function TGpCSSOKLab.CssText: string;
begin
  Result := 'oklab(' + GpFmtNumber(FL) + ', ' + NumericObjectCssText(FA) + ', ' +
    NumericObjectCssText(FB) + ')';
end;

function TGpCSSOKLCH.CssText: string;
begin
  Result := 'oklch(' + GpFmtNumber(FL) + ', ' + GpFmtNumber(FC) + ', ' +
    NumericObjectCssText(FH) + ')';
end;

constructor TGpCSSColor.Create(const AColorSpace: string; const AChannels: TArray<TObject>;
  const AAlpha: Double);
begin
  inherited Create;
  FColorSpace := AColorSpace;
  FAlpha := AAlpha;
  FChannels := ConvertNumericArray(AChannels);
end;

constructor TGpCSSRGB.Create(const AR, AG, AB: TObject; const AAlpha: Double);
begin
  inherited Create;
  FR := AR; FG := AG; FB := AB; FAlpha := AAlpha;
end;

// Owns numeric channel values: Parse creates fresh TGpCSSUnitValues per
// channel, so destroying an RGB frees them. Callers passing borrowed
// numeric values must not free them separately.
destructor TGpCSSRGB.Destroy;
begin
  if FR is TGpCSSNumericValue then TGpCSSNumericValue(FR).Free;
  if FG is TGpCSSNumericValue then TGpCSSNumericValue(FG).Free;
  if FB is TGpCSSNumericValue then TGpCSSNumericValue(FB).Free;
  inherited Destroy;
end;

constructor TGpCSSHSL.Create(const AH, ASat, AL: Double; const AAlpha: Double);
begin
  inherited Create;
  FH := AH; FSat := ASat; FL := AL; FAlpha := AAlpha;
end;

constructor TGpCSSHWB.Create(const AH: Double; const AW, AB, AAlpha: TObject);
begin
  inherited Create;
  FH := AH; FW := AW; FB := AB; FAlpha := 1.0;
end;

constructor TGpCSSLab.Create(const AL: Double; const AA, AB: TObject; const AAlpha: Double);
begin
  inherited Create;
  FL := AL; FA := AA; FB := AB; FAlpha := AAlpha;
end;

constructor TGpCSSLCH.Create(const AL, AC: Double; const AH: TObject; const AAlpha: Double);
begin
  inherited Create;
  FL := AL; FC := AC; FH := AH; FAlpha := AAlpha;
end;

constructor TGpCSSOKLab.Create(const AL: Double; const AA, AB: TObject; const AAlpha: Double);
begin
  inherited Create;
  FL := AL; FA := AA; FB := AB; FAlpha := AAlpha;
end;

constructor TGpCSSOKLCH.Create(const AL, AC: Double; const AH: TObject; const AAlpha: Double);
begin
  inherited Create;
  FL := AL; FC := AC; FH := AH; FAlpha := AAlpha;
end;

constructor TGpCSSKeywordValue.Create(const AValue: string);
begin
  inherited Create;
  FValue := AValue;
end;

constructor TGpCSSUnparsedValue.Create(const AMembers: TArray<TObject>);
begin
  inherited Create;
  FMembers := AMembers;
end;

function TGpCSSUnparsedValue.GetLength: Integer;
begin
  Result := System.Length(FMembers);
end;

function TGpCSSUnparsedValue.Item(AIndex: Integer): TObject;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FMembers)) then
    Result := FMembers[AIndex]
  else
    Result := nil;
end;

constructor TGpCSSVariableReferenceValue.Create(const AVariable: string;
  const AFallback: TGpCSSUnparsedValue);
begin
  inherited Create;
  FVariable := AVariable;
  FFallback := AFallback;
end;

function TGpCSSTransformComponent.CssText: string;
begin
  Result := '';
end;

function TGpCSSTransformComponent.ToMatrix: TObject;
begin
  Result := TGpDOMMatrix.Create; // identity for a bare component
end;

constructor TGpCSSTransformValue.Create(const ATransforms: TArray<TGpCSSTransformComponent>);
begin
  inherited Create;
  FComponents := ATransforms;
end;

function TGpCSSTransformValue.GetLength: Integer;
begin
  Result := System.Length(FComponents);
end;

function TGpCSSTransformValue.Item(AIndex: Integer): TGpCSSTransformComponent;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FComponents)) then
    Result := FComponents[AIndex]
  else
    Result := nil;
end;

function TGpCSSTransformValue.CssText: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to System.Length(FComponents) - 1 do
  begin
    if I > 0 then Result := Result + ' ';
    Result := Result + FComponents[I].CssText;
  end;
end;

function TGpCSSTransformValue.ToMatrix: TObject;
var
  I: Integer;
  M: TObject;
begin
  Result := TGpDOMMatrix.Create;
  for I := 0 to System.Length(FComponents) - 1 do
  begin
    M := FComponents[I].ToMatrix;
    if (M is TGpDOMMatrix) then
      Result := MultiplyMatrices(TGpDOMMatrix(Result), TGpDOMMatrix(M));
  end;
end;

function TGpCSSMatrixComponent.CssText: string;
var
  M: TGpDOMMatrix;
  RO: TGpDOMMatrixReadOnly;
begin
  if FMatrix is TGpDOMMatrix then
  begin
    M := TGpDOMMatrix(FMatrix);
    Result := 'matrix(' + GpFmtNumber(M.A) + ', ' + GpFmtNumber(M.B) + ', ' +
      GpFmtNumber(M.C) + ', ' + GpFmtNumber(M.D) + ', ' + GpFmtNumber(M.E) +
      ', ' + GpFmtNumber(M.F) + ')';
  end
  else if FMatrix is TGpDOMMatrixReadOnly then
  begin
    RO := TGpDOMMatrixReadOnly(FMatrix);
    Result := 'matrix(' + GpFmtNumber(RO.A) + ', ' + GpFmtNumber(RO.B) + ', ' +
      GpFmtNumber(RO.C) + ', ' + GpFmtNumber(RO.D) + ', ' + GpFmtNumber(RO.E) +
      ', ' + GpFmtNumber(RO.F) + ')';
  end
  else
    Result := '';
end;

function TGpCSSMatrixComponent.ToMatrix: TObject;
var
  M: TGpDOMMatrix;
  RO: TGpDOMMatrixReadOnly;
begin
  Result := nil;
  if FMatrix is TGpDOMMatrix then
  begin
    M := TGpDOMMatrix(FMatrix);
    Result := TGpDOMMatrix.Create;
    TGpDOMMatrix(Result).M11 := M.M11; TGpDOMMatrix(Result).M12 := M.M12;
    TGpDOMMatrix(Result).M13 := M.M13; TGpDOMMatrix(Result).M14 := M.M14;
    TGpDOMMatrix(Result).M21 := M.M21; TGpDOMMatrix(Result).M22 := M.M22;
    TGpDOMMatrix(Result).M23 := M.M23; TGpDOMMatrix(Result).M24 := M.M24;
    TGpDOMMatrix(Result).M31 := M.M31; TGpDOMMatrix(Result).M32 := M.M32;
    TGpDOMMatrix(Result).M33 := M.M33; TGpDOMMatrix(Result).M34 := M.M34;
    TGpDOMMatrix(Result).M41 := M.M41; TGpDOMMatrix(Result).M42 := M.M42;
    TGpDOMMatrix(Result).M43 := M.M43; TGpDOMMatrix(Result).M44 := M.M44;
    TGpDOMMatrix(Result).Is2D := M.Is2D;
  end
  else if FMatrix is TGpDOMMatrixReadOnly then
  begin
    RO := TGpDOMMatrixReadOnly(FMatrix);
    Result := TGpDOMMatrix.Create;
    TGpDOMMatrix(Result).M11 := RO.M11; TGpDOMMatrix(Result).M12 := RO.M12;
    TGpDOMMatrix(Result).M13 := RO.M13; TGpDOMMatrix(Result).M14 := RO.M14;
    TGpDOMMatrix(Result).M21 := RO.M21; TGpDOMMatrix(Result).M22 := RO.M22;
    TGpDOMMatrix(Result).M23 := RO.M23; TGpDOMMatrix(Result).M24 := RO.M24;
    TGpDOMMatrix(Result).M31 := RO.M31; TGpDOMMatrix(Result).M32 := RO.M32;
    TGpDOMMatrix(Result).M33 := RO.M33; TGpDOMMatrix(Result).M34 := RO.M34;
    TGpDOMMatrix(Result).M41 := RO.M41; TGpDOMMatrix(Result).M42 := RO.M42;
    TGpDOMMatrix(Result).M43 := RO.M43; TGpDOMMatrix(Result).M44 := RO.M44;
    TGpDOMMatrix(Result).Is2D := RO.Is2D;
  end;
end;

function TGpCSSTranslate.CssText: string;
begin
  if FZ <> nil then
    Result := 'translate(' + NumericObjectCssText(FX) + ', ' +
      NumericObjectCssText(FY) + ', ' + NumericObjectCssText(FZ) + ')'
  else
    Result := 'translate(' + NumericObjectCssText(FX) + ', ' +
      NumericObjectCssText(FY) + ')';
end;

function TGpCSSTranslate.ToMatrix: TObject;
var
  X, Y, Z: Double;
begin
  Result := nil;
  if not ResolveTransformNumber(FX, 'length', X) then Exit;
  if not ResolveTransformNumber(FY, 'length', Y) then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).E := X;
  TGpDOMMatrix(Result).F := Y;
  if FZ <> nil then
  begin
    if not ResolveTransformNumber(FZ, 'length', Z) then Exit(nil);
    TGpDOMMatrix(Result).M43 := Z;
    TGpDOMMatrix(Result).Is2D := False;
  end;
end;

function TGpCSSRotate.CssText: string;
begin
  if (FX <> nil) and (FY <> nil) and (FZ <> nil) then
    Result := 'rotate(' + NumericObjectCssText(FX) + ', ' +
      NumericObjectCssText(FY) + ', ' + NumericObjectCssText(FZ) + ', ' +
      NumericObjectCssText(FAngle) + ')'
  else
    Result := 'rotate(' + NumericObjectCssText(FAngle) + ')';
end;

function TGpCSSRotate.ToMatrix: TObject;
var
  Angle: Double;
  Rad: Double;
begin
  Result := nil;
  if not ResolveTransformNumber(FAngle, 'angle', Angle) then Exit;
  Rad := Angle * Pi / 180;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).A := Cos(Rad);
  TGpDOMMatrix(Result).B := Sin(Rad);
  TGpDOMMatrix(Result).C := -Sin(Rad);
  TGpDOMMatrix(Result).D := Cos(Rad);
end;

function TGpCSSScale.CssText: string;
begin
  if FZ <> nil then
    Result := 'scale(' + NumericObjectCssText(FX) + ', ' +
      NumericObjectCssText(FY) + ', ' + NumericObjectCssText(FZ) + ')'
  else
    Result := 'scale(' + NumericObjectCssText(FX) + ', ' +
      NumericObjectCssText(FY) + ')';
end;

function TGpCSSScale.ToMatrix: TObject;
var
  X, Y, Z: Double;
begin
  Result := nil;
  if not ResolveTransformObject(FX, 'length', X) then Exit;
  if not ResolveTransformObject(FY, 'length', Y) then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).A := X;
  TGpDOMMatrix(Result).D := Y;
  if FZ <> nil then
  begin
    if not ResolveTransformObject(FZ, 'length', Z) then Exit(nil);
    TGpDOMMatrix(Result).M33 := Z;
    TGpDOMMatrix(Result).Is2D := False;
  end;
end;

function TGpCSSSkew.CssText: string;
begin
  Result := 'skew(' + NumericObjectCssText(FAX) + ', ' +
    NumericObjectCssText(FAY) + ')';
end;

function TGpCSSSkew.ToMatrix: TObject;
var
  AX, AY: Double;
begin
  Result := nil;
  if not ResolveTransformNumber(FAX, 'angle', AX) then Exit;
  if not ResolveTransformNumber(FAY, 'angle', AY) then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).C := Tan(AX * Pi / 180);
  TGpDOMMatrix(Result).B := Tan(AY * Pi / 180);
end;

function TGpCSSSkewX.CssText: string;
begin
  Result := 'skewX(' + NumericObjectCssText(FAX) + ')';
end;

function TGpCSSSkewX.ToMatrix: TObject;
var
  AX: Double;
begin
  Result := nil;
  if not ResolveTransformNumber(FAX, 'angle', AX) then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).C := Tan(AX * Pi / 180);
end;

function TGpCSSSkewY.CssText: string;
begin
  Result := 'skewY(' + NumericObjectCssText(FAY) + ')';
end;

function TGpCSSSkewY.ToMatrix: TObject;
var
  AY: Double;
begin
  Result := nil;
  if not ResolveTransformNumber(FAY, 'angle', AY) then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).B := Tan(AY * Pi / 180);
end;

function TGpCSSPerspective.CssText: string;
begin
  Result := 'perspective(' + NumericObjectCssText(FLength) + ')';
end;

function TGpCSSPerspective.ToMatrix: TObject;
var
  Len: Double;
begin
  Result := nil;
  if not ResolveTransformObject(FLength, 'length', Len) then Exit;
  if Len = 0 then Exit;
  Result := TGpDOMMatrix.Create;
  TGpDOMMatrix(Result).M34 := -1 / Len;
  TGpDOMMatrix(Result).Is2D := False;
end;

constructor TGpCSSMatrixComponentOptions.Create(const AIs2D: Boolean);
begin
  Is2D := AIs2D;
end;

constructor TGpCSSMatrixComponent.Create(const AMatrix: TObject;
  const AOptions: TGpCSSMatrixComponentOptions);
begin
  inherited Create;
  FMatrix := AMatrix;
  FIs2D := AOptions.Is2D;
end;

constructor TGpCSSTranslate.Create(const AX, AY: TGpCSSNumericValue;
  const AZ: TGpCSSNumericValue);
begin
  inherited Create;
  FX := AX; FY := AY; FZ := AZ;
end;

constructor TGpCSSRotate.Create(const AAngle: TGpCSSNumericValue);
begin
  inherited Create;
  FAngle := AAngle;
end;

constructor TGpCSSRotate.Create(const AX, AY, AZ: TObject;
  const AAngle: TGpCSSNumericValue);
begin
  inherited Create;
  FX := AX; FY := AY; FZ := AZ; FAngle := AAngle;
end;

constructor TGpCSSScale.Create(const AX, AY: TObject; const AZ: TObject);
begin
  inherited Create;
  FX := AX; FY := AY; FZ := AZ;
end;

constructor TGpCSSSkew.Create(const AAX, AAY: TGpCSSNumericValue);
begin
  inherited Create;
  FAX := AAX; FAY := AAY;
end;

constructor TGpCSSSkewX.Create(const AAX: TGpCSSNumericValue);
begin
  inherited Create;
  FAX := AAX;
end;

constructor TGpCSSSkewY.Create(const AAY: TGpCSSNumericValue);
begin
  inherited Create;
  FAY := AAY;
end;

constructor TGpCSSPerspective.Create(const ALength: TObject);
begin
  inherited Create;
  FLength := ALength;
end;

constructor TGpCSSNumericArray.Create(const AItems: TArray<TGpCSSNumericValue>);
begin
  inherited Create;
  FItems := AItems;
end;

function TGpCSSNumericArray.GetLength: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpCSSNumericArray.Item(AIndex: Integer): TGpCSSNumericValue;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FItems)) then
    Result := FItems[AIndex]
  else
    Result := nil;
end;

constructor TGpStylePropertyMapReadOnly.Create;
begin
  inherited Create;
  FItems := TDictionary<string, TArray<TGpCSSStyleValue>>.Create;
end;

destructor TGpStylePropertyMapReadOnly.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TGpStylePropertyMapReadOnly.Get(const AProperty: string): TGpCSSStyleValue;
var
  V: TArray<TGpCSSStyleValue>;
begin
  if FItems.TryGetValue(LowerCase(AProperty), V) and (Length(V) > 0) then
    Result := V[0]
  else
    Result := nil;
end;

function TGpStylePropertyMapReadOnly.GetAll(const AProperty: string): TArray<TGpCSSStyleValue>;
begin
  if FItems.TryGetValue(LowerCase(AProperty), Result) then
    Exit;
  Result := nil;
end;

function TGpStylePropertyMapReadOnly.Has(const AProperty: string): Boolean;
begin
  Result := FItems.ContainsKey(LowerCase(AProperty));
end;

function ConvertStyleValueArray(const AValues: TArray<TObject>): TArray<TGpCSSStyleValue>;
var
  I: Integer;
begin
  SetLength(Result, 0);
  for I := 0 to Length(AValues) - 1 do
  begin
    if AValues[I] is TGpCSSStyleValue then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[Length(Result) - 1] := TGpCSSStyleValue(AValues[I]);
    end;
  end;
end;

function TGpStylePropertyMapReadOnly.GetSize: Integer;
begin
  Result := FItems.Count;
end;

procedure TGpStylePropertyMap.SetValue(const AProperty: string;
  const AValues: TArray<TObject>);
var
  Values: TArray<TGpCSSStyleValue>;
begin
  Values := ConvertStyleValueArray(AValues);
  if Length(Values) = 0 then
    FItems.Remove(LowerCase(AProperty))
  else
    FItems.AddOrSetValue(LowerCase(AProperty), Values);
end;

procedure TGpStylePropertyMap.Append(const AProperty: string;
  const AValues: TArray<TObject>);
var
  Key: string;
  Existing: TArray<TGpCSSStyleValue>;
  Values: TArray<TGpCSSStyleValue>;
  I: Integer;
begin
  Values := ConvertStyleValueArray(AValues);
  if Length(Values) = 0 then Exit;
  Key := LowerCase(AProperty);
  if FItems.TryGetValue(Key, Existing) then
  begin
    SetLength(Existing, Length(Existing) + Length(Values));
    for I := 0 to Length(Values) - 1 do
      Existing[Length(Existing) - Length(Values) + I] := Values[I];
    FItems.AddOrSetValue(Key, Existing);
  end
  else
    FItems.AddOrSetValue(Key, Values);
end;

procedure TGpStylePropertyMap.Delete(const AProperty: string);
begin
  FItems.Remove(LowerCase(AProperty));
end;

procedure TGpStylePropertyMap.Clear;
begin
  FItems.Clear;
end;

end.
