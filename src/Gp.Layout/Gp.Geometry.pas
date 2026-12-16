{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Geometry — DOM geometry value objects (PLAN W6): DOMRect/DOMRectList,
// DOMPoint/DOMPointReadOnly, DOMMatrix/DOMMatrixReadOnly, DOMQuad.
// Reference (algorithms only, no linkage): firefox/dom/webidl DOM*.webidl,
// https://drafts.fxtf.org/geometry/ (Geometry Interfaces Module Level 1).

unit Gp.Geometry;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, System.Generics.Collections, Gp.Types;

type
  // ---- dictionaries (declared first: used by class signatures) ----

  TGpDOMRectInit = record
    X: Double;
    Y: Double;
    Width: Double;
    Height: Double;
    class function Default: TGpDOMRectInit; static;
  end;

  TGpDOMPointInit = record
    X: Double;
    Y: Double;
    Z: Double;
    W: Double;
    class function Default: TGpDOMPointInit; static;
  end;

  TGpDOMMatrix2DInit = record
    A, B, C, D, E, F: Double;
    M11, M12, M21, M22, M41, M42: Double;
    class function Default: TGpDOMMatrix2DInit; static;
  end;

  TGpDOMMatrixInit = record
    M11, M12, M13, M14: Double;
    M21, M22, M23, M24: Double;
    M31, M32, M33, M34: Double;
    M41, M42, M43, M44: Double;
    Is2D: Boolean;
    class function Default: TGpDOMMatrixInit; static;
  end;

  TGpDOMQuadInit = record
    P1, P2, P3, P4: TGpDOMPointInit;
    class function Default: TGpDOMQuadInit; static;
  end;

  // ---- DOMRect / DOMRectReadOnly ----

  TGpDOMRectReadOnly = class
  strict private
    Fx: Double;
    Fy: Double;
    FWidth: Double;
    FHeight: Double;
  public
    constructor Create(const AX: Double = 0; const AY: Double = 0;
      const AWidth: Double = 0; const AHeight: Double = 0); overload;
    constructor Create(const ARect: TGpRectF); overload;
    class function FromRect(const AOther: TGpDOMRectInit): TGpDOMRectReadOnly; static;
    property X: Double read Fx;
    property Y: Double read Fy;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
    function GetTop: Double; inline;
    function GetRight: Double; inline;
    function GetBottom: Double; inline;
    function GetLeft: Double; inline;
    property Top: Double read GetTop;
    property Right: Double read GetRight;
    property Bottom: Double read GetBottom;
    property Left: Double read GetLeft;
    function ToJSON: string;
  end;

  TGpDOMRect = class
  strict private
    Fx: Double;
    Fy: Double;
    FWidth: Double;
    FHeight: Double;
  public
    constructor Create(const AX: Double = 0; const AY: Double = 0;
      const AWidth: Double = 0; const AHeight: Double = 0); overload;
    constructor Create(const ARect: TGpRectF); overload;
    class function FromRect(const AOther: TGpDOMRectInit): TGpDOMRect; static;
    property X: Double read Fx write Fx;
    property Y: Double read Fy write Fy;
    property Width: Double read FWidth write FWidth;
    property Height: Double read FHeight write FHeight;
    function GetTop: Double; inline;
    function GetRight: Double; inline;
    function GetBottom: Double; inline;
    function GetLeft: Double; inline;
    property Top: Double read GetTop;
    property Right: Double read GetRight;
    property Bottom: Double read GetBottom;
    property Left: Double read GetLeft;
    function ToJSON: string;
  end;

  // ---- DOMPoint / DOMPointReadOnly ----

  TGpDOMPoint = class
  strict private
    Fx: Double;
    Fy: Double;
    Fz: Double;
    Fw: Double;
  public
    constructor Create(const AX: Double = 0; const AY: Double = 0;
      const AZ: Double = 0; const AW: Double = 1);
    class function FromPoint(const AOther: TGpDOMPointInit): TGpDOMPoint; static;
    property X: Double read Fx write Fx;
    property Y: Double read Fy write Fy;
    property Z: Double read Fz write Fz;
    property W: Double read Fw write Fw;
    function ToJSON: string;
  end;

  TGpDOMPointReadOnly = class
  strict private
    Fx: Double;
    Fy: Double;
    Fz: Double;
    Fw: Double;
  public
    constructor Create(const AX: Double = 0; const AY: Double = 0;
      const AZ: Double = 0; const AW: Double = 1);
    class function FromPoint(const AOther: TGpDOMPointInit): TGpDOMPointReadOnly; static;
    property X: Double read Fx;
    property Y: Double read Fy;
    property Z: Double read Fz;
    property W: Double read Fw;
    function MatrixTransform(const AMatrix: TGpDOMMatrixInit): TGpDOMPoint;
    function ToJSON: string;
  end;

  // ---- DOMMatrix / DOMMatrixReadOnly ----

  TGpDOMMatrix = class
  private
    FM11, FM12, FM13, FM14: Double;
    FM21, FM22, FM23, FM24: Double;
    FM31, FM32, FM33, FM34: Double;
    FM41, FM42, FM43, FM44: Double;
    FIs2D: Boolean;
  public
    constructor Create;
    property A: Double read FM11 write FM11;
    property B: Double read FM21 write FM21;
    property C: Double read FM12 write FM12;
    property D: Double read FM22 write FM22;
    property E: Double read FM41 write FM41;
    property F: Double read FM42 write FM42;
    property M11: Double read FM11 write FM11;
    property M12: Double read FM12 write FM12;
    property M13: Double read FM13 write FM13;
    property M14: Double read FM14 write FM14;
    property M21: Double read FM21 write FM21;
    property M22: Double read FM22 write FM22;
    property M23: Double read FM23 write FM23;
    property M24: Double read FM24 write FM24;
    property M31: Double read FM31 write FM31;
    property M32: Double read FM32 write FM32;
    property M33: Double read FM33 write FM33;
    property M34: Double read FM34 write FM34;
    property M41: Double read FM41 write FM41;
    property M42: Double read FM42 write FM42;
    property M43: Double read FM43 write FM43;
    property M44: Double read FM44 write FM44;
    property Is2D: Boolean read FIs2D write FIs2D;
    function GetIsIdentity: Boolean;
    property IsIdentity: Boolean read GetIsIdentity;
    function TranslateSelf(const ATx: Double = 0; const ATy: Double = 0;
      const ATz: Double = 0): TGpDOMMatrix;
    function ScaleSelf(const AScaleX: Double = 1; const AScaleY: Double = 1;
      const AScaleZ: Double = 1; const AOriginX: Double = 0;
      const AOriginY: Double = 0; const AOriginZ: Double = 0): TGpDOMMatrix;
    function RotateSelf(const ARotX: Double = 0; const ARotY: Double = 0;
      const ARotZ: Double = 0): TGpDOMMatrix;
    function MultiplySelf(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
    function PreMultiplySelf(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
    function InvertSelf: TGpDOMMatrix;
    function SetMatrixValue(const ATransformList: string): TGpDOMMatrix;
    function ToJSON: string;
    // Staged 3D / advanced methods (presence stubs).
    class function FromMatrix(const AOther: TGpDOMMatrixInit): TGpDOMMatrix; static;
    class function FromFloat32Array(const AArray: TArray<Single>): TGpDOMMatrix; static;
    class function FromFloat64Array(const AArray: TArray<Double>): TGpDOMMatrix; static;
    function Scale3dSelf(const AScale: Double; const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
    function RotateFromVectorSelf(const AX, AY: Double): TGpDOMMatrix;
    function RotateAxisAngleSelf(const AX, AY, AZ, AAngle: Double): TGpDOMMatrix;
    function SkewXSelf(const ASX: Double): TGpDOMMatrix;
    function SkewYSelf(const ASY: Double): TGpDOMMatrix;
  end;

  TGpDOMMatrixReadOnly = class
  strict private
    FM11, FM12, FM13, FM14: Double;
    FM21, FM22, FM23, FM24: Double;
    FM31, FM32, FM33, FM34: Double;
    FM41, FM42, FM43, FM44: Double;
    FIs2D: Boolean;
    function GetA: Double; inline;
    function GetB: Double; inline;
    function GetC: Double; inline;
    function GetD: Double; inline;
    function GetE: Double; inline;
    function GetF: Double; inline;
  public
    constructor Create(const AInit: string = '');
    class function FromMatrix(const AOther: TGpDOMMatrixInit): TGpDOMMatrixReadOnly; static;
    property A: Double read GetA;
    property B: Double read GetB;
    property C: Double read GetC;
    property D: Double read GetD;
    property E: Double read GetE;
    property F: Double read GetF;
    property M11: Double read FM11;
    property M12: Double read FM12;
    property M13: Double read FM13;
    property M14: Double read FM14;
    property M21: Double read FM21;
    property M22: Double read FM22;
    property M23: Double read FM23;
    property M24: Double read FM24;
    property M31: Double read FM31;
    property M32: Double read FM32;
    property M33: Double read FM33;
    property M34: Double read FM34;
    property M41: Double read FM41;
    property M42: Double read FM42;
    property M43: Double read FM43;
    property M44: Double read FM44;
    property Is2D: Boolean read FIs2D;
    function GetIsIdentity: Boolean;
    property IsIdentity: Boolean read GetIsIdentity;
    function Translate(const ATx: Double = 0; const ATy: Double = 0;
      const ATz: Double = 0): TGpDOMMatrix;
    function Scale(const AScaleX: Double = 1; const AScaleY: Double = 1;
      const AScaleZ: Double = 1; const AOriginX: Double = 0;
      const AOriginY: Double = 0; const AOriginZ: Double = 0): TGpDOMMatrix;
    function Rotate(const ARotX: Double = 0; const ARotY: Double = 0;
      const ARotZ: Double = 0): TGpDOMMatrix;
    function Multiply(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
    function Inverse: TGpDOMMatrix;
    function TransformPoint(const APoint: TGpDOMPointInit): TGpDOMPoint;
    function ToFloat32Array: TArray<Single>;
    function ToFloat64Array: TArray<Double>;
    function ToJSON: string;
    // Staged 3D / advanced methods (presence stubs).
    class function FromFloat32Array(const AArray: TArray<Single>): TGpDOMMatrixReadOnly; static;
    class function FromFloat64Array(const AArray: TArray<Double>): TGpDOMMatrixReadOnly; static;
    function ScaleNonUniform(const AScaleX, AScaleY: Double): TGpDOMMatrix;
    function Scale3d(const AScale: Double; const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
    function RotateFromVector(const AX, AY: Double): TGpDOMMatrix;
    function RotateAxisAngle(const AX, AY, AZ, AAngle: Double): TGpDOMMatrix;
    function SkewX(const ASX: Double): TGpDOMMatrix;
    function SkewY(const ASY: Double): TGpDOMMatrix;
    function FlipX: TGpDOMMatrix;
    function FlipY: TGpDOMMatrix;
  end;

  // ---- DOMQuad ----

  TGpDOMQuad = class
  strict private
    Fp1: TGpDOMPoint;
    Fp2: TGpDOMPoint;
    Fp3: TGpDOMPoint;
    Fp4: TGpDOMPoint;
  public
    constructor Create(const AP1: TGpDOMPointInit; const AP2: TGpDOMPointInit;
      const AP3: TGpDOMPointInit; const AP4: TGpDOMPointInit); overload;
    constructor Create(const ARect: TGpDOMRectReadOnly); overload;
    destructor Destroy; override;
    class function FromRect(const AOther: TGpDOMRectInit): TGpDOMQuad; static;
    class function FromQuad(const AOther: TGpDOMQuadInit): TGpDOMQuad; static;
    property P1: TGpDOMPoint read Fp1;
    property P2: TGpDOMPoint read Fp2;
    property P3: TGpDOMPoint read Fp3;
    property P4: TGpDOMPoint read Fp4;
    function GetBounds: TGpDOMRectReadOnly;
    function ToJSON: string;
  end;

  // ---- DOMRectList ----

  TGpDOMRectList = class
  strict private
    FRects: TArray<TGpDOMRectReadOnly>;
  public
    constructor Create(const ARects: array of TGpDOMRectReadOnly);
    destructor Destroy; override;
    function GetLength: Integer;
    function Item(AIndex: Integer): TGpDOMRectReadOnly;
    property Length: Integer read GetLength;
    property Items[AIndex: Integer]: TGpDOMRectReadOnly read Item; default;
  end;

implementation

function TGpDOMRectReadOnly.GetTop: Double;
begin
  Result := Fy;
end;

function TGpDOMRectReadOnly.GetRight: Double;
begin
  Result := Fx + FWidth;
end;

function TGpDOMRectReadOnly.GetBottom: Double;
begin
  Result := Fy + FHeight;
end;

function TGpDOMRectReadOnly.GetLeft: Double;
begin
  Result := Fx;
end;

constructor TGpDOMRectReadOnly.Create(const AX, AY, AWidth, AHeight: Double);
begin
  inherited Create;
  Fx := AX;
  Fy := AY;
  FWidth := AWidth;
  FHeight := AHeight;
end;

constructor TGpDOMRectReadOnly.Create(const ARect: TGpRectF);
begin
  inherited Create;
  Fx := ARect.Left;
  Fy := ARect.Top;
  FWidth := ARect.Width;
  FHeight := ARect.Height;
end;

class function TGpDOMRectReadOnly.FromRect(const AOther: TGpDOMRectInit): TGpDOMRectReadOnly;
begin
  Result := TGpDOMRectReadOnly.Create(AOther.X, AOther.Y, AOther.Width, AOther.Height);
end;

function TGpDOMRectReadOnly.ToJSON: string;
begin
  Result := Format('{"x":%g,"y":%g,"width":%g,"height":%g}', [Fx, Fy, FWidth, FHeight]);
end;

class function TGpDOMRectInit.Default: TGpDOMRectInit;
begin
  Result.X := 0;
  Result.Y := 0;
  Result.Width := 0;
  Result.Height := 0;
end;

constructor TGpDOMRect.Create(const AX, AY, AWidth, AHeight: Double);
begin
  inherited Create;
  Fx := AX;
  Fy := AY;
  FWidth := AWidth;
  FHeight := AHeight;
end;

constructor TGpDOMRect.Create(const ARect: TGpRectF);
begin
  inherited Create;
  Fx := ARect.Left;
  Fy := ARect.Top;
  FWidth := ARect.Width;
  FHeight := ARect.Height;
end;

function TGpDOMRect.GetTop: Double;
begin
  Result := Fy;
end;

function TGpDOMRect.GetRight: Double;
begin
  Result := Fx + FWidth;
end;

function TGpDOMRect.GetBottom: Double;
begin
  Result := Fy + FHeight;
end;

function TGpDOMRect.GetLeft: Double;
begin
  Result := Fx;
end;

function TGpDOMRect.ToJSON: string;
begin
  Result := Format('{"x":%g,"y":%g,"width":%g,"height":%g}', [Fx, Fy, FWidth, FHeight]);
end;

class function TGpDOMRect.FromRect(const AOther: TGpDOMRectInit): TGpDOMRect;
begin
  Result := TGpDOMRect.Create(AOther.X, AOther.Y, AOther.Width, AOther.Height);
end;

class function TGpDOMPointInit.Default: TGpDOMPointInit;
begin
  Result.X := 0;
  Result.Y := 0;
  Result.Z := 0;
  Result.W := 1;
end;

constructor TGpDOMPointReadOnly.Create(const AX, AY, AZ, AW: Double);
begin
  inherited Create;
  Fx := AX;
  Fy := AY;
  Fz := AZ;
  Fw := AW;
end;

class function TGpDOMPointReadOnly.FromPoint(const AOther: TGpDOMPointInit): TGpDOMPointReadOnly;
begin
  Result := TGpDOMPointReadOnly.Create(AOther.X, AOther.Y, AOther.Z, AOther.W);
end;

function TGpDOMPointReadOnly.MatrixTransform(const AMatrix: TGpDOMMatrixInit): TGpDOMPoint;
begin
  Result := TGpDOMPoint.Create(0, 0, 0, 1);
end;

function TGpDOMPointReadOnly.ToJSON: string;
begin
  Result := Format('{"x":%g,"y":%g,"z":%g,"w":%g}', [Fx, Fy, Fz, Fw]);
end;

class function TGpDOMPoint.FromPoint(const AOther: TGpDOMPointInit): TGpDOMPoint;
begin
  Result := TGpDOMPoint.Create(AOther.X, AOther.Y, AOther.Z, AOther.W);
end;

constructor TGpDOMPoint.Create(const AX, AY, AZ, AW: Double);
begin
  inherited Create;
  Fx := AX;
  Fy := AY;
  Fz := AZ;
  Fw := AW;
end;

function TGpDOMPoint.ToJSON: string;
begin
  Result := Format('{"x":%g,"y":%g,"z":%g,"w":%g}', [Fx, Fy, Fz, Fw]);
end;

class function TGpDOMMatrix2DInit.Default: TGpDOMMatrix2DInit;
begin
  Result.A := 1; Result.B := 0; Result.C := 0; Result.D := 1;
  Result.E := 0; Result.F := 0;
  Result.M11 := 1; Result.M12 := 0; Result.M21 := 0; Result.M22 := 1;
  Result.M41 := 0; Result.M42 := 0;
end;

class function TGpDOMMatrixInit.Default: TGpDOMMatrixInit;
begin
  Result.M11 := 1; Result.M12 := 0; Result.M13 := 0; Result.M14 := 0;
  Result.M21 := 0; Result.M22 := 1; Result.M23 := 0; Result.M24 := 0;
  Result.M31 := 0; Result.M32 := 0; Result.M33 := 1; Result.M34 := 0;
  Result.M41 := 0; Result.M42 := 0; Result.M43 := 0; Result.M44 := 1;
  Result.Is2D := True;
end;

function TGpDOMMatrixReadOnly.GetA: Double;
begin
  Result := FM11;
end;

function TGpDOMMatrixReadOnly.GetB: Double;
begin
  Result := FM21;
end;

function TGpDOMMatrixReadOnly.GetC: Double;
begin
  Result := FM12;
end;

function TGpDOMMatrixReadOnly.GetD: Double;
begin
  Result := FM22;
end;

function TGpDOMMatrixReadOnly.GetE: Double;
begin
  Result := FM41;
end;

function TGpDOMMatrixReadOnly.GetF: Double;
begin
  Result := FM42;
end;

function TGpDOMMatrixReadOnly.GetIsIdentity: Boolean;
begin
  Result := (FM11 = 1) and (FM12 = 0) and (FM13 = 0) and (FM14 = 0) and
    (FM21 = 0) and (FM22 = 1) and (FM23 = 0) and (FM24 = 0) and
    (FM31 = 0) and (FM32 = 0) and (FM33 = 1) and (FM34 = 0) and
    (FM41 = 0) and (FM42 = 0) and (FM43 = 0) and (FM44 = 1);
end;

constructor TGpDOMMatrixReadOnly.Create(const AInit: string = '');
begin
  inherited Create;
  FM11 := 1; FM12 := 0; FM13 := 0; FM14 := 0;
  FM21 := 0; FM22 := 1; FM23 := 0; FM24 := 0;
  FM31 := 0; FM32 := 0; FM33 := 1; FM34 := 0;
  FM41 := 0; FM42 := 0; FM43 := 0; FM44 := 1;
  FIs2D := True;
end;

class function TGpDOMMatrixReadOnly.FromMatrix(const AOther: TGpDOMMatrixInit): TGpDOMMatrixReadOnly;
begin
  Result := TGpDOMMatrixReadOnly.Create;
end;

function TGpDOMMatrixReadOnly.Translate(const ATx, ATy, ATz: Double): TGpDOMMatrix;
var
  M: TGpDOMMatrix;
begin
  M := TGpDOMMatrix.Create;
  M.FM11 := FM11; M.FM12 := FM12; M.FM13 := FM13; M.FM14 := FM14;
  M.FM21 := FM21; M.FM22 := FM22; M.FM23 := FM23; M.FM24 := FM24;
  M.FM31 := FM31; M.FM32 := FM32; M.FM33 := FM33; M.FM34 := FM34;
  M.FM41 := FM41 + ATx; M.FM42 := FM42 + ATy; M.FM43 := FM43 + ATz; M.FM44 := FM44;
  M.FIs2D := FIs2D and (ATz = 0);
  Result := M;
end;

function TGpDOMMatrixReadOnly.Scale(const AScaleX, AScaleY, AScaleZ: Double;
  const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
var
  M: TGpDOMMatrix;
begin
  M := TGpDOMMatrix.Create;
  M.FM11 := FM11 * AScaleX; M.FM12 := FM12 * AScaleY; M.FM13 := FM13 * AScaleZ; M.FM14 := FM14;
  M.FM21 := FM21 * AScaleX; M.FM22 := FM22 * AScaleY; M.FM23 := FM23 * AScaleZ; M.FM24 := FM24;
  M.FM31 := FM31 * AScaleX; M.FM32 := FM32 * AScaleY; M.FM33 := FM33 * AScaleZ; M.FM34 := FM34;
  M.FM41 := FM41; M.FM42 := FM42; M.FM43 := FM43; M.FM44 := FM44;
  M.FIs2D := FIs2D and (AScaleZ = 1) and (AOriginZ = 0);
  Result := M;
end;

function TGpDOMMatrixReadOnly.Rotate(const ARotX, ARotY, ARotZ: Double): TGpDOMMatrix;
var
  M: TGpDOMMatrix;
begin
  M := TGpDOMMatrix.Create;
  M.FM11 := FM11; M.FM12 := FM12; M.FM13 := FM13; M.FM14 := FM14;
  M.FM21 := FM21; M.FM22 := FM22; M.FM23 := FM23; M.FM24 := FM24;
  M.FM31 := FM31; M.FM32 := FM32; M.FM33 := FM33; M.FM34 := FM34;
  M.FM41 := FM41; M.FM42 := FM42; M.FM43 := FM43; M.FM44 := FM44;
  M.FIs2D := FIs2D and (ARotX = 0) and (ARotY = 0);
  Result := M;
end;

function TGpDOMMatrixReadOnly.Multiply(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.Inverse: TGpDOMMatrix;
var
  Inv: TGpMatrix;
begin
  Result := TGpDOMMatrix.Create;
  Inv := TGpMatrix.Create(FM11, FM12, FM21, FM22, FM41, FM42);
  if Inv.TryInverse(Inv) then begin
    Result.FM11 := Inv.A; Result.FM12 := Inv.C;
    Result.FM21 := Inv.B; Result.FM22 := Inv.D;
    Result.FM41 := Inv.E; Result.FM42 := Inv.F;
  end;
end;

function TGpDOMMatrixReadOnly.TransformPoint(const APoint: TGpDOMPointInit): TGpDOMPoint;
begin
  Result := TGpDOMPoint.Create(
    FM11 * APoint.X + FM13 * APoint.Y + FM41,
    FM21 * APoint.X + FM22 * APoint.Y + FM42,
    0, 1);
end;

function TGpDOMMatrixReadOnly.ToFloat32Array: TArray<Single>;
begin
  Result := [FM11, FM12, FM13, FM14, FM21, FM22, FM23, FM24,
             FM31, FM32, FM33, FM34, FM41, FM42, FM43, FM44];
end;

function TGpDOMMatrixReadOnly.ToFloat64Array: TArray<Double>;
begin
  Result := [FM11, FM12, FM13, FM14, FM21, FM22, FM23, FM24,
             FM31, FM32, FM33, FM34, FM41, FM42, FM43, FM44];
end;

function TGpDOMMatrixReadOnly.ToJSON: string;
begin
  Result := Format('{"a":%g,"b":%g,"c":%g,"d":%g,"e":%g,"f":%g,' +
    '"m11":%g,"m12":%g,"m13":%g,"m14":%g,"m21":%g,"m22":%g,"m23":%g,"m24":%g,' +
    '"m31":%g,"m32":%g,"m33":%g,"m34":%g,"m41":%g,"m42":%g,"m43":%g,"m44":%g}',
    [FM11, FM21, FM12, FM22, FM41, FM42,
     FM11, FM12, FM13, FM14, FM21, FM22, FM23, FM24,
     FM31, FM32, FM33, FM34, FM41, FM42, FM43, FM44]);
end;

class function TGpDOMMatrixReadOnly.FromFloat32Array(const AArray: TArray<Single>): TGpDOMMatrixReadOnly;
begin
  Result := TGpDOMMatrixReadOnly.Create;
end;

class function TGpDOMMatrixReadOnly.FromFloat64Array(const AArray: TArray<Double>): TGpDOMMatrixReadOnly;
begin
  Result := TGpDOMMatrixReadOnly.Create;
end;

function TGpDOMMatrixReadOnly.ScaleNonUniform(const AScaleX, AScaleY: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.Scale3d(const AScale: Double; const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.RotateFromVector(const AX, AY: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.RotateAxisAngle(const AX, AY, AZ, AAngle: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.SkewX(const ASX: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.SkewY(const ASY: Double): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.FlipX: TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrixReadOnly.FlipY: TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrix.GetIsIdentity: Boolean;
begin
  Result := (FM11 = 1) and (FM12 = 0) and (FM13 = 0) and (FM14 = 0) and
    (FM21 = 0) and (FM22 = 1) and (FM23 = 0) and (FM24 = 0) and
    (FM31 = 0) and (FM32 = 0) and (FM33 = 1) and (FM34 = 0) and
    (FM41 = 0) and (FM42 = 0) and (FM43 = 0) and (FM44 = 1);
end;

constructor TGpDOMMatrix.Create;
begin
  inherited Create;
  FM11 := 1; FM12 := 0; FM13 := 0; FM14 := 0;
  FM21 := 0; FM22 := 1; FM23 := 0; FM24 := 0;
  FM31 := 0; FM32 := 0; FM33 := 1; FM34 := 0;
  FM41 := 0; FM42 := 0; FM43 := 0; FM44 := 1;
  FIs2D := True;
end;

function TGpDOMMatrix.TranslateSelf(const ATx, ATy, ATz: Double): TGpDOMMatrix;
begin
  FM41 := FM41 + ATx;
  FM42 := FM42 + ATy;
  FM43 := FM43 + ATz;
  FIs2D := FIs2D and (ATz = 0);
  Result := Self;
end;

function TGpDOMMatrix.ScaleSelf(const AScaleX, AScaleY, AScaleZ: Double;
  const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
begin
  FM11 := FM11 * AScaleX; FM12 := FM12 * AScaleY; FM13 := FM13 * AScaleZ;
  FM21 := FM21 * AScaleX; FM22 := FM22 * AScaleY; FM23 := FM23 * AScaleZ;
  FM31 := FM31 * AScaleX; FM32 := FM32 * AScaleY; FM33 := FM33 * AScaleZ;
  FIs2D := FIs2D and (AScaleZ = 1) and (AOriginZ = 0);
  Result := Self;
end;

function TGpDOMMatrix.RotateSelf(const ARotX, ARotY, ARotZ: Double): TGpDOMMatrix;
begin
  FIs2D := FIs2D and (ARotX = 0) and (ARotY = 0);
  Result := Self;
end;

function TGpDOMMatrix.MultiplySelf(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.PreMultiplySelf(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.InvertSelf: TGpDOMMatrix;
var
  Inv: TGpMatrix;
begin
  Inv := TGpMatrix.Create(FM11, FM12, FM21, FM22, FM41, FM42);
  if Inv.TryInverse(Inv) then begin
    FM11 := Inv.A; FM12 := Inv.C;
    FM21 := Inv.B; FM22 := Inv.D;
    FM41 := Inv.E; FM42 := Inv.F;
  end;
  Result := Self;
end;

function TGpDOMMatrix.SetMatrixValue(const ATransformList: string): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.ToJSON: string;
begin
  Result := Format('{"a":%g,"b":%g,"c":%g,"d":%g,"e":%g,"f":%g,' +
    '"m11":%g,"m12":%g,"m13":%g,"m14":%g,"m21":%g,"m22":%g,"m23":%g,"m24":%g,' +
    '"m31":%g,"m32":%g,"m33":%g,"m34":%g,"m41":%g,"m42":%g,"m43":%g,"m44":%g}',
    [FM11, FM21, FM12, FM22, FM41, FM42,
     FM11, FM12, FM13, FM14, FM21, FM22, FM23, FM24,
     FM31, FM32, FM33, FM34, FM41, FM42, FM43, FM44]);
end;

class function TGpDOMMatrix.FromMatrix(const AOther: TGpDOMMatrixInit): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

class function TGpDOMMatrix.FromFloat32Array(const AArray: TArray<Single>): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

class function TGpDOMMatrix.FromFloat64Array(const AArray: TArray<Double>): TGpDOMMatrix;
begin
  Result := TGpDOMMatrix.Create;
end;

function TGpDOMMatrix.Scale3dSelf(const AScale: Double; const AOriginX, AOriginY, AOriginZ: Double): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.RotateFromVectorSelf(const AX, AY: Double): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.RotateAxisAngleSelf(const AX, AY, AZ, AAngle: Double): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.SkewXSelf(const ASX: Double): TGpDOMMatrix;
begin
  Result := Self;
end;

function TGpDOMMatrix.SkewYSelf(const ASY: Double): TGpDOMMatrix;
begin
  Result := Self;
end;

class function TGpDOMQuadInit.Default: TGpDOMQuadInit;
begin
  Result.P1 := TGpDOMPointInit.Default;
  Result.P2 := TGpDOMPointInit.Default;
  Result.P3 := TGpDOMPointInit.Default;
  Result.P4 := TGpDOMPointInit.Default;
end;

constructor TGpDOMQuad.Create(const AP1, AP2, AP3, AP4: TGpDOMPointInit);
begin
  inherited Create;
  Fp1 := TGpDOMPoint.Create(AP1.X, AP1.Y, AP1.Z, AP1.W);
  Fp2 := TGpDOMPoint.Create(AP2.X, AP2.Y, AP2.Z, AP2.W);
  Fp3 := TGpDOMPoint.Create(AP3.X, AP3.Y, AP3.Z, AP3.W);
  Fp4 := TGpDOMPoint.Create(AP4.X, AP4.Y, AP4.Z, AP4.W);
end;

constructor TGpDOMQuad.Create(const ARect: TGpDOMRectReadOnly);
begin
  inherited Create;
  Fp1 := TGpDOMPoint.Create(ARect.X, ARect.Y, 0, 1);
  Fp2 := TGpDOMPoint.Create(ARect.Right, ARect.Y, 0, 1);
  Fp3 := TGpDOMPoint.Create(ARect.Right, ARect.Bottom, 0, 1);
  Fp4 := TGpDOMPoint.Create(ARect.X, ARect.Bottom, 0, 1);
end;

destructor TGpDOMQuad.Destroy;
begin
  Fp1.Free; Fp2.Free; Fp3.Free; Fp4.Free;
  inherited Destroy;
end;

class function TGpDOMQuad.FromRect(const AOther: TGpDOMRectInit): TGpDOMQuad;
var
  R: TGpDOMRectReadOnly;
begin
  R := TGpDOMRectReadOnly.FromRect(AOther);
  try
    Result := TGpDOMQuad.Create(R);
  finally
    R.Free;
  end;
end;

class function TGpDOMQuad.FromQuad(const AOther: TGpDOMQuadInit): TGpDOMQuad;
begin
  Result := TGpDOMQuad.Create(AOther.P1, AOther.P2, AOther.P3, AOther.P4);
end;

function TGpDOMQuad.GetBounds: TGpDOMRectReadOnly;
var
  MinX, MinY, MaxX, MaxY: Double;
begin
  MinX := Min(Min(Fp1.X, Fp2.X), Min(Fp3.X, Fp4.X));
  MinY := Min(Min(Fp1.Y, Fp2.Y), Min(Fp3.Y, Fp4.Y));
  MaxX := Max(Max(Fp1.X, Fp2.X), Max(Fp3.X, Fp4.X));
  MaxY := Max(Max(Fp1.Y, Fp2.Y), Max(Fp3.Y, Fp4.Y));
  Result := TGpDOMRectReadOnly.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
end;

function TGpDOMQuad.ToJSON: string;
begin
  Result := Format('{"p1":%s,"p2":%s,"p3":%s,"p4":%s}', [Fp1.ToJSON, Fp2.ToJSON, Fp3.ToJSON, Fp4.ToJSON]);
end;

constructor TGpDOMRectList.Create(const ARects: array of TGpDOMRectReadOnly);
var
  I: Integer;
begin
  inherited Create;
  SetLength(FRects, High(ARects) + 1);
  for I := 0 to High(ARects) do
    FRects[I] := ARects[I];
end;

destructor TGpDOMRectList.Destroy;
var
  R: TGpDOMRectReadOnly;
begin
  for R in FRects do
    R.Free;
  inherited Destroy;
end;

function TGpDOMRectList.GetLength: Integer;
begin
  Result := System.Length(FRects);
end;

function TGpDOMRectList.Item(AIndex: Integer): TGpDOMRectReadOnly;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FRects)) then
    Result := FRects[AIndex]
  else
    Result := nil;
end;

end.