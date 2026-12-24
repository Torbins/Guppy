{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs47Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 47: Gp.JsNative RTTI bridge. [TGpJsExposed]/[TGpJsName] members
  and published members of bridged classes are visible from JS;
  Pascal->JS wrapping is identity-cached, JS->Pascal calls convert
  by RTTI type, run under TGpTry.Capture (7.a) and surface failures
  as JS Errors (44.g pending-throw) — no exception crosses.
  TGpResult Err becomes a thrown Error. JS-constructed instances
  are owned by their wrappers and freed by the 44.c GC.
  Staged: events (tkMethod properties), var/out parameters (member
  not exposed), dynamic-array and record parameters (except
  TGpJsValue pass-through), interface conversion beyond nil and
  IGpJsValueObject returns, generic and non-register methods. }

uses
  System.Math,
  System.Rtti,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.JsNative in '..\..\src\Gp.Js\Gp.JsNative.pas';

{$M+}
type
  TGpJsCounter = class
  strict private
    FCount: Integer;
    FCaption: string;
    FLevel: Integer;
    procedure SetLevel(const AValue: Integer);
  public
    class var DestroyCount: Integer;
    constructor Create; overload;
    constructor Create(const AStart: Integer); overload;
    destructor Destroy; override;
    [TGpJsExposed('inc')]
    procedure Increment;
    [TGpJsExposed]
    function Add(const N: Integer): Integer;
    [TGpJsName('bump')]
    procedure Bump(const N: Integer);
    [TGpJsExposed]
    function Greet(const Who: string = 'world'): string;
    [TGpJsExposed]
    function Fail: Integer;
    [TGpJsExposed]
    function TryDiv(const A, B: Integer): TGpResult<Integer, TGpError>;
    [TGpJsExposed]
    function Twice(const V: TGpJsValue): TGpJsValue;
    [TGpJsExposed]
    function ApplyCallback(const Cb: TGpJsValue; const X: Integer): Integer;
    [TGpJsExposed]
    function Me: TGpJsCounter;
    [TGpJsExposed]
    procedure SplitText(const S: string; out A, B: string);
    function Secret: Integer;
    [TGpJsExposed]
    property Count: Integer read FCount write FCount;
  published
    property Caption: string read FCaption write FCaption;
    property Level: Integer read FLevel write SetLevel;
    function PublishedAdd(const N: Integer): Integer;
  end;

  [TGpJsExposed('Widget')]
  TGpJsWidget = class
  strict private
    FCaption: string;
  public
    constructor Create(const ACaption: string);
  published
    property Caption: string read FCaption write FCaption;
    function Shout: string;
  end;

constructor TGpJsCounter.Create;
begin
  inherited Create;
  FCount := 0;
  FCaption := 'counter';
  FLevel := 0;
end;

constructor TGpJsCounter.Create(const AStart: Integer);
begin
  inherited Create;
  FCount := AStart;
  FCaption := 'counter';
  FLevel := 0;
end;

destructor TGpJsCounter.Destroy;
begin
  Inc(DestroyCount);
  inherited Destroy;
end;

procedure TGpJsCounter.SetLevel(const AValue: Integer);
begin
  if AValue < 0 then
    raise EArgumentException.Create('level must be >= 0');
  FLevel := AValue;
end;

procedure TGpJsCounter.Increment;
begin
  Inc(FCount);
end;

function TGpJsCounter.Add(const N: Integer): Integer;
begin
  Inc(FCount, N);
  Result := FCount;
end;

procedure TGpJsCounter.Bump(const N: Integer);
begin
  Inc(FCount, N);
end;

function TGpJsCounter.Greet(const Who: string): string;
begin
  Result := 'hello ' + Who;
end;

function TGpJsCounter.Fail: Integer;
begin
  raise Exception.Create('counter boom');
end;

function TGpJsCounter.TryDiv(const A, B: Integer): TGpResult<Integer, TGpError>;
begin
  if B = 0 then
    Result := TGpResult<Integer, TGpError>.Err(
      TGpError.Create(GpStatusInvalidArgument, 'division by zero'))
  else
    Result := TGpResult<Integer, TGpError>.Ok(A div B);
end;

function TGpJsCounter.Twice(const V: TGpJsValue): TGpJsValue;
begin
  Result := V;
end;

function TGpJsCounter.ApplyCallback(const Cb: TGpJsValue;
  const X: Integer): Integer;
var
  Res: TGpJsValue;
begin
  if TGpJsEvaluator.CallValue(Cb, TGpJsValue.MakeUndefined,
    TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(X)), Res) and
    Res.IsNumber then
    Result := Trunc(Res.Number)
  else
    Result := -1;
end;

