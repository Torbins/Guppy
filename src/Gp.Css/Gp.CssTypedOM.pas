{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.CssTypedOM;

interface

uses
  System.SysUtils, System.Generics.Collections, Gp.Css, Gp.Cssom, Gp.Dom,
  Gp.Events, Gp.Base, Gp.Task;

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
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathProduct = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathNegate = class(TGpCSSMathValue)
  private
    FValue: TGpCSSNumericValue;
  public
    constructor Create(const AArg: TObject);
    property Value: TGpCSSNumericValue read FValue;
  end;

  TGpCSSMathInvert = class(TGpCSSMathValue)
  private
    FValue: TGpCSSNumericValue;
  public
    constructor Create(const AArg: TObject);
    property Value: TGpCSSNumericValue read FValue;
  end;

  TGpCSSMathMin = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathMax = class(TGpCSSMathValue)
  private
    FValues: TArray<TGpCSSNumericValue>;
  public
    constructor Create(const AArgs: TArray<TObject>);
    property Values: TArray<TGpCSSNumericValue> read FValues;
  end;

  TGpCSSMathClamp = class(TGpCSSMathValue)
  private
    FLower, FValue, FUpper: TGpCSSNumericValue;
  public
    constructor Create(const ALower, AValue, AUpper: TObject);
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
    function ToMatrix: TObject;
    property Is2D: Boolean read FIs2D write FIs2D;
  end;

  TGpCSSTransformValue = class(TGpCSSStyleValue)
  private
    FComponents: TArray<TGpCSSTransformComponent>;
    FIs2D: Boolean;
    function GetLength: Integer;
  public
    constructor Create(const ATransforms: TArray<TGpCSSTransformComponent>);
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
    property Matrix: TObject read FMatrix write FMatrix;
  end;

  TGpCSSTranslate = class(TGpCSSTransformComponent)
  private
    FX, FY, FZ: TGpCSSNumericValue;
  public
    constructor Create(const AX, AY: TGpCSSNumericValue; const AZ: TGpCSSNumericValue = nil);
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
    property X: TObject read FX write FX;
    property Y: TObject read FY write FY;
    property Z: TObject read FZ write FZ;
  end;

  TGpCSSSkew = class(TGpCSSTransformComponent)
  private
    FAX, FAY: TGpCSSNumericValue;
  public
    constructor Create(const AAX, AAY: TGpCSSNumericValue);
    property AX: TGpCSSNumericValue read FAX write FAX;
    property AY: TGpCSSNumericValue read FAY write FAY;
  end;

  TGpCSSSkewX = class(TGpCSSTransformComponent)
  private
    FAX: TGpCSSNumericValue;
  public
    constructor Create(const AAX: TGpCSSNumericValue);
    property AX: TGpCSSNumericValue read FAX write FAX;
  end;

  TGpCSSSkewY = class(TGpCSSTransformComponent)
  private
    FAY: TGpCSSNumericValue;
  public
    constructor Create(const AAY: TGpCSSNumericValue);
    property AY: TGpCSSNumericValue read FAY write FAY;
  end;

  TGpCSSPerspective = class(TGpCSSTransformComponent)
  private
    FLength: TObject;
  public
    constructor Create(const ALength: TObject);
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

function TGpCSSStyleValue.CssText: string;
begin
  Result := '';
end;

class function TGpCSSStyleValue.Parse(const AProperty, ACssText: string): TGpCSSStyleValue;
begin
  Result := nil;
end;

class function TGpCSSStyleValue.ParseAll(const AProperty, ACssText: string): TArray<TGpCSSStyleValue>;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Add(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Sub(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Mul(const AValue: TObject): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.IDiv(const AValue: TObject): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Min(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Max(const AValues: TArray<TObject>): TGpCSSNumericValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Equals(const AValues: TArray<TObject>): Boolean;
begin
  Result := False;
end;

function TGpCSSNumericValue.ToUnit(const AUnit: string): TGpCSSUnitValue;
begin
  Result := nil;
end;

function TGpCSSNumericValue.ToSum(const AUnits: TArray<string>): TGpCSSMathSum;
begin
  Result := nil;
end;

function TGpCSSNumericValue.Type_: TGpCSSNumericType;
begin
  Result := Default(TGpCSSNumericType);
end;

class function TGpCSSNumericValue.Parse(const ACssText: string): TGpCSSNumericValue;
begin
  Result := nil;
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
end;

constructor TGpCSSMathProduct.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoProduct;
end;

constructor TGpCSSMathNegate.Create(const AArg: TObject);
begin
  inherited Create;
  FOperator := gmoNegate;
end;

constructor TGpCSSMathInvert.Create(const AArg: TObject);
begin
  inherited Create;
  FOperator := gmoInvert;
end;

constructor TGpCSSMathMin.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoMin;
end;

constructor TGpCSSMathMax.Create(const AArgs: TArray<TObject>);
begin
  inherited Create;
  FOperator := gmoMax;
end;

constructor TGpCSSMathClamp.Create(const ALower, AValue, AUpper: TObject);
begin
  inherited Create;
  FOperator := gmoClamp;
end;

class function TGpCSSColorValue.Parse(const ACssText: string): TGpCSSColorValue;
begin
  Result := nil;
end;

constructor TGpCSSColor.Create(const AColorSpace: string; const AChannels: TArray<TObject>;
  const AAlpha: Double);
begin
  inherited Create;
  FColorSpace := AColorSpace;
  FAlpha := AAlpha;
  FChannels := nil;
end;

constructor TGpCSSRGB.Create(const AR, AG, AB: TObject; const AAlpha: Double);
begin
  inherited Create;
  FR := AR; FG := AG; FB := AB; FAlpha := AAlpha;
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
  Result := nil;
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

function TGpCSSTransformValue.ToMatrix: TObject;
begin
  Result := nil;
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
  if FItems.TryGetValue(AProperty, V) then
    Result := V[0]
  else
    Result := nil;
end;

function TGpStylePropertyMapReadOnly.GetAll(const AProperty: string): TArray<TGpCSSStyleValue>;
begin
  if FItems.TryGetValue(AProperty, Result) then
    Exit;
  Result := nil;
end;

function TGpStylePropertyMapReadOnly.Has(const AProperty: string): Boolean;
begin
  Result := FItems.ContainsKey(AProperty);
end;

function TGpStylePropertyMapReadOnly.GetSize: Integer;
begin
  Result := FItems.Count;
end;

procedure TGpStylePropertyMap.SetValue(const AProperty: string;
  const AValues: TArray<TObject>);
begin
end;

procedure TGpStylePropertyMap.Append(const AProperty: string;
  const AValues: TArray<TObject>);
begin
end;

procedure TGpStylePropertyMap.Delete(const AProperty: string);
begin
end;

procedure TGpStylePropertyMap.Clear;
begin
end;

end.