function TGpJsCounter.Me: TGpJsCounter;
begin
  Result := Self;
end;

procedure TGpJsCounter.SplitText(const S: string; out A, B: string);
var
  P: Integer;
begin
  P := Pos(' ', S);
  if P > 0 then
  begin
    A := Copy(S, 1, P - 1);
    B := Copy(S, P + 1, MaxInt);
  end
  else
  begin
    A := S;
    B := '';
  end;
end;

function TGpJsCounter.Secret: Integer;
begin
  Result := 12345;
end;

function TGpJsCounter.PublishedAdd(const N: Integer): Integer;
begin
  Inc(FCount, N);
  Result := FCount;
end;

constructor TGpJsWidget.Create(const ACaption: string);
begin
  inherited Create;
  FCaption := ACaption;
end;

function TGpJsWidget.Shout: string;
begin
  Result := UpperCase(FCaption);
end;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Bridge: IGpJsNativeBridge;
  PascalCounter: TGpJsCounter;
  CounterVal, CtorVal, WidgetCtorVal: TGpJsValue;
  R: TGpJsEvalResult;

function ExecOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

function EvalOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckStr(const Source, Expected, Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueString) or (V.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString, ' want ', Expected);
    Halt(1);
  end;
end;

procedure CheckNum(const Source: string; const Expected: Double;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueNumber) or (V.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckBool(const Source: string; const Expected: Boolean;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Bridge := TGpJsNativeBridge.Create(Realm);
  Env := TGpJsEnvironment.Create(Realm);
  PascalCounter := TGpJsCounter.Create(40);
  TGpJsCounter.DestroyCount := 0;
  try
    CounterVal := Bridge.WrapObject(PascalCounter);
    Env.Define('counter', CounterVal);

    // identity cache + unwrap
    var Again := Bridge.WrapObject(PascalCounter);
    Check(Again.IsObject and (Again.ObjectValue = CounterVal.ObjectValue),
      'WrapObject identity');
    var Unwrapped: TObject;
    Check(Bridge.TryUnwrapObject(CounterVal, Unwrapped) and
      (Unwrapped = PascalCounter), 'TryUnwrapObject round-trip');
    Check(Bridge.UnwrapObject(EvalOk('({})')) = nil,
      'plain JS object does not unwrap');
    Check(Bridge.WrapObject(nil).IsNull, 'WrapObject nil is JS null');

    // exposed vs hidden surfaces
    CheckStr('typeof counter.Add', 'function', 'exposed method visible');
    CheckStr('typeof counter.Secret', 'undefined',
      'unattributed public method hidden');
    CheckStr('typeof counter.SplitText', 'undefined',
      'var/out method not exposed');
    CheckStr('typeof counter.bump', 'function', 'TGpJsName rename visible');
    CheckStr('typeof counter.Bump', 'undefined',
      'Pascal name hidden after rename');
    CheckStr('typeof counter.PublishedAdd', 'function',
      'published method exposed');

    // Pascal->JS->Pascal round trips
    CheckNum('counter.Add(2)', 42, 'Add through bridge');
    Check(PascalCounter.Count = 42, 'Pascal state updated by JS call');
    ExecOk('counter.inc();');
    CheckNum('counter.Count', 43, 'Count property reflects Pascal');
    ExecOk('counter.bump(7);');
    Check(PascalCounter.Count = 50, 'renamed method mutates Pascal');
    ExecOk('counter.Count = 41;');
    Check(PascalCounter.Count = 41, 'property write reaches Pascal');
    CheckNum('counter.Add(1.9)', 42, 'number arg truncates to Integer');
    CheckBool('counter.Me() === counter', True, 'method returning Self wraps identically');
    CheckStr('counter.Greet()', 'hello ',
      'missing trailing arg fills type default (staged)');
    CheckStr('counter.Greet(''JS'')', 'hello JS', 'string parameter');
    CheckNum('counter.PublishedAdd(8)', 50, 'published method call');

    // published properties both directions
    PascalCounter.Caption := 'from-pascal';
    CheckStr('counter.Caption', 'from-pascal', 'published prop Pascal->JS');
    ExecOk('counter.Caption = ''from-js'';');
    Check(PascalCounter.Caption = 'from-js', 'published prop JS->Pascal');
    ExecOk('counter.Level = 3;');
    Check(PascalCounter.Level = 3, 'Level set ok');

    // exceptions never cross: JS Error, Pascal stays alive
    CheckBool('(function() { try { counter.Fail(); return false; }' +
      ' catch (e) { return (e instanceof Error) &&' +
      ' e.message.indexOf(''counter boom'') >= 0; } })()',
      True, 'Pascal exception becomes JS Error');
    CheckBool('(function() { try { counter.Level = -1; return false; }' +
      ' catch (e) { return e instanceof Error &&' +
      ' e.message.indexOf(''level must be >= 0'') >= 0; } })()',
      True, 'setter exception becomes JS Error');
    Check(PascalCounter.Level = 3, 'failed setter leaves state unchanged');
    CheckNum('counter.Add(0)', 50, 'bridge still works after exceptions');

    // TGpResult (7.a)
    CheckNum('counter.TryDiv(10, 2)', 5, 'TGpResult Ok unwraps');
    CheckBool('(function() { try { counter.TryDiv(1, 0); return false; }' +
      ' catch (e) { return (e instanceof Error) &&' +
      ' e.message.indexOf(''division by zero'') >= 0; } })()',
      True, 'TGpResult Err throws Error with TGpError message');

    // TGpJsValue pass-through + JS callbacks into Pascal
    CheckBool('(function() { var o = {a: 1};' +
      ' return counter.Twice(o) === o; })()',
      True, 'TGpJsValue parameter identity');
    CheckNum('counter.ApplyCallback(function(x) { return x * 3; }, 7)', 21,
      'JS callback invoked from Pascal');

    // wrong-argument and wrong-object failures are JS errors
    CheckBool('(function() { try { counter.Add(''x''); return false; }' +
      ' catch (e) { return e instanceof Error; } })()',
      True, 'bad argument conversion throws Error');
    CheckBool('(function() { try { counter.Add.call({}); return false; }' +
      ' catch (e) { return e instanceof Error; } })()',
      True, 'method on wrong this throws Error');

    // class exposure + JS construction (owned instances)
    CtorVal := Bridge.ExposeClass(TGpJsCounter, 'Counter');
    Bridge.InstallGlobal('Counter', CtorVal);
    CheckStr('typeof Counter', 'function', 'exposed constructor global');
    CheckNum('(new Counter(40)).Add(2)', 42, 'JS new with arg converts');
    CheckNum('(new Counter()).Count', 0, 'JS new default overload');
    CheckBool('(function() { var t = new Counter(1); return t instanceof Counter; })()',
      True, 'JS-constructed instance instanceof');
    CheckBool('(function() { try { Counter(1); return false; }' +
      ' catch (e) { return e instanceof Error; } })()',
      True, 'constructor without new throws');

    // class-level attribute supplies the default JS name
    WidgetCtorVal := Bridge.ExposeClass(TGpJsWidget);
    var WidgetFn := TGpJsFunction(WidgetCtorVal.ObjectValue);
    Check(WidgetFn.Name = 'Widget', 'class attribute name used');
    Bridge.InstallGlobal('Widget', WidgetCtorVal);
    CheckStr('(new Widget(''hey'')).Caption', 'hey', 'Widget ctor + published prop');
    CheckStr('(new Widget(''hey'')).Shout()', 'HEY', 'Widget published method');

    // public conversion API
    var Ctx := TRttiContext.Create;
    try
      var NumVal: TGpJsValue;
      var ErrStr: string;
      Check(Bridge.TryJsFromTValue(TValue.From<Integer>(7), NumVal, ErrStr) and
        NumVal.IsNumber and (NumVal.Number = 7), 'TryJsFromTValue Integer');
      var StrVal: TValue;
      Check(Bridge.TryTValueFromJs(TGpJsValue.MakeString('abc'),
        Ctx.GetType(TypeInfo(string)), StrVal, ErrStr) and
        (StrVal.AsString = 'abc'), 'TryTValueFromJs string');
      Check(not Bridge.TryTValueFromJs(TGpJsValue.MakeString('x'),
        Ctx.GetType(TypeInfo(Integer)), StrVal, ErrStr) and
        (ErrStr <> ''), 'TryTValueFromJs mismatched kind fails with message');
    finally
      Ctx.Free;
    end;

    // GC: rooted wrapper survives; JS-owned instance is freed.
    // (Pin in the realm global scope: the child Env scope is only
    // traced while executing — the 44.c Pascal-pin contract.)
    Realm.GlobalScope.Define('keepCounter', CounterVal);
    Realm.Heap.CollectAll;
    CheckNum('keepCounter.Add(0)', 50, 'rooted wrapper survives CollectAll');
    var DestroyBefore := TGpJsCounter.DestroyCount;
    ExecOk('(function() { var t = new Counter(1); t.inc(); })();');
    Realm.Heap.CollectAll;
    ExecOk('1;');
    Check(TGpJsCounter.DestroyCount = DestroyBefore + 1,
      'JS-owned instance destructor runs after CollectAll');
  finally
    Env := nil;
    Realm.Free;
    Bridge := nil;
    PascalCounter.Free;
  end;
  Writeln('GpJs47Tests PASS');
end.
