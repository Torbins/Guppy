{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Evaluator;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Base,
  Gp.Js,
  Gp.Js.Environment,
  Gp.Js.Functions,
  Gp.Js.GC,
  Gp.Js.Scope,
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Value;

const
  GpJsEvaluatorUnitVersion = 1;

type
  TGpJsEvalResult = TGpResult<TGpJsValue, TGpJsError>;

  // 43.a statement completion (ECMAScript completion records, staged:
  // runtime errors become Throw completions carrying a string value).
  TGpJsCompletionKind = (
    gpJsCompletionNormal,
    gpJsCompletionBreak,
    gpJsCompletionContinue,
    gpJsCompletionReturn,
    gpJsCompletionThrow
  );

  TGpJsCompletion = record
    Kind: TGpJsCompletionKind;
    Value: TGpJsValue;
    LabelName: string;
    // 65.h: False for an empty completion (a statement that yields no
    // value, e.g. an empty Block or a declaration); a following empty
    // statement must not overwrite a previous value in a StatementList.
    HasValue: Boolean;
    class function Normal(const AValue: TGpJsValue): TGpJsCompletion; static; inline;
    class function Empty: TGpJsCompletion; static; inline;
    class function Break(const ALabel: string): TGpJsCompletion; static; inline;
    class function Continue(const ALabel: string): TGpJsCompletion; static; inline;
    class function Return(const AValue: TGpJsValue): TGpJsCompletion; static; inline;
    class function Throw(const AValue: TGpJsValue): TGpJsCompletion; static; inline;
  end;

  // 44.e abstract operations (44.f built-ins consume these).
  // False = TypeError-style failure. Results are var (not out):
  // callers pass the same variable as const input and result, and
  // Delphi clears out parameters on entry (44.e verification).
  TGpJsPrimitiveHint = (gpJsHintNumber, gpJsHintString, gpJsHintDefault);

  TGpJsEvaluator = record
  private
    class function CallWithNewTarget(const Func: TGpJsFunction;
      const AThis, ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; static;
  public
    class function Eval(const Node: TGpJsNode; const Env: IGpJsEnvironment): TGpJsEvalResult; static;
    class function EvalSource(const Source: string; const Env: IGpJsEnvironment): TGpJsEvalResult; static;
    // 43.a: execute a statement/program AST. Uncaught throw and stray
    // break/continue map to Err; normal/return map to Ok(completion value).
    class function Execute(const Node: TGpJsNode; const Env: IGpJsEnvironment): TGpJsEvalResult; static;
    class function ExecSource(const Source: string; const Env: IGpJsEnvironment): TGpJsEvalResult; static;
    class procedure InstantiateModule(const Node: TGpJsNode;
      const Env: IGpJsEnvironment); static;
    class function ExecuteModule(const Node: TGpJsNode;
      const Env: IGpJsEnvironment): TGpJsValue; static;
    // 43.b: invoke a JS function value (call syntax is 43.c; [[Call]]
    // semantics proper are 44.d). False on throw/infrastructure failure.
    class function CallFunction(const Func: TGpJsFunction; const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; static;
    // 44.f: build a function from parameter/body source in the
    // given scope (the Function constructor); nil on parse failure.
    class function MakeFunctionFromSource(const AParams, ABody: string;
      const AScope: IGpJsScope; const AKind: string = 'function'): TGpJsFunction; static;
    // 44.f completion: execute with the raw completion record
    // exposed (the eval builtin needs thrown-value identity,
    // which the TGpResult error mapping would flatten).
    class function ExecCompletion(const Node: TGpJsNode;
      const Env: IGpJsEnvironment; out ACompletion: TGpJsCompletion): Boolean; static;
    // 45: call a callable JS value (promise reactions/handlers).
    class function CallValue(const AFunc: TGpJsValue; const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; static;
    // 25.4.1.5 NewPromiseCapability: Construct(C, «executor») — create
    // a new object with C's prototype, call C as a constructor with
    // this = new object, return the result (or the new object if C
    // returns a non-object). C must have IsConstructor = True.
    class function Construct(const Ctor: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; static;
    // 65.k: [[Construct]] with an explicit newTarget (Reflect.construct
    // and cross-realm prototype fallback).
    class function ConstructWithNewTarget(const Ctor, ANewTarget: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; static;
    // 65.k: GlobalDeclarationInstantiation pre-check for a script
    // program ($262.evalScript): validates var/function/lexical
    // declarations against the current global bindings before any
    // statement runs. Returns False with AErrorClass 'SyntaxError'
    // or 'TypeError' when instantiation must abort.
    class function ValidateGlobalDeclaration(const Node: TGpJsNode;
      const Env: IGpJsEnvironment; out AErrorClass, AErrorMessage: string): Boolean; static;
    // Effective strict context of the code currently executing on
    // this thread (direct eval inherits it).
    class function CurrentStrictMode: Boolean; static;
    // Caller environment of a syntactic `eval(...)` call currently
    // executing on this thread (nil for indirect eval / no eval in
    // progress): the eval builtin runs in it so its var declarations
    // and assignments land in the caller's bindings.
    class function CurrentEvalEnv: IGpJsEnvironment; static;
    class function EvalAllowsNewTarget: Boolean; static;
  end;

function JsToPrimitive(const V: TGpJsValue; const AHInt: TGpJsPrimitiveHint;
  var AResult: TGpJsValue): Boolean;
function JsOrdinaryToPrimitive(const V: TGpJsValue; const AHint: TGpJsPrimitiveHint;
  out AResult: TGpJsValue; const ADefaultToString: Boolean = False): Boolean;
function JsToString(const V: TGpJsValue; var AResult: string): Boolean;
function JsToNumber(const V: TGpJsValue; var AResult: Double): Boolean;
function JsToNumeric(const V: TGpJsValue; var AResult: TGpJsValue): Boolean;
function JsToPropertyKey(const V: TGpJsValue; var AResult: TGpJsValue): Boolean;
function JsNumberPow(const A, B: Double): Double;
function StrictEqual(const A, B: TGpJsValue): Boolean;
// 44.g: pending-throw channel. Converson/native failures set the
// value JS `throw` would carry (identity preserved); EvalToCompletion
// turns it into a Throw completion. Take clears the channel.
procedure GpJsSetPendingThrow(const AValue: TGpJsValue);
// 45: build a TypeError value (through the realm TypeError
// constructor resolved at the current entry, else the staged
// string form) for promise rejection reasons.
function GpJsMakeTypeErrorValue(const AMsg: string;
  out AResult: TGpJsValue): Boolean;
// Diagnostic: heap-less legacy env roots retained (44.g verify).
function GpJsLegacyRootCount: Integer;
function GpJsTakePendingThrow(out AValue: TGpJsValue): Boolean;
function GpJsHasPendingThrow: Boolean;
function GpJsTypeError(const AMsg: string): Boolean;
function GpJsOrdinaryHasInstance(const ACtor, AValue: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
function GpJsCurrentIntrinsicPrototype(const AName: string): IGpJsObject;
function GpJsNativeNewTarget: TGpJsValue;
function GpJsCaptureStack: string;
procedure GpJsInstallAsyncIntrinsics(const AScope: IGpJsScope);

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.Math,
  System.SyncObjs,
  System.SysUtils,
  Gp.Js.Promise,
  Gp.Js.RegExp;

class function TGpJsCompletion.Normal(const AValue: TGpJsValue): TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionNormal;
  Result.Value := AValue;
  Result.HasValue := True;
end;

class function TGpJsCompletion.Empty: TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionNormal;
  Result.Value := TGpJsValue.MakeUndefined;
end;

class function TGpJsCompletion.Break(const ALabel: string): TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionBreak;
  Result.Value := TGpJsValue.MakeUndefined;
  Result.LabelName := ALabel;
end;

class function TGpJsCompletion.Continue(const ALabel: string): TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionContinue;
  Result.Value := TGpJsValue.MakeUndefined;
  Result.LabelName := ALabel;
end;

class function TGpJsCompletion.Return(const AValue: TGpJsValue): TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionReturn;
  Result.Value := AValue;
  Result.HasValue := True;
end;

class function TGpJsCompletion.Throw(const AValue: TGpJsValue): TGpJsCompletion;
begin
  Result := Default(TGpJsCompletion);
  Result.Kind := gpJsCompletionThrow;
  Result.Value := AValue;
  Result.HasValue := True;
end;

// 43.f.x generator objects: the body runs on its own thread and
// yield suspends it with an event hand-off (the calling thread blocks
// in next(), so JS execution stays effectively single-threaded).
type
  TGpJsGeneratorObject = class;
  TGpJsGeneratorObject = class(TGpJsObject)
  private type
    TAsyncRequest = record
      Mode: Integer;
      Value, Promise: TGpJsValue;
    end;
  private
    FFunc: TGpJsFunction;
    FThread: TThread;
    FResumeEvent: TEvent;
    FYieldEvent: TEvent;
    FState: Integer; // 0 new, 1 suspended/running, 2 completed
    FExecuting: Boolean; // 65.i: body thread is running (not suspended)
    FYieldValue: TGpJsValue;
    // yield* sync delegation: inner iterator result returned to
    // the resuming caller verbatim (its value is not read here).
    FYieldPassthrough: IGpJsObject;
    FResumeValue: TGpJsValue;
    FResumeMode: Integer; // 0 send, 1 throw, 2 return
    FFinalValue: TGpJsValue;
    FFinalIsThrow: Boolean;
    FGCHeap: TGpJsGCHeap; // 44.c.1: heap captured for the body thread
    FCallEnv: IGpJsEnvironment;
    FAsyncFrame: TGpJsPromise;
    FAsyncFrameValue: TGpJsValue;
    FRequests: TQueue<TAsyncRequest>;
    FAsyncIdle, FAsyncRooted: Boolean;
    procedure ShutdownThread;
    procedure ThreadMain;
    procedure AsyncThreadMain;
    procedure FinishAsyncRequest(const AValue: TGpJsValue; const ADone, ARejected: Boolean);
    procedure UnrootAsync;
    function EnqueueAsync(const AMode: Integer; const AValue: TGpJsValue): TGpJsValue;
    function ResultObject(const AValue: TGpJsValue; const ADone: Boolean): TGpJsValue;
    function YieldedResult: TGpJsValue;
  public
    constructor Create(const AFunc: TGpJsFunction; const ACallEnv: IGpJsEnvironment);
    destructor Destroy; override;
    function Suspend(const AValue: TGpJsValue; out ASendValue: TGpJsValue;
      out AMode: Integer; const AAwaitValue: Boolean = True;
      const ATracedStack: Boolean = False): Boolean;
    function SuspendResult(const AResultObj: IGpJsObject;
      out ASendValue: TGpJsValue; out AMode: Integer): Boolean;
    function NextCalling(const ASend: TGpJsValue; out AResult: TGpJsValue): Boolean;
    function ThrowCalling(const AThrown: TGpJsValue; out AResult: TGpJsValue): Boolean;
    function ReturnCalling(const AValue: TGpJsValue; out AResult: TGpJsValue): Boolean;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

  TGpJsGeneratorThread = class(TThread)
  private
    FGen: TGpJsGeneratorObject;
  protected
    procedure Execute; override;
  public
    constructor CreateSuspended(const AGen: TGpJsGeneratorObject);
  end;

  // 45: async function bodies run on a dedicated thread (same
  // mechanism as generators): the caller waits only for the first
  // segment (up to the first await), later segments are resumed
  // by promise reaction jobs on the event-loop thread, so JS
  // execution stays effectively single-threaded.
  TGpJsAsyncThread = class(TThread)
  private
    FPromise: TGpJsPromise;
    FModuleBody: TGpJsNode;
    FModuleEnv: IGpJsEnvironment;
  protected
    procedure Execute; override;
  public
    constructor CreateSuspended(const APromise: TGpJsPromise);
    procedure ThreadMain;
  end;

threadvar
  GCurrentGenerator: TGpJsGeneratorObject;
  GCurrentAsync: TGpJsPromise; // 45: promise whose async frame runs here
  GThrowPending: Boolean;
  GThrowValue: TGpJsValue;
  GReturnPending: Boolean;
  GReturnValue: TGpJsValue;
  GDirectEvalEnv: IGpJsEnvironment; // caller env of a running direct eval
  GNativeNewTarget: TGpJsValue;

// 44.c.3: execution-environment lifetime is GC-pool ownership plus
// explicit frame roots. Environments/scopes created during execution
// self-register in the current heap; while a frame is executing (and,
// for generators, while suspended) its Env is a refcounted GC root
// via Push/PopEnvRoot. Closures keep their captured scopes alive
// through the function->scope trace edge after the frame pops. (The
// pre-44.c.3 immortal GExecEnvs/GStagedScopes registries are gone.)
var
  // Genuinely heap-less executions (Pascal-direct calls on functions
  // whose scope chain reaches no registered heap) keep pre-44.c.3
  // legacy lifetime: envs retained here until unit finalization.
  GLegacyEnvRoots: TList<IGpJsGCObject>;

procedure PushEnvRoot(const E: IGpJsEnvironment);
var
  H: TGpJsGCHeap;
begin
  if E = nil then
    Exit;
  H := GpJsCurrentGCHeap;
  if H = nil then
    H := E.GCHeap; // heap this env registered into, if any
  if H <> nil then
    H.AddRoot(E)
  else if GLegacyEnvRoots <> nil then
    GLegacyEnvRoots.Add(E);
end;

function GpJsLegacyRootCount: Integer;
begin
  if GLegacyEnvRoots <> nil then
    Result := GLegacyEnvRoots.Count
  else
    Result := 0;
end;

procedure PopEnvRoot(const E: IGpJsEnvironment);
var
  H: TGpJsGCHeap;
begin
  if E = nil then
    Exit;
  H := GpJsCurrentGCHeap;
  if H = nil then
    H := E.GCHeap;
  if H <> nil then
    H.RemoveRoot(E);
  // No heap: legacy retention (see GLegacyEnvRoots) — pop is a no-op.
end;

// 44.g pending-throw channel (see interface note).
threadvar
  GPendingThrow: TGpJsValue;
  GPendingThrowSet: Boolean;
  GErrorCtorVal: TGpJsValue;
  GErrorCtorSet: Boolean;
  GStrictMode: Boolean; // effective strict context of running code
  GProgramDepth: Integer; // 65.b: >0 inside a program (script) body
  GFunctionDepth: Integer; // 65.b: >0 inside a function body execution
  GBlockDepth: Integer; // 65.b: >0 inside a nested block (try block excluded)
  GDirectEvalActive: Boolean; // 65.k: inside a non-strict direct eval program

procedure GpJsSetPendingThrow(const AValue: TGpJsValue);
begin
  GPendingThrow := AValue;
  GPendingThrowSet := True;
end;

function GpJsHasPendingThrow: Boolean;
begin
  Result := GPendingThrowSet;
end;

// Boundary hygiene: Eval/Execute finally blocks clear the channel
// so a failure surfaced as TGpResult.Err cannot retain its error
// object in the threadvar until shutdown.
procedure ClearPendingThrow;
begin
  GPendingThrow := TGpJsValue.MakeUndefined;
  GPendingThrowSet := False;
end;

function GpJsTakePendingThrow(out AValue: TGpJsValue): Boolean;
begin
  Result := GPendingThrowSet;
  if Result then
  begin
    AValue := GPendingThrow;
    GPendingThrowSet := False;
    GPendingThrow := TGpJsValue.MakeUndefined;
  end
  else
    AValue := TGpJsValue.MakeUndefined;
end;

procedure PushErrorCtorFromScope(const AScope: IGpJsScope;
  out APrevVal: TGpJsValue; out APrevSet: Boolean);
var
  V: TGpJsValue;
begin
  APrevVal := GErrorCtorVal;
  APrevSet := GErrorCtorSet;
  // Only override when this scope chain actually resolves a
  // TypeError: natives have no scope, and the Eval/Execute entry
  // resolution must survive into them (44.g verification).
  if (AScope <> nil) and AScope.TryGet('TypeError', V) and V.IsObject then
  begin
    GErrorCtorVal := V;
    GErrorCtorSet := True;
  end;
end;

procedure PopErrorCtor(const APrevVal: TGpJsValue;
  const APrevSet: Boolean);
begin
  GErrorCtorVal := APrevVal;
  GErrorCtorSet := APrevSet;
end;

// Strict context stack: pushed at program/function entry from the
// AST node's recorded effective strictness (parser directive
// prologues; class bodies are strict).
procedure PushStrictMode(const AValue: Boolean; out APrev: Boolean);
begin
  APrev := GStrictMode;
  GStrictMode := AValue;
end;

procedure PopStrictMode(const APrev: Boolean);
begin
  GStrictMode := APrev;
end;

class function TGpJsEvaluator.CurrentStrictMode: Boolean;
begin
  Result := GStrictMode;
end;

class function TGpJsEvaluator.CurrentEvalEnv: IGpJsEnvironment;
begin
  Result := GDirectEvalEnv;
end;

// Cooperative execution deadline (host-armed on the current heap
// via SetExecutionDeadline): checked at EvalNode/ExecStmt entries
// and in EvalToCompletion. Expiry is sticky and unwinds as an
// infrastructure failure (False), never as a JS Throw completion,
// so JS catch/finally handlers cannot swallow it and loop on.
// Generator/async body threads push the same heap as current, so
// they observe the same deadline. Native/parser spins that never
// re-enter the evaluator are not covered (staged).
function ExecutionDeadlineExpired: Boolean;
var
  H: TGpJsGCHeap;
begin
  H := GpJsCurrentGCHeap;
  Result := (H <> nil) and H.ExecutionExpired;
end;

procedure PushErrorCtorFromEnv(const Env: IGpJsEnvironment;
  out APrevVal: TGpJsValue; out APrevSet: Boolean);
begin
  if Env <> nil then
    PushErrorCtorFromScope(Env.Scope, APrevVal, APrevSet)
  else
  begin
    APrevVal := GErrorCtorVal;
    APrevSet := GErrorCtorSet;
  end;
end;

function EvalNode(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Value: TGpJsValue; const AAllowCollection: Boolean = False): Boolean; forward;
function CallWithCollection(const Func: TGpJsFunction;
  const AThis, ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue; const AAllowCollection: Boolean): Boolean; forward;
function RunInstanceElements(const Func: TGpJsFunction;
  const AThisObj: IGpJsObject): Boolean; forward;

// 65.m: private-name access. The runtime PrivateName identity is
// carried in the class's private-environment scope layer under a
// '#name' binding key (ordinary identifiers cannot contain '#').
function IsPrivateMember(const Target: TGpJsNode): Boolean; inline;
begin
  Result := (Target.Kind = gpJsNodeMember) and (Length(Target.Children) > 1) and
    (Target.Children[1].Kind = gpJsNodePrivateName);
end;

function PrivateGetValue(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; out AValue: TGpJsValue): Boolean; forward;
function PrivateSetValue(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; const AValue: TGpJsValue): Boolean; forward;
function PrivateHasBrand(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; out AHas: Boolean): Boolean; forward;
function BindPattern(const Target: TGpJsNode; const ASrc: TGpJsValue;
  const Env: IGpJsEnvironment; const AIsAssign: Boolean;
  const AIsConst: Boolean = False): Boolean; forward;
// Propagate permission only after pinning values the caller will use again.
function ExecStmt(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Completion: TGpJsCompletion; const AVarEnv: IGpJsEnvironment = nil;
  const AAllowCollection: Boolean = False): Boolean; forward;

type
  TJsTemporaryRoot = record
  private
    FHeap: TGpJsGCHeap;
    FObject: IGpJsGCObject;
  public
    class operator Finalize(var ARoot: TJsTemporaryRoot);
    procedure Pin(const AHeap: TGpJsGCHeap; const AValue: TGpJsValue);
  end;

  PJsStackFrame = ^TJsStackFrame;
  TJsStackFrame = record
    Func: TGpJsFunction;
    Caller: PJsStackFrame;
  end;

threadvar
  GStackFrame: PJsStackFrame;

class operator TJsTemporaryRoot.Finalize(var ARoot: TJsTemporaryRoot);
begin
  if ARoot.FObject <> nil then
    ARoot.FHeap.RemoveRoot(ARoot.FObject);
end;

procedure TJsTemporaryRoot.Pin(const AHeap: TGpJsGCHeap; const AValue: TGpJsValue);
begin
  var Target: IGpJsGCObject;
  if (AHeap <> nil) and AValue.IsObject then
    Supports(AValue.ObjectValue, IGpJsGCObject, Target);
  if Target = FObject then
    Exit;
  if FObject <> nil then
    FHeap.RemoveRoot(FObject);
  FObject := Target;
  if FObject <> nil then
  begin
    FHeap := AHeap;
    FHeap.AddRoot(FObject);
  end;
end;

function GpJsCaptureStack: string;
begin
  Result := '';
  var Frame := GStackFrame;
  while Frame <> nil do
  begin
    var Name := Frame.Func.Name;
    if Name = '' then
      Name := '<anonymous>';
    Result := Result + 'at ' + Name + #10;
    Frame := Frame.Caller;
  end;
  Result := Result + 'at <script>';
end;

function ExecFunctionBody(const Func: TGpJsFunction; const Env: IGpJsEnvironment;
  out Completion: TGpJsCompletion; const AAllowCollection: Boolean = False): Boolean;
begin
  var Frame: TJsStackFrame;
  Frame.Func := Func;
  Frame.Caller := GStackFrame;
  GStackFrame := @Frame;
  try
    Result := ExecStmt(Func.Body, Env, Completion, nil, AAllowCollection);
  finally
    GStackFrame := Frame.Caller;
  end;
end;

function MakeEvalError(const Message: string; const Node: TGpJsNode): TGpJsError; inline;
begin
  Result := TGpJsError.Create(gpJsErrorUnsupported, Message, Node.Start, Node.EndPos, Node.Line, Node.Column);
end;

function TypeOfValue(const Value: TGpJsValue): string;
var
  Func: TGpJsFunction;
begin
  case Value.Kind of
    gpJsValueUndefined: Result := 'undefined';
    gpJsValueNull: Result := 'object';
    gpJsValueBoolean: Result := 'boolean';
    gpJsValueNumber: Result := 'number';
    gpJsValueString: Result := 'string';
    gpJsValueBigInt: Result := 'bigint';
    gpJsValueSymbol: Result := 'symbol';
    gpJsValueObject:
      // 44.e: callable objects (functions/classes/natives) are 'function'.
      if GpJsTryFunction(Value, Func) then
        Result := 'function'
      else
        Result := 'object';
  else
    Result := 'undefined';
  end;
end;

function ToInt32(const Value: Double): Integer;
var
  X, Two32, Two31: Double;
begin
  if IsNan(Value) or IsInfinite(Value) or (Value = 0) then
    Exit(0);
  Two32 := 4294967296.0;
  Two31 := 2147483648.0;
  X := Trunc(Value);
  X := X - Two32 * Floor(X / Two32);
  if X >= Two31 then
    X := X - Two32;
  Result := Integer(Trunc(X));
end;

function ToUint32(const Value: Double): Cardinal;
var
  X, Two32: Double;
begin
  if IsNan(Value) or IsInfinite(Value) or (Value = 0) then
    Exit(0);
  Two32 := 4294967296.0;
  X := Trunc(Value);
  X := X - Two32 * Floor(X / Two32);
  Result := Cardinal(Trunc(X));
end;

function IsNegativeDouble(const V: Double): Boolean;
var
  Bits: Int64;
begin
  Move(V, Bits, SizeOf(Bits));
  Result := Bits < 0;
end;

function JsDiv(const A, B: Double): Double;
begin
  if IsNan(A) or IsNan(B) then
    Exit(Double.NaN);
  if B = 0 then
  begin
    if A = 0 then
      Exit(Double.NaN);
    // Sign follows both operands: 1 / -0 is -Infinity, -1 / -0 is +Infinity.
    if IsNegativeDouble(A) xor IsNegativeDouble(B) then
      Exit(Double.NegativeInfinity);
    Exit(Double.PositiveInfinity);
  end;
  Result := A / B;
end;

function JsMod(const A, B: Double): Double;
begin
  if IsNan(A) or IsNan(B) or IsInfinite(A) or (B = 0) then
    Exit(Double.NaN);
  if IsInfinite(B) then
    Exit(A);
  Result := A - B * Trunc(A / B);
end;

function JsNumberPow(const A, B: Double): Double;
begin
  if IsNan(B) then
    Exit(Double.NaN);
  if B = 0 then
    Exit(1);
  if IsNan(A) then
    Exit(Double.NaN);
  if IsInfinite(B) then
  begin
    if Abs(A) = 1 then
      Exit(Double.NaN);
    if ((B > 0) and (Abs(A) > 1)) or ((B < 0) and (Abs(A) < 1)) then
      Exit(Double.PositiveInfinity);
    Exit(0);
  end;
  var OddExponent := (Abs(B) < 9007199254740992.0) and
    (B = Trunc(B)) and Odd(Trunc(B));
  var Bits: Int64;
  Move(A, Bits, SizeOf(Bits));
  var NegativeResult := (Bits < 0) and OddExponent;
  if IsInfinite(A) or (A = 0) then
  begin
    if IsInfinite(A) = (B > 0) then
      Result := Double.PositiveInfinity
    else
      Result := 0;
    if NegativeResult then
      Result := -Result;
    Exit;
  end;
  if (A < 0) and (Abs(B) < 9007199254740992.0) and (B <> Trunc(B)) then
    Exit(Double.NaN);
  try
    Result := Power(Abs(A), B);
  except
    on E: EOverflow do
      Result := Double.PositiveInfinity;
    on E: EUnderflow do
      Result := 0;
    else
      Result := Double.NaN;
  end;
  if NegativeResult then
    Result := -Result;
end;

function StrictEqual(const A, B: TGpJsValue): Boolean;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    gpJsValueUndefined, gpJsValueNull:
      Result := True;
    gpJsValueBoolean:
      Result := A.BooleanValue = B.BooleanValue;
    gpJsValueNumber:
      Result := (not IsNan(A.Number)) and (not IsNan(B.Number)) and (A.Number = B.Number);
    gpJsValueString:
      Result := A.StringValue = B.StringValue;
    gpJsValueBigInt:
      Result := GpJsBigIntCompare(A, B) = 0;
    gpJsValueSymbol:
      Result := A.SymbolId = B.SymbolId;
    gpJsValueObject:
      Result := A.ObjectValue = B.ObjectValue;
  else
    Result := False;
  end;
end;

// 44.e Abstract Equality (==): False return = a conversion threw.
// Spec order: same-type, null/undefined, Number/String, BigInt/String,
// Boolean-to-Number restart, Object-vs-primitive via ToPrimitive
// (default hint), BigInt/Number mathematical equality.
function LooseEqual(const A, B: TGpJsValue; var AResult: Boolean): Boolean;
var
  Big, Other, OtherBig, Prim: TGpJsValue;
begin
  AResult := False;
  Result := True;
  if StrictEqual(A, B) then
  begin
    AResult := True;
    Exit;
  end;
  if A.IsNullish and B.IsNullish then
  begin
    AResult := True; // null == undefined (both directions)
    Exit;
  end;
  if A.IsNullish or B.IsNullish then
    Exit; // nullish equals only nullish (handled above)
  if (A.Kind = gpJsValueNumber) and (B.Kind = gpJsValueString) then
  begin
    AResult := StrictEqual(A, TGpJsValue.MakeNumber(B.ToNumber));
    Exit;
  end;
  if (A.Kind = gpJsValueString) and (B.Kind = gpJsValueNumber) then
  begin
    AResult := StrictEqual(TGpJsValue.MakeNumber(A.ToNumber), B);
    Exit;
  end;
  if A.IsBigInt and B.IsString then
  begin
    if TGpJsValue.TryMakeBigInt(B.StringValue, OtherBig) then
      AResult := GpJsBigIntCompare(A, OtherBig) = 0;
    Exit;
  end;
  if A.IsString and B.IsBigInt then
  begin
    if TGpJsValue.TryMakeBigInt(A.StringValue, OtherBig) then
      AResult := GpJsBigIntCompare(OtherBig, B) = 0;
    Exit;
  end;
  if A.Kind = gpJsValueBoolean then
    Exit(LooseEqual(TGpJsValue.MakeNumber(A.ToNumber), B, AResult));
  if B.Kind = gpJsValueBoolean then
    Exit(LooseEqual(A, TGpJsValue.MakeNumber(B.ToNumber), AResult));
  if B.IsObject and
    (A.IsNumber or A.IsString or A.IsSymbol or A.IsBigInt) then
  begin
    if not JsToPrimitive(B, gpJsHintDefault, Prim) then
      Exit(False);
    Exit(LooseEqual(A, Prim, AResult));
  end;
  if A.IsObject and
    (B.IsNumber or B.IsString or B.IsSymbol or B.IsBigInt) then
  begin
    if not JsToPrimitive(A, gpJsHintDefault, Prim) then
      Exit(False);
    Exit(LooseEqual(Prim, B, AResult));
  end;
  if A.IsBigInt or B.IsBigInt then
  begin
    if A.IsBigInt then
    begin
      Big := A;
      Other := B;
    end
    else
    begin
      Big := B;
      Other := A;
    end;
    if Other.IsBigInt then
    begin
      AResult := GpJsBigIntCompare(Big, Other) = 0;
      Exit;
    end;
    if Other.IsNumber then
    begin
      if IsNan(Other.Number) or IsInfinite(Other.Number) or
        (Other.Number <> Trunc(Other.Number)) then
        Exit;
      if not GpJsBigIntFromNumberTrunc(Other.Number, OtherBig) then
        Exit;
      AResult := GpJsBigIntCompare(Big, OtherBig) = 0;
      Exit;
    end;
    Exit; // unreachable for reached pairings; spec default false
  end;
  // Remaining pairings (Symbol vs primitive, Object vs Object with a
  // non-primitive other already excluded) are unequal.
end;

// Less/Equal/Greater of a BigInt against a Number, exactly (the
// Double is decomposed, fractions compare via floor). False when
// the comparison is undefined (NaN) or unrepresentable.
function BigVsNumber(const Big: TGpJsValue; const Num: Double;
  out Less, Equal, Greater: Boolean): Boolean;
var
  OtherBig, FloorBig: TGpJsValue;
  Integral: Boolean;
  Cmp: Integer;
begin
  Less := False;
  Equal := False;
  Greater := False;
  Result := True;
  if IsNan(Num) then
    Exit(False);
  if IsInfinite(Num) then
  begin
    if Num > 0 then
      Less := True
    else
      Greater := True;
    Exit;
  end;
  if not GpJsBigIntFromNumberTrunc(Num, OtherBig) then
    Exit(False);
  Integral := Num = Trunc(Num);
  if (not Integral) and (Num < 0) then
  begin
    // floor(Num) = trunc(Num) - 1 for negative fractions.
    if not GpJsBigIntSub(OtherBig, TGpJsValue.MakeBigInt64(1), FloorBig) then
      Exit(False);
    OtherBig := FloorBig;
  end;
  Cmp := GpJsBigIntCompare(Big, OtherBig);
  Less := (Cmp < 0) or ((Cmp = 0) and (not Integral));
  Equal := Integral and (Cmp = 0);
  Greater := Cmp > 0;
end;

// 44.e Abstract Relational Comparison. Conversion order is
// operator-dependent: '<' and '>=' convert the left operand's
// primitive first, '>' and '<=' the right's (they are evaluated as
// the swapped less-than). Two string primitives compare by UTF-16
// code units (Delphi string order); a BigInt/String pairing uses
// StringToBigInt (failure makes every relational false); otherwise
// ToNumeric on both primitives, compared BigInt-exactly or as
// Numbers (NaN makes every relational false). False = threw.
function Compare(const A, B: TGpJsValue; const Op: string; var ResultValue: Boolean): Boolean;
var
  PrimL, PrimR, NumL, NumR, Big, OtherBig: TGpJsValue;
  BigIsLeft, Less, Equal, Greater, SwapTmp: Boolean;
  Cmp: Integer;
  Num: Double;
begin
  ResultValue := False;
  if (Op = '>') or (Op = '<=') then
  begin
    if not JsToPrimitive(B, gpJsHintNumber, PrimR) then
      Exit(False);
    if not JsToPrimitive(A, gpJsHintNumber, PrimL) then
      Exit(False);
  end
  else
  begin
    if not JsToPrimitive(A, gpJsHintNumber, PrimL) then
      Exit(False);
    if not JsToPrimitive(B, gpJsHintNumber, PrimR) then
      Exit(False);
  end;
  if PrimL.IsString and PrimR.IsString then
  begin
    if Op = '<' then
      ResultValue := PrimL.StringValue < PrimR.StringValue
    else if Op = '<=' then
      ResultValue := PrimL.StringValue <= PrimR.StringValue
    else if Op = '>' then
      ResultValue := PrimL.StringValue > PrimR.StringValue
    else
      ResultValue := PrimL.StringValue >= PrimR.StringValue;
    Exit(True);
  end;
  if PrimL.IsBigInt or PrimR.IsBigInt then
  begin
    if PrimL.IsBigInt then
    begin
      Big := PrimL;
      BigIsLeft := True;
      if PrimR.IsString then
      begin
        if not TGpJsValue.TryMakeBigInt(PrimR.StringValue, OtherBig) then
          Exit(True); // unparseable string: every relational is false
        Cmp := GpJsBigIntCompare(Big, OtherBig);
        Less := Cmp < 0;
        Equal := Cmp = 0;
        Greater := Cmp > 0;
      end
      else if PrimR.IsBigInt then
      begin
        Cmp := GpJsBigIntCompare(Big, PrimR);
        Less := Cmp < 0;
        Equal := Cmp = 0;
        Greater := Cmp > 0;
      end
      else
      begin
        if not JsToNumeric(PrimR, NumR) then
          Exit(False);
        Num := NumR.Number; // a BigInt here was handled above
        if IsNan(Num) then
          Exit(True); // NaN: every relational is false
        if not BigVsNumber(Big, Num, Less, Equal, Greater) then
          Exit(True);
      end;
    end
    else
    begin
      Big := PrimR;
      BigIsLeft := False;
      if PrimL.IsString then
      begin
        if not TGpJsValue.TryMakeBigInt(PrimL.StringValue, OtherBig) then
          Exit(True);
        Cmp := GpJsBigIntCompare(Big, OtherBig);
        Less := Cmp < 0;
        Equal := Cmp = 0;
        Greater := Cmp > 0;
      end
      else
      begin
        if not JsToNumeric(PrimL, NumL) then
          Exit(False);
        Num := NumL.Number;
        if IsNan(Num) then
          Exit(True);
        if not BigVsNumber(Big, Num, Less, Equal, Greater) then
          Exit(True);
      end;
    end;
    if not BigIsLeft then
    begin
      // Outcomes above are Big-vs-Other; left is Other, right is Big.
      SwapTmp := Less;
      Less := Greater;
      Greater := SwapTmp;
    end;
    if Op = '<' then
      ResultValue := Less
    else if Op = '<=' then
      ResultValue := Less or Equal
    else if Op = '>' then
      ResultValue := Greater
    else
      ResultValue := Greater or Equal;
    Exit(True);
  end;
  if not JsToNumeric(PrimL, NumL) then
    Exit(False);
  if not JsToNumeric(PrimR, NumR) then
    Exit(False);
  if IsNan(NumL.Number) or IsNan(NumR.Number) then
  begin
    ResultValue := False;
    Exit(True);
  end;
  if Op = '<' then
    ResultValue := NumL.Number < NumR.Number
  else if Op = '<=' then
    ResultValue := NumL.Number <= NumR.Number
  else if Op = '>' then
    ResultValue := NumL.Number > NumR.Number
  else
    ResultValue := NumL.Number >= NumR.Number;
  Result := True;
end;

// Interface-based type tests (Delphi `is` rejects interface right
// operands, so Supports does check+acquire in one QI).
function TryAsJsObject(const AValue: TGpJsValue; out AObj: IGpJsObject): Boolean;
begin
  Result := AValue.IsObject and Supports(AValue.ObjectValue, IGpJsObject, AObj);
end;

function TryAsJsFunction(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
begin
  Result := GpJsTryFunction(AValue, AFunc);
end;

// 44.g: set the pending throw to a TypeError (created through the
// pushed realm TypeError constructor when available, else the
// staged string form) and return False for direct Exit(...) use.
function FailTypeError(const AMsg: string): Boolean;
var
  F: TGpJsFunction;
  Res: TGpJsValue;
begin
  GPendingThrow := TGpJsValue.MakeString(AMsg);
  GPendingThrowSet := True;
  if GErrorCtorSet and TryAsJsFunction(GErrorCtorVal, F) then
  begin
    if TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
      Res.IsObject then
    begin
      GPendingThrow := Res;
      GPendingThrowSet := True;
    end;
  end;
  Result := False;
end;

function EnsurePendingTypeError(const AMsg: string): Boolean;
begin
  if GPendingThrowSet then
    Exit(False);
  Result := FailTypeError(AMsg);
end;

function GpJsTypeError(const AMsg: string): Boolean;
begin
  Result := EnsurePendingTypeError(AMsg);
end;

function InstanceOf(const AValue, ACtor: TGpJsValue;
  out AResult: TGpJsValue): Boolean; forward;

function GpJsOrdinaryHasInstance(const ACtor, AValue: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
var
  Func: TGpJsFunction;
  Proto, Node: IGpJsObject;
  Bound, ProtoValue: TGpJsValue;
  Depth: Integer;
begin
  AResult := TGpJsValue.MakeBoolean(False);
  if not TryAsJsFunction(ACtor, Func) then
    Exit(True);
  Bound := Func.BoundTarget;
  if not Bound.IsUndefined then
    Exit(InstanceOf(AValue, Bound, AResult));
  if not TryAsJsObject(AValue, Node) then
    Exit(True);
  if not Func.TryGet('prototype', ProtoValue) and GpJsHasPendingThrow then
    Exit(False);
  if not TryAsJsObject(ProtoValue, Proto) then
    Exit(FailTypeError('Function has a non-object prototype'));
  Depth := 0;
  while Node <> nil do
  begin
    Node := Node.Prototype;
    if GpJsHasPendingThrow then
      Exit(False);
    if Node = Proto then
    begin
      AResult := TGpJsValue.MakeBoolean(True);
      Break;
    end;
    Inc(Depth);
    if Depth > 4096 then
      Exit(FailTypeError('Prototype chain exceeds the engine limit'));
  end;
  Result := True;
end;

function InstanceOf(const AValue, ACtor: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
  Func: TGpJsFunction;
  Method, Ret: TGpJsValue;
begin
  if not TryAsJsObject(ACtor, Obj) then
    Exit(FailTypeError('Right-hand side of instanceof is not an object'));
  if Obj.TryGetByKey(GpJsWellKnownSymbol('hasInstance'), Method) and
    not Method.IsNullish then
  begin
    if not TryAsJsFunction(Method, Func) then
      Exit(FailTypeError('Symbol.hasInstance is not callable'));
    if not TGpJsEvaluator.CallFunction(Func, ACtor, [AValue], Ret) then
      Exit(False);
    AResult := TGpJsValue.MakeBoolean(Ret.ToBoolean);
    Exit(True);
  end;
  if GpJsHasPendingThrow then
    Exit(False);
  if not TryAsJsFunction(ACtor, Func) then
    Exit(FailTypeError('Right-hand side of instanceof is not callable'));
  Result := GpJsOrdinaryHasInstance(ACtor, AValue, AResult);
end;

class function TGpJsEvaluator.EvalAllowsNewTarget: Boolean;
begin
  Result := (GDirectEvalEnv <> nil) and GDirectEvalEnv.Has('new.target');
end;

// ReferenceError twin of FailTypeError: resolve the realm
// ReferenceError constructor through the environment scope chain.
function FailReferenceError(const Env: IGpJsEnvironment;
  const AMsg: string): Boolean;
var
  F: TGpJsFunction;
  Res, CtorVal: TGpJsValue;
begin
  GPendingThrow := TGpJsValue.MakeString(AMsg);
  GPendingThrowSet := True;
  if (Env <> nil) and (Env.Scope <> nil) and
    Env.Scope.TryGet('ReferenceError', CtorVal) and
    TryAsJsFunction(CtorVal, F) then
  begin
    if TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
      Res.IsObject then
    begin
      GPendingThrow := Res;
      GPendingThrowSet := True;
    end;
  end;
  Result := False;
end;

// SyntaxError twin of FailReferenceError (65.b: restricted-global
// lexical collision at script instantiation).
function FailSyntaxError(const Env: IGpJsEnvironment;
  const AMsg: string): Boolean;
var
  F: TGpJsFunction;
  Res, CtorVal: TGpJsValue;
begin
  GPendingThrow := TGpJsValue.MakeString(AMsg);
  GPendingThrowSet := True;
  if (Env <> nil) and (Env.Scope <> nil) and
    Env.Scope.TryGet('SyntaxError', CtorVal) and
    TryAsJsFunction(CtorVal, F) then
  begin
    if TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
      Res.IsObject then
    begin
      GPendingThrow := Res;
      GPendingThrowSet := True;
    end;
  end;
  Result := False;
end;

// The realm global object, when this scope chain names one.
function GlobalObjectOf(const Env: IGpJsEnvironment;
  out AObj: IGpJsObject): Boolean;
var
  V: TGpJsValue;
begin
  AObj := nil;
  Result := (Env <> nil) and (Env.Scope <> nil) and
    Env.Scope.TryGet('globalThis', V) and TryAsJsObject(V, AObj);
end;

// Whether Env is the program-level environment (the global scope
// itself or its direct child): only there do var/function
// declarations also create properties of the global object.
function IsGlobalProgramEnv(const Env: IGpJsEnvironment): Boolean;
var
  S: IGpJsScope;
  V: TGpJsValue;
begin
  Result := False;
  if (Env = nil) or (Env.Scope = nil) then
    Exit;
  S := Env.Scope;
  if S.TryGetLocal('#import.meta', V) then
    Exit(False);
  Result := S.TryGetLocal('globalThis', V) or
    ((S.Parent <> nil) and S.Parent.TryGetLocal('globalThis', V));
end;

// Create-or-update the global-object property for a program-level
// var binding (writable enumerable, non-configurable). Function
// declarations use their own attributes at the call site.
procedure SyncGlobalVar(const Env: IGpJsEnvironment; const AName: string;
  const AValue: TGpJsValue);
var
  GO: IGpJsObject;
begin
  if (not IsGlobalProgramEnv(Env)) or (not GlobalObjectOf(Env, GO)) then
    Exit;
  // 65.k: an existing global-object property keeps its value and
  // attributes (a bare `var x;` re-declaration is a no-op); only a
  // fresh binding creates the non-configurable data property.
  if not GO.HasOwn(AName) then
    GO.DefineOwnProperty(AName, AValue, True, True, False);
  // Mark the scope binding as the mirror of the global-object property
  // so AssignIdentifier re-syncs the property on assignment (48).
  if Env.Scope <> nil then
    Env.Scope.MarkGlobalVar(AName);
end;

// 48: a program-level `var`/function binding is mirrored as a
// global-object own property (SyncGlobalVar); identifier assignment
// updates only the scope binding. Re-mirror the property for marked
// bindings so the two stores cannot diverge: a stale mirror would
// pin superseded objects through the global-object GC root and make
// globalThis reads observe pre-assignment values.
procedure SyncGlobalVarMirror(const Env: IGpJsEnvironment; const AName: string;
  const AValue: TGpJsValue);
var
  S: IGpJsScope;
  GO: IGpJsObject;
  Prop: TGpJsProperty;
  Dummy: TGpJsValue;
begin
  if (Env = nil) or (Env.Scope = nil) then
    Exit;
  S := Env.Scope;
  while S <> nil do
  begin
    if S.TryGetLocal(AName, Dummy) then
    begin
      // First local binding: the one Scope.Assign just updated.
      if S.IsGlobalVarMarked(AName) and GlobalObjectOf(Env, GO) and
        GO.TryGetOwn(AName, Prop) and (not Prop.IsAccessor) and
        Prop.Writable then
        GO.SetByKey(TGpJsValue.MakeString(AName), AValue);
      Exit;
    end;
    S := S.Parent;
  end;
end;

function BindingIsUninitialized(const Env: IGpJsEnvironment; const AName: string): Boolean;
begin
  Result := False;
  var Scope := Env.Scope;
  var Value: TGpJsValue;
  while Scope <> nil do
  begin
    if Scope.TryGetLocal(AName, Value) then
      Exit(Scope.LocalIsUninitialized(AName));
    Scope := Scope.Parent;
  end;
end;

// Resolve a with-binding before GetValue/PutValue. A declarative binding
// stops the search; a throwing proxy trap or unscopables getter stops it too.
function ResolveWithBinding(const Env: IGpJsEnvironment; const AName: string;
  out AObject: IGpJsObject): Boolean;
begin
  AObject := nil;
  if Env = nil then
    Exit(True);
  var Scope := Env.Scope;
  if (Scope = nil) or not Scope.HasObjectEnvironment then
    Exit(True);
  var Key := TGpJsValue.MakeString(AName);
  var Candidate, Unscopables: IGpJsObject;
  var Slot: TGpJsValue;
  while (Scope <> nil) and Scope.HasObjectEnvironment do
  begin
    if Scope.TryGetLocal(AName, Slot) then
      Break;
    if TryAsJsObject(Scope.BindingObject, Candidate) then
    begin
      var Found := Candidate.HasByKey(Key);
      if GpJsHasPendingThrow then
        Exit(False);
      if Found then
      begin
        if Candidate.TryGetByKey(GpJsWellKnownSymbol('unscopables'), Slot) and
          TryAsJsObject(Slot, Unscopables) and Unscopables.TryGetByKey(Key, Slot) then
          Found := not Slot.ToBoolean;
        if GpJsHasPendingThrow then
          Exit(False);
        if Found then
        begin
          AObject := Candidate;
          Break;
        end;
      end;
    end;
    Scope := Scope.Parent;
  end;
  Result := True;
end;

function ReadIdentifier(const Env: IGpJsEnvironment; const AName: string;
  out AValue: TGpJsValue; out AObject: IGpJsObject;
  const AAllowMissing: Boolean = False): Boolean; overload;
var
  GO: IGpJsObject;
begin
  AValue := TGpJsValue.MakeUndefined;
  if not ResolveWithBinding(Env, AName, AObject) then
    Exit(False);
  if AObject <> nil then
  begin
    var Key := TGpJsValue.MakeString(AName);
    var Found := AObject.HasByKey(Key);
    if GpJsHasPendingThrow then
      Exit(False);
    if not Found then
      Exit(not GStrictMode or FailReferenceError(Env, AName + ' is not defined'));
    AObject.TryGetByKey(Key, AValue);
    Exit(not GpJsHasPendingThrow);
  end;
  if (Env <> nil) and Env.TryGet(AName, AValue) then
  begin
    if AValue.IsUndefined and BindingIsUninitialized(Env, AName) then
      Exit(FailReferenceError(Env, 'Cannot access ' + AName + ' before initialization'));
    Exit(True);
  end;
  if AName = 'undefined' then
    Exit(True);
  if GlobalObjectOf(Env, GO) and GO.TryGetOwnValue(AName, AValue) then
    Exit(True);
  if AAllowMissing then
    Exit(not GpJsHasPendingThrow);
  Result := FailReferenceError(Env, AName + ' is not defined');
end;

function ReadIdentifier(const Env: IGpJsEnvironment; const AName: string;
  out AValue: TGpJsValue): Boolean; overload;
begin
  var BindingObject: IGpJsObject;
  Result := ReadIdentifier(Env, AName, AValue, BindingObject);
end;

function BindingIsConst(const Env: IGpJsEnvironment;
  const AName: string; out ASloppySilent: Boolean): Boolean;
var
  S: IGpJsScope;
  V: TGpJsValue;
begin
  ASloppySilent := False;
  S := nil;
  if Env <> nil then
    S := Env.Scope;
  while S <> nil do
  begin
    if S.TryGetLocal(AName, V) then
    begin
      ASloppySilent := S.TryGetLocal('#function-name:' + AName, V);
      Exit(S.IsConst(AName));
    end;
    S := S.Parent;
  end;
  Result := False;
end;

// Const bindings installed in the global scope as mirrors of
// non-configurable global-object properties (undefined/NaN/
// Infinity) are global-object bindings, not lexical consts: a
// `var` initializer or assignment to them goes through the
// global-object record (sloppy writes silently fail).
function BindingIsGlobalConst(const Env: IGpJsEnvironment;
  const AName: string): Boolean;
var
  S: IGpJsScope;
  V: TGpJsValue;
begin
  Result := False;
  if Env = nil then
    Exit;
  S := Env.Scope;
  while S <> nil do
  begin
    if S.TryGetLocal(AName, V) then
      Exit(S.IsConst(AName) and S.TryGetLocal('globalThis', V));
    S := S.Parent;
  end;
end;

// Whether a binding exists in the scope chain before the global
// scope (the one locally holding `globalThis`): used so a no-init
// var declaration does not shadow a parameter/outer local, while
// still shadowing a global built-in at program level.
function BindingExistsBeforeGlobal(const Env: IGpJsEnvironment;
  const AName: string): Boolean;
var
  S: IGpJsScope;
  V: TGpJsValue;
begin
  S := nil;
  if Env <> nil then
    S := Env.Scope;
  while S <> nil do
  begin
    if S.TryGetLocal(AName, V) then
      Exit(True);
    if S.TryGetLocal('globalThis', V) then
      Exit(False);
    S := S.Parent;
  end;
  Result := False;
end;

// PutValue for identifier references: const bindings are TypeErrors;
// a scope miss falls to the global object record (existing own
// property is set there); a fully unresolvable name is a
// ReferenceError in strict code and creates a global binding in
// sloppy code (on the global object, or the root scope for
// realm-less environments).
function CheckSetResult(const AOk: Boolean; const AKey: TGpJsValue): Boolean; forward;

function AssignIdentifier(const Env: IGpJsEnvironment; const AName: string;
  const AValue: TGpJsValue; const AObject: IGpJsObject): Boolean; overload;
var
  GO: IGpJsObject;
  Prop: TGpJsProperty;
  RootScope: IGpJsScope;
begin
  Result := False;
  if Env = nil then
    Exit;
  if AObject <> nil then
  begin
    var Key := TGpJsValue.MakeString(AName);
    var Found := AObject.HasByKey(Key);
    if GpJsHasPendingThrow then
      Exit(False);
    if not Found and GStrictMode then
      Exit(FailReferenceError(Env, AName + ' is not defined'));
    Exit(CheckSetResult(AObject.SetByKey(Key, AValue), Key));
  end;
  if BindingIsUninitialized(Env, AName) then
    Exit(FailReferenceError(Env, 'Cannot access ' + AName + ' before initialization'));
  var SloppySilent: Boolean;
  if BindingIsConst(Env, AName, SloppySilent) and not BindingIsGlobalConst(Env, AName) then
    Exit((SloppySilent and not GStrictMode) or FailTypeError('Assignment to constant variable.'));
  if Env.Assign(AName, AValue) then
  begin
    SyncGlobalVarMirror(Env, AName, AValue);
    Exit(True);
  end;
  if GlobalObjectOf(Env, GO) then
  begin
    if GO.TryGetOwn(AName, Prop) then
    begin
      if (not Prop.IsAccessor) and (not Prop.Writable) then
      begin
        if GStrictMode then
          Exit(FailTypeError('Cannot assign to read only property ''' + AName + ''''));
        Exit(True); // sloppy: silently ignored
      end;
      GO.SetByKey(TGpJsValue.MakeString(AName), AValue);
      if GpJsHasPendingThrow then
        Exit(False);
      Exit(True);
    end;
    if GStrictMode then
      Exit(FailReferenceError(Env, AName + ' is not defined'));
    GO.SetByKey(TGpJsValue.MakeString(AName), AValue);
    if GpJsHasPendingThrow then
      Exit(False);
    Exit(True);
  end;
  if GStrictMode then
    Exit(FailReferenceError(Env, AName + ' is not defined'));
  RootScope := Env.Scope;
  while (RootScope <> nil) and (RootScope.Parent <> nil) do
    RootScope := RootScope.Parent;
  if RootScope <> nil then
    RootScope.Define(AName, AValue);
  Result := True;
end;

// 65.c: strict-mode [[Set]] failure. A failed SetByKey leaves a
// pending throw when a setter threw (preserved); otherwise strict
// code throws a TypeError and sloppy code silently ignores it.
// Returns False only when execution must stop (pending throw).
function CheckSetResult(const AOk: Boolean; const AKey: TGpJsValue): Boolean;
begin
  if AOk then
    Exit(True);
  if GpJsHasPendingThrow then
    Exit(False);
  if GStrictMode then
    Exit(FailTypeError('Cannot set property ''' + AKey.ToJsString + ''''));
  Result := True;
end;

function GpJsMakeTypeErrorValue(const AMsg: string;
  out AResult: TGpJsValue): Boolean;
begin
  FailTypeError(AMsg);
  Result := GpJsTakePendingThrow(AResult);
  if not Result then
    AResult := TGpJsValue.MakeString(AMsg);
end;

// 44.f completion: canonical typed-array element index for a
// property key (typed views only; other keys go through [[Get]]).
function TypedElementIndex(const AObj: IGpJsObject;
  const AKey: TGpJsValue; out AIndex: Int64): Boolean;
var
  Idx: Cardinal;
begin
  AIndex := 0;
  Result := (AObj.GetTypedArrayKind >= 0) and AKey.IsString and
    GpJsIsArrayIndex(AKey.StringValue, Idx);
  if Result then
    AIndex := Idx;
end;

// 44.f: resolve a global constructor's 'prototype' object through
// the scope chain (nil when absent — realm-less executions).
function ResolveCtorPrototype(const Env: IGpJsEnvironment;
  const AName: string): IGpJsObject;
var
  CtorVal, ProtoVal: TGpJsValue;
  CtorObj: IGpJsObject;
begin
  Result := nil;
  if (Env = nil) or (not Env.TryGet(AName, CtorVal)) then
    Exit;
  if not TryAsJsObject(CtorVal, CtorObj) then
    Exit;
  if CtorObj.TryGet('prototype', ProtoVal) then
    TryAsJsObject(ProtoVal, Result);
end;

function IntrinsicPrototype(const AScope: IGpJsScope; const AName: string): IGpJsObject;
var
  Value: TGpJsValue;
begin
  Result := nil;
  if (AScope <> nil) and AScope.TryGet('#intrinsic:' + AName, Value) then
    TryAsJsObject(Value, Result);
end;

function AssignIdentifier(const Env: IGpJsEnvironment; const AName: string;
  const AValue: TGpJsValue): Boolean; overload;
begin
  var BindingObject: IGpJsObject;
  Result := ResolveWithBinding(Env, AName, BindingObject) and
    AssignIdentifier(Env, AName, AValue, BindingObject);
end;

function CurrentRealmScope: IGpJsScope;
var
  Func: TGpJsFunction;
begin
  Result := nil;
  if GErrorCtorSet and TryAsJsFunction(GErrorCtorVal, Func) then
    Func.GetFunctionRealm(Result);
end;

function GpJsCurrentIntrinsicPrototype(const AName: string): IGpJsObject;
begin
  Result := IntrinsicPrototype(CurrentRealmScope, AName);
end;

function PrimitivePrototype(const Env: IGpJsEnvironment;
  const AValue: TGpJsValue): IGpJsObject;
var
  Name: string;
begin
  case AValue.Kind of
    gpJsValueString: Name := 'String';
    gpJsValueNumber: Name := 'Number';
    gpJsValueBoolean: Name := 'Boolean';
    gpJsValueBigInt: Name := 'BigInt';
    gpJsValueSymbol: Name := 'Symbol';
  else
    Exit(nil);
  end;
  Result := GpJsCurrentIntrinsicPrototype(Name);
  if Result = nil then
    Result := ResolveCtorPrototype(Env, Name);
end;

procedure CallIteratorReturn(const AIterObj: IGpJsObject;
  out AThrown: TGpJsValue; out AHasThrown: Boolean); forward;

function AsyncPromiseResolve(const Env: IGpJsEnvironment; const AValue: TGpJsValue;
  out APromise: TGpJsPromise): Boolean;
begin
  var Ctor, Actual: TGpJsValue;
  var RealmScope := CurrentRealmScope;
  if (RealmScope = nil) and (Env <> nil) then
    RealmScope := Env.Scope;
  if (RealmScope <> nil) and RealmScope.TryGet('#intrinsicCtor:Promise', Ctor) and
    GpJsTryPromise(AValue, APromise) then
  begin
    APromise.TryGet('constructor', Actual);
    if GpJsHasPendingThrow then
      Exit(False);
    if StrictEqual(Ctor, Actual) then
      Exit(True);
  end;
  Result := GpJsTryPromise(GpJsPromiseResolveValue(AValue,
    IntrinsicPrototype(RealmScope, 'Promise')), APromise);
end;

function AwaitAsyncValue(const Env: IGpJsEnvironment; var AValue: TGpJsValue): Boolean;
begin
  var Frame := GCurrentAsync;
  if Frame = nil then
    Exit(FailTypeError('No active async frame'));
  var Awaited: TGpJsPromise;
  if not AsyncPromiseResolve(Env, AValue, Awaited) then
    Exit(False);
  Awaited.AwaitValue(Frame);
  var Mode: Integer;
  Frame.AsyncSuspend(Mode, AValue);
  if Mode = 0 then
    Exit(True);
  if Mode = 2 then
    AValue := TGpJsValue.MakeString('Async frame abandoned');
  GpJsSetPendingThrow(AValue);
  Result := False;
end;

function GetAsyncIterator(const Env: IGpJsEnvironment; const ASource: TGpJsValue;
  out AIterator, ANext: TGpJsValue; out AFromSync: Boolean): Boolean;
begin
  var SourceObj: IGpJsObject;
  if not TryAsJsObject(ASource, SourceObj) then
    SourceObj := PrimitivePrototype(Env, ASource);
  if SourceObj = nil then
    Exit(FailTypeError('Value is not async iterable'));
  var Method: TGpJsValue;
  SourceObj.GetWithReceiver(GpJsWellKnownSymbol('asyncIterator'), ASource, Method);
  if GpJsHasPendingThrow then
    Exit(False);
  AFromSync := Method.IsNullish;
  if AFromSync then
    SourceObj.GetWithReceiver(GpJsWellKnownSymbol('iterator'), ASource, Method);
  if GpJsHasPendingThrow then
    Exit(False);
  var Func: TGpJsFunction;
  if not TryAsJsFunction(Method, Func) then
    Exit(FailTypeError('Value is not async iterable'));
  if not TGpJsEvaluator.CallValue(Method, ASource, nil, AIterator) then
    Exit(False);
  var IteratorObj: IGpJsObject;
  if not TryAsJsObject(AIterator, IteratorObj) then
    Exit(FailTypeError('Iterator is not an object'));
  IteratorObj.TryGet('next', ANext);
  Result := not GpJsHasPendingThrow;
end;

function MakeIteratorResult(const AValue: TGpJsValue; const ADone: Boolean): TGpJsValue;
begin
  var Obj: IGpJsObject := TGpJsObject.Create;
  Obj.TrySetPrototype(GpJsCurrentIntrinsicPrototype('Object'));
  Obj.DefineOwnProperty('value', AValue, True, True, True);
  Obj.DefineOwnProperty('done', TGpJsValue.MakeBoolean(ADone), True, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

function ReadIteratorResult(const AStep: TGpJsValue; const AReadDoneValue: Boolean;
  out ADone: Boolean; out AValue: TGpJsValue): Boolean;
begin
  var Obj: IGpJsObject;
  if not TryAsJsObject(AStep, Obj) then
    Exit(FailTypeError('Iterator result is not an object'));
  var Done: TGpJsValue;
  Obj.TryGet('done', Done);
  if GpJsHasPendingThrow then
    Exit(False);
  ADone := Done.ToBoolean;
  AValue := TGpJsValue.MakeUndefined;
  if not ADone or AReadDoneValue then
    Obj.TryGet('value', AValue);
  Result := not GpJsHasPendingThrow;
end;

function AsyncIteratorStep(const Env: IGpJsEnvironment; const AIterator, AMethod: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; const AFromSync, AReadDoneValue, ACloseOnRejection: Boolean;
  out ADone: Boolean; out AValue: TGpJsValue): Boolean;
begin
  var Step: TGpJsValue;
  var Called := TGpJsEvaluator.CallValue(AMethod, AIterator, AArgs, Step);
  if AFromSync then
  begin
    var Proto := GpJsCurrentIntrinsicPrototype('Promise');
    var Wrapped: TGpJsPromise;
    var Done: Boolean;
    var Value: TGpJsValue;
    var Read := Called and ReadIteratorResult(Step, True, Done, Value);
    if Read and
      AsyncPromiseResolve(Env, Value, Wrapped) then
    begin
      var Unwrap := TGpJsValue.MakeObject(TGpJsNativeFunction.Create('',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        begin
          AResult := MakeIteratorResult(AArgs[0], Done);
          Result := True;
        end));
      var OnRejected := TGpJsValue.MakeUndefined;
      if ACloseOnRejection and not Done then
        OnRejected := TGpJsValue.MakeObject(TGpJsNativeFunction.Create('',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          begin
            var Obj: IGpJsObject;
            TryAsJsObject(AIterator, Obj);
            var Ignored: TGpJsValue;
            var HasIgnored: Boolean;
            CallIteratorReturn(Obj, Ignored, HasIgnored);
            GpJsSetPendingThrow(AArgs[0]);
            AResult := TGpJsValue.MakeUndefined;
            Result := False;
          end));
      Step := TGpJsValue.MakeObject(Wrapped.ThenValue(Unwrap, OnRejected, Proto));
    end
    else
    begin
      var Reason: TGpJsValue;
      if not GpJsTakePendingThrow(Reason) then
        GpJsMakeTypeErrorValue('Synchronous iterator method failed', Reason);
      if Read and not Done and ACloseOnRejection then
      begin
        var Obj: IGpJsObject;
        TryAsJsObject(AIterator, Obj);
        var Ignored: TGpJsValue;
        var HasIgnored: Boolean;
        CallIteratorReturn(Obj, Ignored, HasIgnored);
      end;
      var Rejected := TGpJsPromise.CreateWithProto(Proto);
      Rejected.RejectValue(Reason);
      Step := TGpJsValue.MakeObject(Rejected);
    end;
  end
  else if not Called then
    Exit(False);
  Result := AwaitAsyncValue(Env, Step) and ReadIteratorResult(Step, AReadDoneValue, ADone, AValue);
end;

function CloseAsyncIterator(const Env: IGpJsEnvironment; const AIterator: TGpJsValue;
  const AFromSync: Boolean): Boolean;
begin
  var Obj: IGpJsObject;
  TryAsJsObject(AIterator, Obj);
  var Method: TGpJsValue;
  Obj.TryGet('return', Method);
  if GpJsHasPendingThrow then
    Exit(False);
  if Method.IsNullish then
    Exit(True);
  var Func: TGpJsFunction;
  if not TryAsJsFunction(Method, Func) then
    Exit(FailTypeError('Iterator return is not callable'));
  if AFromSync then
  begin
    var Done: Boolean;
    var Value: TGpJsValue;
    Exit(AsyncIteratorStep(Env, AIterator, Method, nil, True, True, False, Done, Value));
  end;
  var Step: TGpJsValue;
  Result := TGpJsEvaluator.CallValue(Method, AIterator, nil, Step) and AwaitAsyncValue(Env, Step) and
    (Step.IsObject or FailTypeError('Iterator return result is not an object'));
end;

function YieldFromAsyncIterator(const Env: IGpJsEnvironment; const ASource: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  var FromSync: Boolean;
  var Iterator, Next: TGpJsValue;
  if not GetAsyncIterator(Env, ASource, Iterator, Next, FromSync) then
    Exit(False);
  var Obj: IGpJsObject;
  TryAsJsObject(Iterator, Obj);
  var Received := TGpJsValue.MakeUndefined;
  var Mode := 0;
  repeat
    var Method := Next;
    if Mode = 1 then
      Obj.TryGet('throw', Method)
    else if Mode = 2 then
      Obj.TryGet('return', Method);
    if GpJsHasPendingThrow then
      Exit(False);
    if (Mode = 1) and Method.IsNullish then
    begin
      if not CloseAsyncIterator(Env, Iterator, FromSync) then
        Exit(False);
      Exit(FailTypeError('Iterator does not have a throw method'));
    end;
    if (Mode = 2) and Method.IsNullish then
    begin
      if not AwaitAsyncValue(Env, Received) then
        Exit(False);
      GReturnPending := True;
      GReturnValue := Received;
      Exit(False);
    end;
    var Func: TGpJsFunction;
    if not TryAsJsFunction(Method, Func) then
      Exit(FailTypeError('Iterator method is not callable'));
    var Done: Boolean;
    if not AsyncIteratorStep(Env, Iterator, Method, [Received], FromSync, True,
      Mode <> 2, Done, AResult) then
      Exit(False);
    if Done then
    begin
      if Mode <> 2 then
        Exit(True);
      GReturnPending := True;
      GReturnValue := AResult;
      Exit(False);
    end;
  until not GCurrentGenerator.Suspend(AResult, Received, Mode, False);
  Result := False;
end;

function SetPrimitiveProperty(const Env: IGpJsEnvironment;
  const ABase, AKey, AValue: TGpJsValue): Boolean;
var
  Proto: IGpJsObject;
  Index: Cardinal;
begin
  if ABase.IsString and AKey.IsString and
    ((AKey.StringValue = 'length') or (GpJsIsArrayIndex(AKey.StringValue, Index) and
      (Index < Cardinal(Length(ABase.StringValue))))) then
    Exit(False);
  Proto := PrimitivePrototype(Env, ABase);
  Result := (Proto <> nil) and Proto.SetWithReceiver(AKey, AValue, ABase);
end;

function GpJsNativeNewTarget: TGpJsValue;
begin
  Result := GNativeNewTarget;
end;

// ---- 44.e abstract operations ----
// Every operation returns False on a TypeError-style failure (a
// conversion method threw, returned an object where a primitive is
// required, is non-callable where GetMethod requires callable, or
// a Symbol reaches ToString/ToNumber/ToNumeric); callers propagate
// False as an evaluation failure, matching the staged error model.

function HintName(const AHInt: TGpJsPrimitiveHint): string;
begin
  case AHInt of
    gpJsHintNumber: Result := 'number';
    gpJsHintString: Result := 'string';
  else
    Result := 'default';
  end;
end;

function JsToPrimitive(const V: TGpJsValue; const AHInt: TGpJsPrimitiveHint;
  var AResult: TGpJsValue): Boolean;
var
  // Callers pass the same variable as input and out result, so the
  // input is copied before AResult is ever written.
  Input: TGpJsValue;
  Obj: IGpJsObject;
  Method: TGpJsValue;
  MethodFunc: TGpJsFunction;
  Res: TGpJsValue;
begin
  Input := V;
  Result := True;
  if not Input.IsObject then
  begin
    AResult := Input;
    Exit;
  end;
  AResult := Input;
  if not TryAsJsObject(Input, Obj) then
  begin
    // Object identity without the object API (foreign Pascal
    // IGpJsValueObject): no methods to call, same default as a
    // method-less ordinary object.
    AResult := TGpJsValue.MakeString('[object Object]');
    Exit;
  end;
  // @@toPrimitive (GetMethod): present undefined/null is skipped,
  // a callable is invoked with the hint string, anything else throws.
  if Obj.TryGetByKey(GpJsSymbolToPrimitive, Method) then
  begin
    if (not Method.IsUndefined) and (not Method.IsNull) then
    begin
      if not TryAsJsFunction(Method, MethodFunc) then
        Exit(FailTypeError('Symbol.toPrimitive is not callable'));
      if not TGpJsEvaluator.CallFunction(MethodFunc, Input,
        TArray<TGpJsValue>.Create(TGpJsValue.MakeString(HintName(AHInt))), Res) then
        Exit(False); // pending set by the call
      if Res.IsObject then
        Exit(FailTypeError('Cannot convert object to primitive value'));
      AResult := Res;
      Exit(True);
    end;
  end
  else if GpJsHasPendingThrow then
    Exit(False);
  Result := JsOrdinaryToPrimitive(Input, AHInt, AResult, Obj.HasOrdinaryPrototype);
end;

function JsOrdinaryToPrimitive(const V: TGpJsValue; const AHint: TGpJsPrimitiveHint;
  out AResult: TGpJsValue; const ADefaultToString: Boolean): Boolean;
begin
  var Obj: IGpJsObject;
  if not TryAsJsObject(V, Obj) then
    Exit(FailTypeError('Expected an object'));
  var Names: array[0..1] of string;
  if AHint = gpJsHintString then
  begin
    Names[0] := 'toString';
    Names[1] := 'valueOf';
  end
  else
  begin
    Names[0] := 'valueOf';
    Names[1] := 'toString';
  end;
  for var Name in Names do
  begin
    var Method: TGpJsValue;
    if Obj.TryGet(Name, Method) then
    begin
      var MethodFunc: TGpJsFunction;
      if TryAsJsFunction(Method, MethodFunc) then
      begin
        if not TGpJsEvaluator.CallFunction(MethodFunc, V, nil, AResult) then
          Exit(False);
        if not AResult.IsObject then
          Exit(True);
      end;
    end
    else if GpJsHasPendingThrow then
      Exit(False)
    else if ADefaultToString and (Name = 'toString') then
    begin
      AResult := TGpJsValue.MakeString('[object Object]');
      Exit(True);
    end;
  end;
  Exit(FailTypeError('Cannot convert object to primitive value'));
end;

function JsToString(const V: TGpJsValue; var AResult: string): Boolean;
var
  Input: TGpJsValue; // alias-safe copy (see JsToPrimitive)
  Prim: TGpJsValue;
begin
  Input := V;
  AResult := '';
  Result := True;
  if Input.IsString then
  begin
    AResult := Input.StringValue;
    Exit;
  end;
  if Input.IsSymbol then
    Exit(FailTypeError('Cannot convert a Symbol value to a string'));
  if Input.IsObject then
  begin
    if not JsToPrimitive(Input, gpJsHintString, Prim) then
      Exit(False);
    Exit(JsToString(Prim, AResult));
  end;
  // Number/Boolean/BigInt/null/undefined share the canonical forms.
  AResult := Input.ToJsString;
end;

function JsToNumber(const V: TGpJsValue; var AResult: Double): Boolean;
var
  Input: TGpJsValue;
  Prim: TGpJsValue;
begin
  Input := V;
  AResult := Double.NaN;
  Result := True;
  if Input.IsBigInt then
    Exit(FailTypeError('Cannot convert a BigInt value to a number'));
  if Input.IsSymbol then
    Exit(FailTypeError('Cannot convert a Symbol value to a number'));
  if Input.IsObject then
  begin
    if not JsToPrimitive(Input, gpJsHintNumber, Prim) then
      Exit(False);
    Exit(JsToNumber(Prim, AResult));
  end;
  AResult := Input.ToNumber;
end;

function JsToNumeric(const V: TGpJsValue; var AResult: TGpJsValue): Boolean;
var
  Input: TGpJsValue;
  Prim: TGpJsValue;
  Num: Double;
begin
  Input := V;
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if not JsToPrimitive(Input, gpJsHintNumber, Prim) then
    Exit(False);
  if Prim.IsBigInt then
  begin
    AResult := Prim;
    Exit;
  end;
  if Prim.IsSymbol then
    Exit(FailTypeError('Cannot convert a Symbol value to a number'));
  if not JsToNumber(Prim, Num) then
    Exit(False);
  AResult := TGpJsValue.MakeNumber(Num);
end;

function JsToPropertyKey(const V: TGpJsValue; var AResult: TGpJsValue): Boolean;
var
  Input: TGpJsValue;
  Prim: TGpJsValue;
  S: string;
begin
  Input := V;
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if not JsToPrimitive(Input, gpJsHintString, Prim) then
    Exit(False);
  if Prim.IsSymbol then
  begin
    AResult := Prim;
    Exit;
  end;
  if not JsToString(Prim, S) then
    Exit(False);
  AResult := TGpJsValue.MakeString(S);
end;

// 43.c: accessor invoker registered in Gp.Js.Objects at initialization.
type
  TGpJsAccessorInvokerImpl = class(TInterfacedObject, IGpJsAccessorInvoker)
  public
    function InvokeGetter(const AGetter: TGpJsValue; const AThis: TGpJsValue;
      out AResult: TGpJsValue): Boolean;
    function InvokeSetter(const ASetter: TGpJsValue; const AThis: TGpJsValue;
      const AValue: TGpJsValue): Boolean;
    function HasPendingThrow: Boolean;
    function ToNumber(const AValue: TGpJsValue; out ANumber: Double): Boolean;
    procedure RaiseRangeError(const AMessage: string);
  end;

function TGpJsAccessorInvokerImpl.HasPendingThrow: Boolean;
begin
  Result := GpJsHasPendingThrow;
end;

function TGpJsAccessorInvokerImpl.ToNumber(const AValue: TGpJsValue; out ANumber: Double): Boolean;
begin
  ANumber := 0;
  Result := JsToNumber(AValue, ANumber);
end;

procedure SetPendingRangeError(const AMessage: string);
var
  Scope: IGpJsScope;
  Ctor, ErrorValue: TGpJsValue;
begin
  Scope := CurrentRealmScope;
  if (Scope <> nil) and Scope.TryGet('RangeError', Ctor) and
    TGpJsEvaluator.CallValue(Ctor, TGpJsValue.MakeUndefined,
      [TGpJsValue.MakeString(AMessage)], ErrorValue) then
    GpJsSetPendingThrow(ErrorValue)
  else if not GpJsHasPendingThrow then
    GpJsSetPendingThrow(TGpJsValue.MakeString(AMessage));
end;

procedure TGpJsAccessorInvokerImpl.RaiseRangeError(const AMessage: string);
begin
  SetPendingRangeError(AMessage);
end;

function TGpJsAccessorInvokerImpl.InvokeGetter(const AGetter: TGpJsValue;
  const AThis: TGpJsValue; out AResult: TGpJsValue): Boolean;
var
  F: TGpJsFunction;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := TryAsJsFunction(AGetter, F) and
    TGpJsEvaluator.CallFunction(F, AThis, nil, AResult);
end;

function TGpJsAccessorInvokerImpl.InvokeSetter(const ASetter: TGpJsValue;
  const AThis: TGpJsValue; const AValue: TGpJsValue): Boolean;
var
  Dummy: TGpJsValue;
  F: TGpJsFunction;
begin
  Result := TryAsJsFunction(ASetter, F) and
    TGpJsEvaluator.CallFunction(F, AThis,
      TArray<TGpJsValue>.Create(AValue), Dummy);
end;

procedure ExtractParams(const Node: TGpJsNode; out ANames: TArray<string>;
  out ADefaults, APatterns: TArray<TGpJsAst>; out ARestIndex, AFuncLen: Integer);
var
  I: Integer;
  StillCounting: Boolean;
  ParamNode: TGpJsNode;
begin
  ANames := nil;
  ADefaults := nil;
  APatterns := nil;
  ARestIndex := -1;
  AFuncLen := 0;
  StillCounting := True;
  for I := 1 to High(Node.Children) do
  begin
    ParamNode := Node.Children[I];
    SetLength(ANames, Length(ANames) + 1);
    ANames[High(ANames)] := ParamNode.Text;
    SetLength(ADefaults, Length(ADefaults) + 1);
    SetLength(APatterns, Length(APatterns) + 1);
    if ParamNode.Text = '' then
      APatterns[High(APatterns)] := ParamNode.Children[0];
    if (ParamNode.Operator = 'default') and (Length(ParamNode.Children) > 0) then
      ADefaults[High(ADefaults)] := ParamNode.Children[High(ParamNode.Children)]
    else
      ADefaults[High(ADefaults)] := Default(TGpJsNode);
    if ParamNode.Operator = 'rest' then
    begin
      ARestIndex := I - 1;
      StillCounting := False;
    end
    else if ParamNode.Operator = 'default' then
      StillCounting := False
    else if StillCounting then
      Inc(AFuncLen);
  end;
end;

function OpHasFlag(const AOp, AFlag: string): Boolean;
begin
  // Flags are space-separated, except 'async-arrow' which also splits on '-'.
  Result := Pos(' ' + AFlag + ' ', ' ' + StringReplace(AOp, '-', ' ', [rfReplaceAll]) + ' ') > 0;
end;

// 43.b: build a TGpJsFunction from a function/arrow AST node.
// Children layout: [0] = body, [1..] = gpJsNodeParam nodes.
function MakeFunctionObject(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  const AScopeOverride: IGpJsScope = nil): TGpJsFunction;
var
  Names: TArray<string>;
  Defaults, Patterns: TArray<TGpJsAst>;
  RestIndex, FuncLen: Integer;
  CaptureScope: IGpJsScope;
  FuncName: string;
begin
  ExtractParams(Node, Names, Defaults, Patterns, RestIndex, FuncLen);
  if AScopeOverride <> nil then
    CaptureScope := AScopeOverride
  else
    CaptureScope := Env.Scope;
  // Named function expression: its name is bound (const-like) in an
  // intermediate scope visible only inside the body (for recursion).
  if (Node.Kind = gpJsNodeFunction) and (Node.Text <> '') and (AScopeOverride = nil) and
    (not OpHasFlag(Node.Operator, 'method')) and
    (Node.Operator <> 'get') and (Node.Operator <> 'set') then
  begin
    CaptureScope := TGpJsScope.Create(Env.Scope);
  end;
  FuncName := Node.Text;
  if FuncName = '' then
    FuncName := Node.StringValue;
  Result := TGpJsFunction.Create(FuncName, Names, Node.Children[0], CaptureScope);
  Result.ParamPatterns := Patterns;
  Result.SetParamInfo(Defaults, RestIndex,
    OpHasFlag(Node.Operator, 'arrow'), FuncLen,
    OpHasFlag(Node.Operator, 'method') or (Node.Operator = 'get') or (Node.Operator = 'set'));
  if OpHasFlag(Node.Operator, 'async') then
    Result.SetAsync(True);
  if OpHasFlag(Node.Operator, 'gen') then
    Result.SetGenerator(True);
  // 44.d: own length/name (non-enumerable, non-writable,
  // configurable); name inference for anonymous assignments is staged.
  Result.DefineOwnProperty('length', TGpJsValue.MakeNumber(FuncLen), False, False, True);
  Result.DefineOwnProperty('name', TGpJsValue.MakeString(FuncName), False, False, True);
  // Ordinary (and generator) functions get a prototype object;
  // arrows/methods/accessors/async functions do not. The prototype
  // carries a `constructor` backlink (writable, non-enumerable,
  // configurable) so `new F().constructor === F` (PLAN 65.a: the
  // comment-* negative-runtime tests check it on Test262Error).
  if (Node.Operator = '') or Result.IsGenerator then
  begin
    var FuncProto := TGpJsObject.Create;
    // Function prototype objects inherit Object.prototype (65.h:
    // isPrototypeOf through the constructor prototype chain).
    var ObjProto: IGpJsObject := nil;
  if Result.IsGenerator then
      if Result.IsAsync then
        ObjProto := IntrinsicPrototype(Env.Scope, 'AsyncGenerator')
      else
        ObjProto := IntrinsicPrototype(Env.Scope, 'Iterator');
    if ObjProto = nil then
      ObjProto := ResolveCtorPrototype(Env, 'Object');
    if ObjProto <> nil then
      FuncProto.TrySetPrototype(ObjProto);
    if not Result.IsAsync then
      FuncProto.DefineOwnProperty('constructor',
        TGpJsValue.MakeObject(Result), True, False, True);
    Result.DefineOwnProperty('prototype',
      TGpJsValue.MakeObject(FuncProto), True, False, False);
  end;
  // 44.f: functions inherit Function.prototype (call/apply/bind).
  var FnProto := ResolveCtorPrototype(Env, 'Function');
  if Result.IsAsync then
    if Result.IsGenerator then
      FnProto := IntrinsicPrototype(Env.Scope, 'AsyncGeneratorFunction')
    else
      FnProto := IntrinsicPrototype(Env.Scope, 'AsyncFunction');
  if FnProto <> nil then
    Result.TrySetPrototype(FnProto);
  if (Node.Kind = gpJsNodeFunction) and (Node.Text <> '') and (AScopeOverride = nil) and
    (not OpHasFlag(Node.Operator, 'method')) and
    (Node.Operator <> 'get') and (Node.Operator <> 'set') then
  begin
    CaptureScope.DefineConst(Node.Text, TGpJsValue.MakeObject(Result));
    CaptureScope.DefineConst('#function-name:' + Node.Text, TGpJsValue.MakeBoolean(True));
  end;
end;

class function TGpJsEvaluator.MakeFunctionFromSource(const AParams, ABody: string;
  const AScope: IGpJsScope; const AKind: string): TGpJsFunction;
var
  Parsed: TGpJsParseResult;
  TmpEnv: IGpJsEnvironment;
begin
  Result := nil;
  Parsed := TGpJsParser.ParseExpression(
    '(' + AKind + ' anonymous(' + AParams + '){' + ABody + '})');
  if not Parsed.IsOk or (Parsed.Value.Kind <> gpJsNodeFunction) then
    Exit;
  // A temporary child env only supplies MakeFunctionObject's Env
  // parameter; the function captures AScope itself.
  TmpEnv := TGpJsEnvironment.Create(nil, AScope);
  Result := MakeFunctionObject(Parsed.Value, TmpEnv, AScope);
  TmpEnv := nil;
end;

// IteratorClose primitive: GetMethod(iterator, 'return') and call
// it if present. Close errors are reported via AThrown instead of
// the pending-throw channel so callers can apply completion rules.
procedure CallIteratorReturn(const AIterObj: IGpJsObject;
  out AThrown: TGpJsValue; out AHasThrown: Boolean);
var
  RetVal, Dummy: TGpJsValue;
  RetFn: TGpJsFunction;
begin
  AThrown := TGpJsValue.MakeUndefined;
  AHasThrown := False;
  if not AIterObj.TryGet('return', RetVal) then
  begin
    if GpJsTakePendingThrow(AThrown) then
      AHasThrown := True;
    Exit;
  end;
  if not TryAsJsFunction(RetVal, RetFn) then
  begin
    if not RetVal.IsUndefined and not RetVal.IsNull then
    begin
      if not GpJsMakeTypeErrorValue('Iterator return is not callable', AThrown) then
        AThrown := TGpJsValue.MakeString('Iterator return is not callable');
      AHasThrown := True;
    end;
    Exit;
  end;
  if not TGpJsEvaluator.CallFunction(RetFn,
    TGpJsValue.MakeObject(AIterObj), nil, Dummy) then
  begin
    if not GpJsTakePendingThrow(AThrown) then
      AThrown := TGpJsValue.MakeString('Iterator return failed');
    AHasThrown := True;
  end
  else if not Dummy.IsObject then
  begin
    if not GpJsMakeTypeErrorValue('Iterator return result is not an object', AThrown) then
      AThrown := TGpJsValue.MakeString('Iterator return result is not an object');
    AHasThrown := True;
  end;
end;

// Close for infrastructure abrupts: an in-flight pending throw is
// preserved; otherwise a close error becomes the pending throw.
procedure CloseIteratorPreservingPending(const AIterObj: IGpJsObject);
var
  Orig, Thrown, GeneratorThrow, GeneratorReturn: TGpJsValue;
  HasOrig, HasThrown, HasGeneratorThrow, HasGeneratorReturn: Boolean;
begin
  HasOrig := GpJsTakePendingThrow(Orig);
  HasGeneratorThrow := GThrowPending;
  HasGeneratorReturn := GReturnPending;
  GeneratorThrow := GThrowValue;
  GeneratorReturn := GReturnValue;
  GThrowPending := False;
  GReturnPending := False;
  GThrowValue := TGpJsValue.MakeUndefined;
  GReturnValue := TGpJsValue.MakeUndefined;
  CallIteratorReturn(AIterObj, Thrown, HasThrown);
  if HasGeneratorThrow then
  begin
    GThrowPending := True;
    GThrowValue := GeneratorThrow;
  end;
  if HasOrig then
    GpJsSetPendingThrow(Orig)
  else if HasThrown and not HasGeneratorThrow then
    GpJsSetPendingThrow(Thrown)
  else if HasGeneratorReturn then
  begin
    GReturnPending := True;
    GReturnValue := GeneratorReturn;
  end;
end;

// Close for statement completions: a throw completion suppresses
// close errors; otherwise a close error replaces the completion.
procedure CloseIteratorForCompletion(const AIterObj: IGpJsObject;
  var ACompletion: TGpJsCompletion);
var
  Thrown: TGpJsValue;
  HasThrown: Boolean;
begin
  CallIteratorReturn(AIterObj, Thrown, HasThrown);
  if HasThrown and (ACompletion.Kind <> gpJsCompletionThrow) then
    ACompletion := TGpJsCompletion.Throw(Thrown);
end;

// 43.c/44.f: iterable snapshot for spread/for-of/destructuring:
// strings by code point, objects with an @@iterator method via the
// iterator protocol, then array-like length objects (staged).
function CollectIterableValues(const ASrc: TGpJsValue;
  out AList: TArray<TGpJsValue>): Boolean;
var
  Obj, IterObj: IGpJsObject;
  LenVal, IterFnVal, IterVal, NextVal, StepVal, DoneVal: TGpJsValue;
  IterFn, NextFn: TGpJsFunction;
  Ch: string;
  P, Count, I: Integer;
begin
  AList := nil;
  Result := True;
  if ASrc.IsString then
  begin
    Ch := ASrc.StringValue;
    P := 1;
    while P <= Length(Ch) do
    begin
      SetLength(AList, Length(AList) + 1);
      if (P < Length(Ch)) and (Ch[P] >= #$D800) and (Ch[P] <= #$DBFF) and
        (Ch[P + 1] >= #$DC00) and (Ch[P + 1] <= #$DFFF) then
      begin
        AList[High(AList)] := TGpJsValue.MakeString(Copy(Ch, P, 2));
        Inc(P, 2);
      end
      else
      begin
        AList[High(AList)] := TGpJsValue.MakeString(Ch[P]);
        Inc(P);
      end;
    end;
    Exit;
  end;
  if TryAsJsObject(ASrc, Obj) then
  begin
    // 44.f iterator protocol: @@iterator() then next() until done.
    if Obj.TryGetByKey(GpJsWellKnownSymbol('iterator'), IterFnVal) and
      TryAsJsFunction(IterFnVal, IterFn) then
    begin
      if not TGpJsEvaluator.CallFunction(IterFn, ASrc, nil, IterVal) then
        Exit(False);
      if not TryAsJsObject(IterVal, IterObj) then
        Exit(False);
      Count := 0;
      while Count < 1000000 do
      begin
        if not IterObj.TryGet('next', NextVal) or
          (not TryAsJsFunction(NextVal, NextFn)) then
          Exit(False);
        if not TGpJsEvaluator.CallFunction(NextFn, IterVal,
          TArray<TGpJsValue>.Create(TGpJsValue.MakeUndefined), StepVal) then
          Exit(False);
        if not TryAsJsObject(StepVal, Obj) then
          Exit(False);
        if not Obj.TryGet('done', DoneVal) then
        begin
          // Abrupt done read: close the iterator and propagate
          // (never substitute and keep stepping a poisoned result).
          // Absent done (no pending throw) reads as undefined/false.
          if GpJsHasPendingThrow then
          begin
            CloseIteratorPreservingPending(IterObj);
            Exit(False);
          end;
          DoneVal := TGpJsValue.MakeUndefined;
        end;
        if DoneVal.ToBoolean then
          Exit(True);
        SetLength(AList, Count + 1);
        if not Obj.TryGet('value', AList[Count]) then
        begin
          if GpJsHasPendingThrow then
          begin
            CloseIteratorPreservingPending(IterObj);
            Exit(False);
          end;
          AList[Count] := TGpJsValue.MakeUndefined;
        end;
        Inc(Count);
      end;
      Exit(False); // staged guard: unbounded iterator
    end;
    if Obj.TryGet('length', LenVal) and LenVal.IsNumber then
    begin
      if IsNan(LenVal.Number) or IsInfinite(LenVal.Number) or (LenVal.Number <= 0) then
        Count := 0
      else
        Count := Trunc(LenVal.Number);
      SetLength(AList, Count);
      for I := 0 to Count - 1 do
        if not Obj.TryGet(IntToStr(I), AList[I]) then
          AList[I] := TGpJsValue.MakeUndefined;
      Exit;
    end;
  end;
  Result := False;
end;

// Array-like object for rest/arguments (true Arrays arrive with 43.c).
function MakeArrayLike(const AArgs: TArray<TGpJsValue>): IGpJsObject;
var
  I: Integer;
begin
  Result := TGpJsObject.Create;
  Result.SetProperty('length', TGpJsValue.MakeNumber(Length(AArgs)));
  for I := 0 to High(AArgs) do
    Result.SetProperty(IntToStr(I), AArgs[I]);
end;

// 44.a: BigInt-BigInt arithmetic/bitwise ops (mixed operands and
// >>> are rejected by the caller / here as evaluation failures).
function ApplyBigIntBinaryOp(const AOp: string; const ALeft, ARight: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
var
  Rem: TGpJsValue;
begin
  AResult := TGpJsValue.MakeUndefined;
  if AOp = '+' then
    Result := GpJsBigIntAdd(ALeft, ARight, AResult)
  else if AOp = '-' then
    Result := GpJsBigIntSub(ALeft, ARight, AResult)
  else if AOp = '*' then
    Result := GpJsBigIntMul(ALeft, ARight, AResult)
  else if AOp = '/' then
    Result := GpJsBigIntDivMod(ALeft, ARight, AResult, Rem)
  else if AOp = '%' then
  begin
    Result := GpJsBigIntDivMod(ALeft, ARight, Rem, AResult);
    if not Result then
      AResult := TGpJsValue.MakeUndefined;
  end
  else if AOp = '**' then
  begin
    if ARight.BigIntNegative then
    begin
      SetPendingRangeError('BigInt exponent cannot be negative');
      Exit(False);
    end;
    Result := GpJsBigIntPow(ALeft, ARight, AResult);
  end
  else if AOp = '&' then
    Result := GpJsBigIntBitAnd(ALeft, ARight, AResult)
  else if AOp = '|' then
    Result := GpJsBigIntBitOr(ALeft, ARight, AResult)
  else if AOp = '^' then
    Result := GpJsBigIntBitXor(ALeft, ARight, AResult)
  else if AOp = '<<' then
    Result := GpJsBigIntShiftLeft(ALeft, ARight, AResult)
  else if AOp = '>>' then
    Result := GpJsBigIntShiftRight(ALeft, ARight, AResult)
  else
    Result := False;
end;

// 43.d/44.e: arithmetic/bitwise binary ops shared by binary
// expressions and compound assignment. Returns False for
// non-arithmetic operators (no conversions run) and on conversion
// failures the caller propagates as evaluation failure.
// '+' goes through ToPrimitive(default) on both operands, then
// string concatenation when either primitive is a string, else
// ToNumeric on the primitives; every other operator goes through
// ToNumeric on both operands (number hint). BigInt mixes only with
// BigInt; '>>>' with a BigInt operand throws.
function ApplyBinaryOp(const AOp: string; const ALeft, ARight: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
var
  LInt, LShift: Integer;
  LUint: Cardinal;
  PrimL, PrimR, NumL, NumR: TGpJsValue;
  StrL, StrR: string;
  LN, RN: Double;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if not ((AOp = '+') or (AOp = '-') or (AOp = '*') or (AOp = '/') or
    (AOp = '%') or (AOp = '**') or (AOp = '&') or (AOp = '|') or
    (AOp = '^') or (AOp = '<<') or (AOp = '>>') or (AOp = '>>>')) then
    Exit(False);
  if AOp = '+' then
  begin
    if not JsToPrimitive(ALeft, gpJsHintDefault, PrimL) then
      Exit(False);
    if not JsToPrimitive(ARight, gpJsHintDefault, PrimR) then
      Exit(False);
    if PrimL.IsString or PrimR.IsString then
    begin
      if not JsToString(PrimL, StrL) then
        Exit(False);
      if not JsToString(PrimR, StrR) then
        Exit(False);
      AResult := TGpJsValue.MakeString(StrL + StrR);
      Exit(True);
    end;
    if not JsToNumeric(PrimL, NumL) then
      Exit(False);
    if not JsToNumeric(PrimR, NumR) then
      Exit(False);
    PrimL := NumL;
    PrimR := NumR;
  end
  else
  begin
    if not JsToNumeric(ALeft, NumL) then
      Exit(False);
    if not JsToNumeric(ARight, NumR) then
      Exit(False);
    PrimL := NumL;
    PrimR := NumR;
  end;
  if PrimL.IsBigInt or PrimR.IsBigInt then
  begin
    if (AOp = '>>>') or (not PrimL.IsBigInt) or (not PrimR.IsBigInt) then
      Exit(FailTypeError('Cannot mix BigInt and other types, use explicit conversions'));
    if not ApplyBigIntBinaryOp(AOp, PrimL, PrimR, AResult) then
    begin
      EnsurePendingTypeError('BigInt operation failed');
      Exit(False);
    end;
    Exit(True);
  end;
  LN := PrimL.Number;
  RN := PrimR.Number;
  if AOp = '+' then
    AResult := TGpJsValue.MakeNumber(LN + RN)
  else if AOp = '-' then
    AResult := TGpJsValue.MakeNumber(LN - RN)
  else if AOp = '*' then
    AResult := TGpJsValue.MakeNumber(LN * RN)
  else if AOp = '/' then
    AResult := TGpJsValue.MakeNumber(JsDiv(LN, RN))
  else if AOp = '%' then
    AResult := TGpJsValue.MakeNumber(JsMod(LN, RN))
  else if AOp = '**' then
    AResult := TGpJsValue.MakeNumber(JsNumberPow(LN, RN))
  else if AOp = '&' then
    AResult := TGpJsValue.MakeNumber(ToInt32(LN) and ToInt32(RN))
  else if AOp = '|' then
    AResult := TGpJsValue.MakeNumber(ToInt32(LN) or ToInt32(RN))
  else if AOp = '^' then
    AResult := TGpJsValue.MakeNumber(ToInt32(LN) xor ToInt32(RN))
  else if AOp = '<<' then
  begin
    LInt := ToInt32(LN);
    LShift := ToUint32(RN) and 31;
    AResult := TGpJsValue.MakeNumber(LInt shl LShift);
  end
  else if AOp = '>>' then
  begin
    // Delphi shr is logical even for signed operands, so sign-extend
    // manually (the old not/shr/not trick is wrong under logical shr).
    LInt := ToInt32(LN);
    LShift := ToUint32(RN) and 31;
    if LShift = 0 then
      AResult := TGpJsValue.MakeNumber(LInt)
    else if LInt >= 0 then
      AResult := TGpJsValue.MakeNumber(LInt shr LShift)
    else
      AResult := TGpJsValue.MakeNumber(Integer((Cardinal(LInt) shr LShift) or
        (Cardinal(-1) shl (32 - LShift))));
  end
  else if AOp = '>>>' then
  begin
    LUint := ToUint32(LN);
    LShift := ToUint32(RN) and 31;
    AResult := TGpJsValue.MakeNumber(LUint shr LShift);
  end;
end;

// 43.d: member/call chains evaluated left-to-right so that an optional
// link (?,. / ?.[]) on a nullish base short-circuits the *rest* of the
// chain (including plain . accesses and calls, without evaluating
// their keys/arguments), and an optional call on a nullish callee
// skips its arguments. The base for a plain member call becomes this;
// any other call gets undefined this (staged; paren-loss of this is not
// modeled because the AST has no paren node).
function EvalChainNode(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Value: TGpJsValue; const AAllowCollection: Boolean = False): Boolean;
var
  Segments: TArray<TGpJsNode>;
  Cur, Seg: TGpJsNode;
  Current, ThisVal, KeyVal, ArgVal, ResVal: TGpJsValue;
  Args, Items: TArray<TGpJsValue>;
  Obj: IGpJsObject;
  FuncObj, SuperFuncObj, ClassFuncObj: TGpJsFunction;
  ReceiverObj: IGpJsObject;
  WithReceiver: IGpJsObject;
  I, J, K: Integer;
  SuperChain: Boolean;
  ReceiverVal, SuperFuncVal, DummyRes, ClassFuncVal: TGpJsValue;
  PrevEvalEnv: IGpJsEnvironment;
  CallOk: Boolean;
begin
  Value := TGpJsValue.MakeUndefined;
  Result := False;
  Segments := nil;
  Cur := Node;
  while (Cur.Kind = gpJsNodeMember) or (Cur.Kind = gpJsNodeCall) do
  begin
    SetLength(Segments, Length(Segments) + 1);
    Segments[High(Segments)] := Cur;
    Cur := Cur.Children[0];
  end;
  SuperChain := Cur.Kind = gpJsNodeSuper;
  ReceiverVal := TGpJsValue.MakeUndefined;
  ThisVal := TGpJsValue.MakeUndefined;
  if SuperChain then
  begin
    if not Env.TryGet('__superProto', Current) then
      Current := TGpJsValue.MakeUndefined;
    if not Env.TryGet('this', ReceiverVal) then
      ReceiverVal := TGpJsValue.MakeUndefined;
  end
  else if (Cur.Kind = gpJsNodeIdentifier) and
    (Segments[High(Segments)].Kind = gpJsNodeCall) then
  begin
    if not ReadIdentifier(Env, Cur.Text, Current, WithReceiver) then
      Exit;
    if WithReceiver <> nil then
      ThisVal := TGpJsValue.MakeObject(WithReceiver);
  end
  else if not EvalNode(Cur, Env, Current) then
    Exit;
  for I := High(Segments) downto 0 do
  begin
    Seg := Segments[I];
    if Seg.Kind = gpJsNodeMember then
    begin
      if (Seg.Operator = '?.') and Current.IsNullish then
      begin
        Value := TGpJsValue.MakeUndefined;
        Exit(True);
      end;
      // 65.m: private member access (brand-checked slot access;
      // the receiver becomes `this` for a following call segment).
      if IsPrivateMember(Seg) then
      begin
        if SuperChain and (I = High(Segments)) then
          Exit(FailTypeError('Private names are not allowed on super'));
        ThisVal := Current;
        var PrivGot := TGpJsValue.MakeUndefined;
        if not PrivateGetValue(Env, Current, Seg.Children[1], PrivGot) then
          Exit;
        Current := PrivGot;
        Continue;
      end;
      if not EvalNode(Seg.Children[1], Env, KeyVal) then
        Exit;
      // 44.e: member keys go through ToPropertyKey (string hint).
      // 44.f: primitive bases box through their wrapper prototype
      // (string length/index handled as the String exotic object).
      if not JsToPropertyKey(KeyVal, KeyVal) then
        Exit;
      if not Current.IsObject then
      begin
        if Current.IsNullish then
        begin
          var NullishMsg := 'Cannot read properties of null';
          if Current.IsUndefined then
            NullishMsg := 'Cannot read properties of undefined';
          FailTypeError(NullishMsg);
          Exit;
        end;
        var PrimBase := Current;
        ThisVal := PrimBase;
        if PrimBase.IsString and KeyVal.IsString then
        begin
          var SLen := Length(PrimBase.StringValue);
          if KeyVal.StringValue = 'length' then
          begin
            Current := TGpJsValue.MakeNumber(SLen);
            Continue;
          end;
          var SIdx: Cardinal;
          if GpJsIsArrayIndex(KeyVal.StringValue, SIdx) and (SIdx < Cardinal(SLen)) then
          begin
            Current := TGpJsValue.MakeString(PrimBase.StringValue[Integer(SIdx) + 1]);
            Continue;
          end;
        end;
        var WrapProto := PrimitivePrototype(Env, PrimBase);
        if WrapProto = nil then
        begin
          Current := TGpJsValue.MakeUndefined;
          Continue;
        end;
        if not WrapProto.GetWithReceiver(KeyVal, PrimBase, Current) then
        begin
          if GpJsHasPendingThrow then
            Exit(False);
          Current := TGpJsValue.MakeUndefined;
        end;
        Continue;
      end;
      if not TryAsJsObject(Current, Obj) then
        Exit;
      if SuperChain and (I = High(Segments)) then
        ThisVal := ReceiverVal // super.m(): receiver is the original this
      else
        ThisVal := Current;
      // 44.f completion: typed-array element reads come from the
      // backing buffer, not own properties.
      var TaIdx: Int64;
      var TaNum: Double;
      if TypedElementIndex(Obj, KeyVal, TaIdx) then
      begin
        if Obj.TypedArrayGetNumber(TaIdx, TaNum) then
          Current := TGpJsValue.MakeNumber(TaNum)
        else
          Current := TGpJsValue.MakeUndefined;
      end
      else if not Obj.GetWithReceiver(KeyVal, ThisVal, Current) then
      begin
        // 44.g: a failed read with a pending throw (getter threw)
        // propagates instead of reading as absent.
        if GpJsHasPendingThrow then
          Exit;
        Current := TGpJsValue.MakeUndefined;
      end;
    end
    else
    begin
      if (Seg.Operator = '?.') and Current.IsNullish then
      begin
        Value := TGpJsValue.MakeUndefined;
        Exit(True);
      end;
      if SuperChain and (I = High(Segments)) and (Seg.Operator <> '?.') then
      begin
        // super(...) constructor call: invoke the superclass constructor
        // on the current this, then run this class's field initializers.
        if not Env.TryGet('__superCtor', SuperFuncVal) then
          Exit;
        if not TryAsJsFunction(SuperFuncVal, SuperFuncObj) then
          Exit(FailTypeError('Superclass is not a constructor'));
        Args := nil;
        if Seg.Operator = 'default-super' then
        begin
          var ArgumentsObj: IGpJsObject;
          if not Env.TryGet('arguments', ArgVal) or not TryAsJsObject(ArgVal, ArgumentsObj) or
            not ArgumentsObj.TryGet('length', ArgVal) then
            Exit;
          SetLength(Args, Trunc(ArgVal.Number));
          for J := 0 to High(Args) do
            if not ArgumentsObj.TryGet(IntToStr(J), Args[J]) then
              Exit;
        end;
        for J := 1 to High(Seg.Children) do
        begin
          if Seg.Children[J].Kind = gpJsNodeSpread then
          begin
            if not EvalNode(Seg.Children[J].Children[0], Env, ArgVal) then
              Exit;
            if not CollectIterableValues(ArgVal, Items) then
              Exit;
            for K := 0 to High(Items) do
            begin
              SetLength(Args, Length(Args) + 1);
              Args[High(Args)] := Items[K];
            end;
          end
          else
          begin
            if not EvalNode(Seg.Children[J], Env, ArgVal) then
              Exit;
            SetLength(Args, Length(Args) + 1);
            Args[High(Args)] := ArgVal;
          end;
        end;
        if not Env.TryGet('new.target', DummyRes) then
          Exit;
        if not TGpJsEvaluator.ConstructWithNewTarget(
          SuperFuncVal, DummyRes, Args, ReceiverVal) then
          Exit;
        if Env.TryGet('__fieldsDone', DummyRes) and DummyRes.ToBoolean then
          Exit(FailReferenceError(Env, 'Super constructor may only be called once'));
        Env.Assign('this', ReceiverVal);
        if not Env.TryGet('__fieldsDone', DummyRes) or (not DummyRes.ToBoolean) then
        begin
          if Env.TryGet('__classFunc', ClassFuncVal) and
            TryAsJsFunction(ClassFuncVal, ClassFuncObj) and
            TryAsJsObject(ReceiverVal, ReceiverObj) then
          begin
            if not RunInstanceElements(ClassFuncObj, ReceiverObj) then
              Exit;
            Env.Assign('__fieldsDone', TGpJsValue.MakeBoolean(True));
          end;
        end;
        Current := ReceiverVal;
        ThisVal := TGpJsValue.MakeUndefined;
        Continue;
      end;
      Args := nil;
      for J := 1 to High(Seg.Children) do
      begin
        if Seg.Children[J].Kind = gpJsNodeSpread then
        begin
          if not EvalNode(Seg.Children[J].Children[0], Env, ArgVal) then
            Exit;
          if not CollectIterableValues(ArgVal, Items) then
            Exit;
          for K := 0 to High(Items) do
          begin
            SetLength(Args, Length(Args) + 1);
            Args[High(Args)] := Items[K];
          end;
        end
        else
        begin
          if not EvalNode(Seg.Children[J], Env, ArgVal) then
            Exit;
          SetLength(Args, Length(Args) + 1);
          Args[High(Args)] := ArgVal;
        end;
      end;
      if not TryAsJsFunction(Current, FuncObj) then
        Exit(FailTypeError('... is not a function'));
      if FuncObj.IsClass then
        Exit; // class constructors require new (staged TypeError)
      // Direct eval (PLAN 65.a): an innermost call whose callee is the
      // unqualified identifier `eval` runs in the caller's variable
      // environment; indirect eval (`var e = eval; e(...)`) keeps the
      // global fallback in the eval builtin.
      if (I = High(Segments)) and (Cur.Kind = gpJsNodeIdentifier) and
        (Cur.Text = 'eval') and (Seg.Operator <> '?.') and FuncObj.IsNative and
        (FuncObj.Name = 'eval') then
      begin
        PrevEvalEnv := GDirectEvalEnv;
        GDirectEvalEnv := Env;
        try
          CallOk := TGpJsEvaluator.CallFunction(FuncObj, ThisVal, Args, ResVal);
        finally
          GDirectEvalEnv := PrevEvalEnv;
        end;
        if not CallOk then
          Exit;
      end
      // Only the final call can run a safe point; preceding chain
      // segments may still need untraced expression temporaries.
      else if not CallWithCollection(FuncObj, ThisVal, TGpJsValue.MakeUndefined,
        Args, ResVal, AAllowCollection and (I = 0)) then
        Exit;
      Current := ResVal;
      ThisVal := TGpJsValue.MakeUndefined;
    end;
  end;
  Value := Current;
  Result := True;
end;

// 65.m: resolve a PrivateName reference through the lexical
// scope chain (innermost private-environment layer wins).
function ResolvePrivateId(const Env: IGpJsEnvironment; const AName: string;
  out AId: Int64): Boolean;
var
  S: IGpJsScope;
  V: TGpJsValue;
begin
  AId := 0;
  Result := False;
  if Env = nil then
    Exit;
  S := Env.Scope;
  while S <> nil do
  begin
    if S.TryGetLocal('#' + AName, V) and V.IsNumber then
    begin
      AId := Trunc(V.Number);
      Exit(True);
    end;
    S := S.Parent;
  end;
end;

function PrivateGetValue(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; out AValue: TGpJsValue): Boolean;
var
  Id: Int64;
  Obj: IGpJsObject;
  El: TGpJsPrivateElement;
  GetterFunc: TGpJsFunction;
begin
  AValue := TGpJsValue.MakeUndefined;
  if not ResolvePrivateId(Env, ANameNode.Text, Id) then
    Exit(FailTypeError('Cannot read private member #' + ANameNode.Text +
      ' from an object whose class did not declare it'));
  if not TryAsJsObject(AReceiver, Obj) then
    Exit(FailTypeError('Cannot read private member #' + ANameNode.Text +
      ' from a non-object value'));
  if not Obj.TryGetPrivateElement(Id, El) then
    Exit(FailTypeError('Cannot read private member #' + ANameNode.Text +
      ' from an object whose class did not declare it'));
  if El.Kind = gpJsPrivateAccessorElement then
  begin
    if not TryAsJsFunction(El.Getter, GetterFunc) then
      Exit(FailTypeError('Private accessor #' + ANameNode.Text +
        ' has no callable getter'));
    Exit(TGpJsEvaluator.CallFunction(GetterFunc, AReceiver, nil, AValue));
  end;
  AValue := El.Value;
  Result := True;
end;

function PrivateSetValue(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; const AValue: TGpJsValue): Boolean;
var
  Id: Int64;
  Obj: IGpJsObject;
  El: TGpJsPrivateElement;
  SetterFunc: TGpJsFunction;
  Dummy: TGpJsValue;
begin
  if not ResolvePrivateId(Env, ANameNode.Text, Id) then
    Exit(FailTypeError('Cannot write private member #' + ANameNode.Text +
      ' to an object whose class did not declare it'));
  if not TryAsJsObject(AReceiver, Obj) then
    Exit(FailTypeError('Cannot write private member #' + ANameNode.Text +
      ' to a non-object value'));
  if not Obj.TryGetPrivateElement(Id, El) then
    Exit(FailTypeError('Cannot write private member #' + ANameNode.Text +
      ' to an object whose class did not declare it'));
  if El.Kind = gpJsPrivateFieldElement then
    Exit(Obj.SetPrivateFieldValue(Id, AValue) or
      FailTypeError('Cannot write private field #' + ANameNode.Text));
  if El.Kind = gpJsPrivateMethodElement then
    Exit(FailTypeError('Private method #' + ANameNode.Text +
      ' is not writable'));
  if El.Setter.IsUndefined then
    Exit(FailTypeError('Private accessor #' + ANameNode.Text +
      ' has no setter'));
  if not TryAsJsFunction(El.Setter, SetterFunc) then
    Exit(FailTypeError('Private accessor #' + ANameNode.Text +
      ' has no callable setter'));
  Result := TGpJsEvaluator.CallFunction(SetterFunc, AReceiver,
    TArray<TGpJsValue>.Create(AValue), Dummy);
end;

function PrivateHasBrand(const Env: IGpJsEnvironment; const AReceiver: TGpJsValue;
  const ANameNode: TGpJsNode; out AHas: Boolean): Boolean;
var
  Id: Int64;
  Obj: IGpJsObject;
begin
  AHas := False;
  if not ResolvePrivateId(Env, ANameNode.Text, Id) then
    Exit(FailTypeError('Private name #' + ANameNode.Text +
      ' is not declared in this class'));
  if not TryAsJsObject(AReceiver, Obj) then
    Exit(FailTypeError('Cannot use in operator to search for ''#' +
      ANameNode.Text + ''' in a non-object value'));
  AHas := Obj.HasPrivateElement(Id);
  Result := True;
end;

function CreateClassInitializerEnv(const AScope: IGpJsScope;
  const AReceiver, ASuper: IGpJsObject): IGpJsEnvironment;
begin
  Result := TGpJsEnvironment.Create(nil, AScope);
  Result.Define('this', TGpJsValue.MakeObject(AReceiver));
  Result.Define('new.target', TGpJsValue.MakeUndefined);
  Result.Define('#eval-super-depth', TGpJsValue.MakeNumber(1));
  Result.Define('#eval-class-initializer', TGpJsValue.MakeBoolean(True));
  if ASuper <> nil then
    Result.Define('__superProto', TGpJsValue.MakeObject(ASuper))
  else
    Result.Define('__superProto', TGpJsValue.MakeNull);
end;

function MakeRestArray(const AArgs: TArray<TGpJsValue>; const Env: IGpJsEnvironment): TGpJsValue;
begin
  var Obj: IGpJsObject := TGpJsObject.Create;
  Obj.SetArrayBrand(True);
  Obj.TrySetPrototype(ResolveCtorPrototype(Env, 'Array'));
  for var I := 0 to High(AArgs) do
    Obj.DefineOwnProperty(IntToStr(I), AArgs[I], True, True, True);
  Obj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Length(AArgs)), True, False, False);
  Result := TGpJsValue.MakeObject(Obj);
end;

function WithInferredName(const ANode: TGpJsNode; const AName: string): TGpJsNode;
begin
  Result := ANode;
  if Result.Text <> '' then
    Exit;
  if Result.Kind in [gpJsNodeFunction, gpJsNodeClassExpr] then
    if AName = '#default' then
      Result.StringValue := 'default'
    else
      Result.StringValue := AName;
end;

function PropertyFunctionName(const AKey: TGpJsValue): string;
begin
  if AKey.IsString then
    Exit(AKey.StringValue);
  if AKey.IsSymbol and (AKey.SymbolDescription <> '') then
    Exit('[' + AKey.SymbolDescription + ']');
  Result := '';
end;

// Private methods are installed first. Each field is added after evaluating
// its own initializer, so its brand is absent during that initializer.
function RunInstanceElements(const Func: TGpJsFunction;
  const AThisObj: IGpJsObject): Boolean;
var
  I: Integer;
  Val: TGpJsValue;
  El: TGpJsPrivateElement;
  PM: TGpJsClassPrivateMethod;
  F: TGpJsClassInstanceField;
  InitEnv: IGpJsEnvironment;
begin
  Result := True;
  for I := 0 to High(Func.ClassPrivateMethods) do
  begin
    PM := Func.ClassPrivateMethods[I];
    El := Default(TGpJsPrivateElement);
    if PM.IsAccessor then
    begin
      El.Kind := gpJsPrivateAccessorElement;
      El.Getter := PM.Getter;
      El.Setter := PM.Setter;
    end
    else
    begin
      El.Kind := gpJsPrivateMethodElement;
      El.Value := PM.Value;
    end;
    if not AThisObj.AddPrivateElement(PM.PrivateId, El) then
      Exit(FailTypeError('Duplicate private element'));
  end;
  if Length(Func.ClassInstanceFields) = 0 then
    Exit;
  InitEnv := CreateClassInitializerEnv(Func.Scope, AThisObj, Func.HomePrototype.Prototype);
  PushEnvRoot(InitEnv);
  var SavedStrict := GStrictMode;
  GStrictMode := True;
  try
    for I := 0 to High(Func.ClassInstanceFields) do
    begin
      F := Func.ClassInstanceFields[I];
      if F.Init.Kind = gpJsNodeInvalid then
        Val := TGpJsValue.MakeUndefined
      else if not EvalNode(F.Init, InitEnv, Val) then
        Exit(False);
      if F.IsPrivate then
      begin
        El := Default(TGpJsPrivateElement);
        El.Kind := gpJsPrivateFieldElement;
        El.Value := Val;
        if not AThisObj.AddPrivateElement(F.PrivateId, El) then
          Exit(FailTypeError('Duplicate private element'));
      end
      else if not AThisObj.DefineOwnByKey(F.Key, Val, True, True, True) then
        Exit(EnsurePendingTypeError('Cannot define instance field'));
    end;
  finally
    GStrictMode := SavedStrict;
    PopEnvRoot(InitEnv);
  end;
end;

procedure HoistVarNames(const Body: TGpJsNode; const Env: IGpJsEnvironment); forward;

// 43.f: build a class constructor function object from a class AST node.
// Children layout: [0] = extends expr or Invalid, [1..] = gpJsNodeClassMember.
function MakeClassObject(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out AClassFunc: TGpJsFunction): Boolean;
type
  TPrivateDefinition = record
    Name: string;
    IsStatic: Boolean;
    Id: Int64;
    Element: TGpJsPrivateElement;
  end;
var
  SuperNode, Member, KeyNode, FuncNode, CtorFuncNode: TGpJsNode;
  SuperVal, KeyVal, FV: TGpJsValue;
  SuperFunc: TGpJsFunction;
  IsDerived: Boolean;
  CaptureScope, PrivateScope: IGpJsScope;
  ProtoObj, TargetObj, SuperProto: IGpJsObject;
  Names: TArray<string>;
  Defaults, Patterns: TArray<TGpJsAst>;
  RestIndex, FuncLen, I, ParamCount: Integer;
  StaticEnv, HeritageEnv: IGpJsEnvironment;
  ClassHeap: TGpJsGCHeap;
  SavedStrict: Boolean;
  Completion: TGpJsCompletion;
  IsGetter, IsSetter: Boolean;
  StaticOk: Boolean;
  PrivateDefs: TArray<TPrivateDefinition>;
  MemberKeys: TArray<TGpJsValue>;
  MemberPrivDef: TArray<Integer>;
  InstanceFields: TArray<TGpJsClassInstanceField>;
  PrivMethods: TArray<TGpJsClassPrivateMethod>;
  DefIdx, J: Integer;
  IsStaticM, IsFieldM: Boolean;
  El: TGpJsPrivateElement;
  NewField: TGpJsClassInstanceField;
  NewPM: TGpJsClassPrivateMethod;
  FuncName: string;
begin
  Result := False;
  AClassFunc := nil;
  SuperFunc := nil;
  HeritageEnv := TGpJsEnvironment.Create(nil, Env.Scope);
  PushEnvRoot(HeritageEnv);
  ClassHeap := GpJsCurrentGCHeap;
  SavedStrict := GStrictMode;
  GStrictMode := True;
  try
    CaptureScope := HeritageEnv.Scope;
    if Node.Text <> '' then
    begin
      CaptureScope.DefineConst(Node.Text, TGpJsValue.MakeUndefined);
      CaptureScope.Define('#tdz:' + Node.Text, TGpJsValue.MakeBoolean(True));
    end;
    SuperNode := Node.Children[0];
    IsDerived := SuperNode.Kind <> gpJsNodeInvalid;
    if IsDerived then
    begin
      if not EvalNode(SuperNode, HeritageEnv, SuperVal) then
        Exit;
      if not SuperVal.IsNull and
        (not TryAsJsFunction(SuperVal, SuperFunc) or not SuperFunc.IsConstructor) then
        Exit(FailTypeError('Superclass is not a constructor'));
    end;
    // find the constructor member (parser synthesizes a default)
    CtorFuncNode := Default(TGpJsNode);
    for I := 1 to High(Node.Children) do
      if Node.Children[I].Text = 'constructor' then
      begin
        CtorFuncNode := Node.Children[I].Children[1];
        Break;
      end;
    if CtorFuncNode.Kind = gpJsNodeInvalid then
      Exit; // internal invariant: parser always synthesizes a constructor
    ExtractParams(CtorFuncNode, Names, Defaults, Patterns, RestIndex, FuncLen);
    // 65.m: the private-environment layer sits above the class-name
    // scope; every method, the constructor, field initializers,
    // static elements and computed names capture through it.
    PrivateScope := TGpJsScope.Create(CaptureScope);
    AClassFunc := TGpJsFunction.Create(Node.Text, Names, CtorFuncNode.Children[0], PrivateScope);
    if ClassHeap <> nil then
      ClassHeap.AddRoot(AClassFunc);
    AClassFunc.ParamPatterns := Patterns;
    AClassFunc.SetParamInfo(Defaults, RestIndex, False, FuncLen, False);
    ProtoObj := TGpJsObject.Create;
    if SuperFunc <> nil then
    begin
      AClassFunc.TrySetPrototype(SuperFunc);
      if not SuperFunc.GetWithReceiver(TGpJsValue.MakeString('prototype'), SuperVal, FV) then
        Exit(EnsurePendingTypeError('Cannot read superclass prototype'));
      if TryAsJsObject(FV, SuperProto) then
        ProtoObj.TrySetPrototype(SuperProto);
      if not FV.IsNull and (SuperProto = nil) then
        Exit(FailTypeError('Superclass prototype must be an object or null'));
    end
    else
    begin
      // 44.f: base-class prototypes inherit Object.prototype, and
      // the class constructor inherits Function.prototype.
      var ClassObjProto := ResolveCtorPrototype(Env, 'Object');
      if not IsDerived and (ClassObjProto <> nil) then
        ProtoObj.TrySetPrototype(ClassObjProto);
      var ClassFnProto := ResolveCtorPrototype(Env, 'Function');
      if ClassFnProto <> nil then
        AClassFunc.TrySetPrototype(ClassFnProto);
    end;
    AClassFunc.DefineOwnProperty('length', TGpJsValue.MakeNumber(FuncLen), False, False, True);
    FuncName := Node.Text;
    if FuncName = '' then
      FuncName := Node.StringValue;
    if FuncName = '#default' then
      FuncName := 'default';
    AClassFunc.DefineOwnProperty('name', TGpJsValue.MakeString(FuncName), False, False, True);
    ProtoObj.DefineOwnProperty('constructor', TGpJsValue.MakeObject(AClassFunc), True, False, True);
    AClassFunc.DefineOwnProperty('prototype', TGpJsValue.MakeObject(ProtoObj), False, False, False);
    AClassFunc.SetHomePrototype(ProtoObj);
    // ---- 65.m, step 1: allocate a PrivateName identity per private
    // element (getter/setter pairs share one) and publish it in the
    // private-environment scope for lexical resolution.
    SetLength(MemberKeys, Length(Node.Children));
    SetLength(MemberPrivDef, Length(Node.Children));
    for I := 0 to High(MemberPrivDef) do
      MemberPrivDef[I] := -1;
    for I := 1 to High(Node.Children) do
    begin
      Member := Node.Children[I];
      if (Member.Text = 'staticblock') or (Length(Member.Children) = 0) then
        Continue;
      KeyNode := Member.Children[0];
      if KeyNode.Kind <> gpJsNodePrivateName then
        Continue;
      IsStaticM := Copy(Member.Text, 1, 6) = 'static';
      DefIdx := -1;
      for J := 0 to High(PrivateDefs) do
        if PrivateDefs[J].Name = KeyNode.Text then
        begin
          DefIdx := J;
          Break;
        end;
      if DefIdx < 0 then
      begin
        DefIdx := Length(PrivateDefs);
        SetLength(PrivateDefs, DefIdx + 1);
        PrivateDefs[DefIdx].Name := KeyNode.Text;
        PrivateDefs[DefIdx].IsStatic := IsStaticM;
        PrivateDefs[DefIdx].Id := GpJsNewPrivateId;
        if (Member.Text = 'pfield') or (Member.Text = 'staticpfield') then
          PrivateDefs[DefIdx].Element.Kind := gpJsPrivateFieldElement
        else if (Member.Text = 'pmethod') or (Member.Text = 'staticpmethod') then
          PrivateDefs[DefIdx].Element.Kind := gpJsPrivateMethodElement
        else
          PrivateDefs[DefIdx].Element.Kind := gpJsPrivateAccessorElement;
        PrivateScope.Define('#' + KeyNode.Text,
          TGpJsValue.MakeNumber(PrivateDefs[DefIdx].Id));
      end;
      MemberPrivDef[I] := DefIdx;
    end;
    // ---- step 2: evaluate every computed property name in textual
    // order (inside the private environment), before any method is
    // defined or any static element runs.
    for I := 1 to High(Node.Children) do
    begin
      Member := Node.Children[I];
      if (Member.Text = 'staticblock') or (Length(Member.Children) = 0) then
        Continue;
      KeyNode := Member.Children[0];
      if KeyNode.Kind = gpJsNodePrivateName then
        Continue;
      if KeyNode.Kind = gpJsNodeComputedKey then
      begin
        var ComputedEnv := TGpJsEnvironment.Create(nil, PrivateScope);
        PushEnvRoot(ComputedEnv);
        try
          StaticOk := EvalNode(KeyNode.Children[0], ComputedEnv, KeyVal);
        finally
          PopEnvRoot(ComputedEnv);
        end;
        if not StaticOk then
          Exit;
      end
      else if not EvalNode(KeyNode, Env, KeyVal) then
        Exit;
      // 44.e: class member names go through ToPropertyKey.
      if not JsToPropertyKey(KeyVal, KeyVal) then
        Exit;
      MemberKeys[I] := KeyVal;
    end;
    // ---- step 3: define every method/accessor in textual order
    // (public ones on the prototype/constructor, private ones
    // recorded for installation at construction / below).
    for I := 1 to High(Node.Children) do
    begin
      Member := Node.Children[I];
      if Member.Text = 'constructor' then
        Continue;
      IsFieldM := (Member.Text = 'field') or (Member.Text = 'pfield') or
        (Member.Text = 'staticfield') or (Member.Text = 'staticpfield');
      if IsFieldM or (Member.Text = 'staticblock') then
        Continue;
      KeyNode := Member.Children[0];
      KeyVal := MemberKeys[I];
      IsStaticM := Copy(Member.Text, 1, 6) = 'static';
      if IsStaticM and KeyVal.IsString and (KeyVal.StringValue = 'prototype') then
        Exit(FailTypeError('Cannot define a static method named prototype'));
      IsGetter := (Member.Text = 'get') or (Member.Text = 'pget') or
        (Member.Text = 'staticget') or (Member.Text = 'staticpget');
      IsSetter := (Member.Text = 'set') or (Member.Text = 'pset') or
        (Member.Text = 'staticset') or (Member.Text = 'staticpset');
      // method / accessor: build the function with the private scope
      FuncNode := Member.Children[1];
      if KeyNode.Kind = gpJsNodePrivateName then
        FuncName := '#' + KeyNode.Text
      else
        FuncName := PropertyFunctionName(KeyVal);
      if IsGetter then
        FuncName := 'get ' + FuncName
      else if IsSetter then
        FuncName := 'set ' + FuncName;
      FuncNode.Text := FuncName;
      var MethodFunc := MakeFunctionObject(FuncNode, Env, PrivateScope);
      if IsStaticM then
        MethodFunc.SetHomePrototype(AClassFunc)
      else
        MethodFunc.SetHomePrototype(ProtoObj);
      if KeyNode.Kind = gpJsNodePrivateName then
      begin
        DefIdx := MemberPrivDef[I];
        if IsGetter then
          PrivateDefs[DefIdx].Element.Getter := TGpJsValue.MakeObject(MethodFunc)
        else if IsSetter then
          PrivateDefs[DefIdx].Element.Setter := TGpJsValue.MakeObject(MethodFunc)
        else
          PrivateDefs[DefIdx].Element.Value := TGpJsValue.MakeObject(MethodFunc);
        Continue;
      end;
      if IsStaticM then
        TargetObj := AClassFunc
      else
        TargetObj := ProtoObj;
      if IsGetter or IsSetter then
      begin
        ParamCount := Length(FuncNode.Children) - 1;
        if (IsGetter and (ParamCount <> 0)) or (IsSetter and (ParamCount <> 1)) then
        begin
          // Parser already validated; Pascal-built ASTs only.
          Exit;
        end;
        if IsGetter then
          TargetObj.DefineAccessorByKey(KeyVal, TGpJsValue.MakeObject(MethodFunc),
            TGpJsValue.MakeUndefined, False, True)
        else
          TargetObj.DefineAccessorByKey(KeyVal, TGpJsValue.MakeUndefined,
            TGpJsValue.MakeObject(MethodFunc), False, True);
      end
      else
        TargetObj.DefineOwnByKey(KeyVal, TGpJsValue.MakeObject(MethodFunc), True, False, True);
    end;
    // ---- step 4: install static private methods/accessors on the
    // constructor and record instance private methods on the class.
    for var PrivateDef in PrivateDefs do
    begin
      El := PrivateDef.Element;
      if El.Kind = gpJsPrivateFieldElement then
        Continue;
      if PrivateDef.IsStatic then
      begin
        if not AClassFunc.AddPrivateElement(PrivateDef.Id, El) then
          Exit(FailTypeError('Duplicate private element'));
      end
      else
      begin
        NewPM := Default(TGpJsClassPrivateMethod);
        NewPM.PrivateId := PrivateDef.Id;
        NewPM.IsAccessor := El.Kind = gpJsPrivateAccessorElement;
        NewPM.Value := El.Value;
        NewPM.Getter := El.Getter;
        NewPM.Setter := El.Setter;
        SetLength(PrivMethods, Length(PrivMethods) + 1);
        PrivMethods[High(PrivMethods)] := NewPM;
      end;
    end;
    // Publish instance metadata before static initializers can construct instances.
    for I := 1 to High(Node.Children) do
    begin
      Member := Node.Children[I];
      if (Member.Text <> 'field') and (Member.Text <> 'pfield') then
        Continue;
      DefIdx := MemberPrivDef[I];
      NewField := Default(TGpJsClassInstanceField);
      NewField.IsPrivate := DefIdx >= 0;
      if NewField.IsPrivate then
        NewField.PrivateId := PrivateDefs[DefIdx].Id
      else
        NewField.Key := MemberKeys[I];
      NewField.Init := Member.Children[1];
      if NewField.IsPrivate then
        NewField.Init := WithInferredName(NewField.Init, '#' + PrivateDefs[DefIdx].Name)
      else
        NewField.Init := WithInferredName(NewField.Init, PropertyFunctionName(NewField.Key));
      SetLength(InstanceFields, Length(InstanceFields) + 1);
      InstanceFields[High(InstanceFields)] := NewField;
    end;
    AClassFunc.SetClassInfo(SuperFunc, IsDerived, InstanceFields, PrivMethods);
    if Node.Text <> '' then
    begin
      CaptureScope.Delete('#tdz:' + Node.Text);
      CaptureScope.DefineConst(Node.Text, TGpJsValue.MakeObject(AClassFunc));
    end;

    // Static fields and blocks run in textual order.
    for I := 1 to High(Node.Children) do
    begin
      Member := Node.Children[I];
      if Member.Text = 'staticblock' then
      begin
        StaticEnv := CreateClassInitializerEnv(PrivateScope, AClassFunc, AClassFunc.Prototype);
        PushEnvRoot(StaticEnv);
        Inc(GFunctionDepth);
        try
          HoistVarNames(Member.Children[0], StaticEnv);
          StaticOk := ExecStmt(Member.Children[0], StaticEnv, Completion);
        finally
          Dec(GFunctionDepth);
          PopEnvRoot(StaticEnv);
        end;
        if not StaticOk then
          Exit;
        if Completion.Kind = gpJsCompletionThrow then
        begin
          GpJsSetPendingThrow(Completion.Value);
          Exit;
        end;
        if Completion.Kind <> gpJsCompletionNormal then
          Exit; // definition fails on abrupt static-block completion
        Continue;
      end;
      if (Member.Text <> 'staticfield') and (Member.Text <> 'staticpfield') then
        Continue;
      DefIdx := MemberPrivDef[I];
      StaticEnv := CreateClassInitializerEnv(PrivateScope, AClassFunc, AClassFunc.Prototype);
      PushEnvRoot(StaticEnv);
      try
        if Member.Children[1].Kind = gpJsNodeInvalid then
        begin
          FV := TGpJsValue.MakeUndefined;
          StaticOk := True;
        end
        else if DefIdx >= 0 then
          StaticOk := EvalNode(WithInferredName(Member.Children[1], '#' + PrivateDefs[DefIdx].Name),
            StaticEnv, FV)
        else
          StaticOk := EvalNode(WithInferredName(Member.Children[1],
            PropertyFunctionName(MemberKeys[I])), StaticEnv, FV);
      finally
        PopEnvRoot(StaticEnv);
      end;
      if not StaticOk then
        Exit;
      if DefIdx >= 0 then
      begin
        El := Default(TGpJsPrivateElement);
        El.Kind := gpJsPrivateFieldElement;
        El.Value := FV;
        if not AClassFunc.AddPrivateElement(PrivateDefs[DefIdx].Id, El) then
          Exit(FailTypeError('Duplicate private element'));
      end
      else if not AClassFunc.DefineOwnByKey(MemberKeys[I], FV, True, True, True) then
        Exit(EnsurePendingTypeError('Cannot define static field'));
    end;
    Result := True;
  finally
    GStrictMode := SavedStrict;
    if (ClassHeap <> nil) and (AClassFunc <> nil) then
      ClassHeap.RemoveRoot(AClassFunc);
    PopEnvRoot(HeritageEnv);
  end;
end;

function EvalNode(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Value: TGpJsValue; const AAllowCollection: Boolean): Boolean;
var
  I, N: Integer;
  Left, Right, Cond, ThenValue, ElseValue, Arg, Last: TGpJsValue;
  Op, TypeName: string;
  B: Boolean;
  Ctor: IGpJsObject;
  KeyStr: string;
  KeyVal: TGpJsValue;
  DelObj: IGpJsObject;
  CallThis, CallFuncVal, CallArg: TGpJsValue;
  CallArgs: TArray<TGpJsValue>;
  CallFunc: TGpJsFunction;
  LitObj, LitSrc, YieldObj: IGpJsObject;
  NextFunc: TGpJsFunction;
  LitVal, LitKeyVal: TGpJsValue;
  PartsArr: TArray<TGpJsValue>;
  LitProp: TGpJsProperty;
  Items: TArray<TGpJsValue>;
  Idx: Integer;
begin
  Value := TGpJsValue.MakeUndefined;
  if ExecutionDeadlineExpired then
    Exit(False);
  case Node.Kind of
    gpJsNodeLiteralNull:
      Value := TGpJsValue.MakeNull;
    gpJsNodeLiteralBoolean:
      Value := TGpJsValue.MakeBoolean(Node.BooleanValue);
    gpJsNodeLiteralNumber:
      Value := TGpJsValue.MakeNumber(Node.Number);
    gpJsNodeLiteralBigInt:
      if not TGpJsValue.TryMakeBigInt(Node.StringValue, Value) then
        Exit(False);
    gpJsNodeLiteralString:
      Value := TGpJsValue.MakeString(Node.StringValue);
    gpJsNodeFunction:
      Value := TGpJsValue.MakeObject(MakeFunctionObject(Node, Env));
    gpJsNodeThis:
      begin
        if not Env.TryGet('this', Value) then
          Value := TGpJsValue.MakeUndefined;
        if Value.IsUndefined and Env.TryGet('__fieldsDone', Arg) and
          not Arg.ToBoolean then
          Exit(FailReferenceError(Env, 'Must call super before accessing this'));
      end;
    gpJsNodeNewTarget:
      if not Env.TryGet('new.target', Value) then
        Value := TGpJsValue.MakeUndefined;
    gpJsNodeIdentifier:
      begin
        if not ReadIdentifier(Env, Node.Text, Value) then
          Exit(False);
      end;
    gpJsNodeImportMeta:
      Exit(Env.TryGet('#import.meta', Value));
    gpJsNodeDynamicImport:
      begin
        var ImportArgs: TArray<TGpJsValue>;
        SetLength(ImportArgs, Length(Node.Children));
        for var J := 0 to High(ImportArgs) do
          if not EvalNode(Node.Children[J], Env, ImportArgs[J]) then
            Exit(False);
        if Env.TryGet('#dynamicImport', Arg) then
          Exit(TGpJsEvaluator.CallValue(Arg, TGpJsValue.MakeUndefined, ImportArgs, Value));
        var Rejected := TGpJsPromise.CreateWithProto(ResolveCtorPrototype(Env, 'Promise'));
        GpJsMakeTypeErrorValue('No module loader is installed', Arg);
        Rejected.RejectValue(Arg);
        Value := TGpJsValue.MakeObject(Rejected);
      end;
    gpJsNodePrivateName:
      // Only reachable from hand-built ASTs: the parser's
      // post-parse walk rejects every other position.
      Exit(FailTypeError('Private name #' + Node.Text +
        ' may only be used as a member or with in'));
    gpJsNodeUnary:
      begin
        Op := Node.Operator;
        if Op = 'delete' then
        begin
          // delete evaluates its operand selectively: member targets
          // must not first perform a [[Get]] (base/key eval only, and a
          // missing base is an error); other operands evaluate normally
          // and yield true. Identifier delete is the staged scope model.
          if Node.Children[0].Kind = gpJsNodeMember then
          begin
            if not EvalNode(Node.Children[0].Children[0], Env, Left) then
              Exit(False);
            if not EvalNode(Node.Children[0].Children[1], Env, KeyVal) then
              Exit(False);
            if not JsToPropertyKey(KeyVal, KeyVal) then
              Exit(False);
            if not TryAsJsObject(Left, DelObj) then
              Exit(False);
            B := DelObj.DeleteProperty(KeyVal);
            if GpJsHasPendingThrow then
              Exit(False);
            if (not B) and GStrictMode then
            begin
              FailTypeError('Cannot delete property ''' + KeyVal.ToJsString + '''');
              Exit(False);
            end;
            Value := TGpJsValue.MakeBoolean(B);
            Exit(True);
          end;
          if Node.Children[0].Kind = gpJsNodeIdentifier then
          begin
            // Delete checks resolvability without reading the value:
            // scope bindings delete through the scope model, global
            // object properties through the object record, and an
            // unresolvable name deletes vacuously (strict-mode
            // delete of an identifier is a parse-time error).
            var DelName := Node.Children[0].Text;
            var DelGO: IGpJsObject;
            if not ResolveWithBinding(Env, DelName, DelObj) then
              Exit(False);
            if DelObj <> nil then
            begin
              Value := TGpJsValue.MakeBoolean(DelObj.DeleteProperty(TGpJsValue.MakeString(DelName)));
              Exit(not GpJsHasPendingThrow);
            end;
            if Env.Has(DelName) then
              // Declarative bindings (var/let/const/class/params and
              // the fixed global bindings) are not deletable; only
              // configurable global-object properties are, below.
              Value := TGpJsValue.MakeBoolean(False)
            else if GlobalObjectOf(Env, DelGO) and DelGO.HasOwn(DelName) then
            begin
              var DelOwn: TGpJsProperty;
              if DelGO.TryGetOwn(DelName, DelOwn) and (not DelOwn.Configurable) then
                Value := TGpJsValue.MakeBoolean(False)
              else
              begin
                DelGO.Delete(DelName);
                Value := TGpJsValue.MakeBoolean(True);
              end;
            end
            else
              Value := TGpJsValue.MakeBoolean(True);
            Exit(True);
          end;
        end;
        if (Op = 'typeof') and (Node.Children[0].Kind = gpJsNodeIdentifier) then
        begin
          if not ReadIdentifier(Env, Node.Children[0].Text, Arg, DelObj, True) then
            Exit(False);
          Value := TGpJsValue.MakeString(TypeOfValue(Arg));
          Exit(True);
        end;
        if not EvalNode(Node.Children[0], Env, Arg) then
          Exit(False);
        // 44.e: unary +, - and ~ go through ToNumeric (number hint);
        // unary + then rejects a BigInt numeric result.
        if (Op = '+') or (Op = '-') or (Op = '~') then
        begin
          var Numeric: TGpJsValue;
          if not JsToNumeric(Arg, Numeric) then
            Exit(False);
          if Op = '+' then
          begin
            if Numeric.IsBigInt then
              Exit(FailTypeError('Cannot convert a BigInt value to a number'));
            Value := TGpJsValue.MakeNumber(Numeric.Number);
          end
          else if Op = '-' then
          begin
            if Numeric.IsBigInt then
            begin
              if not GpJsBigIntNegate(Numeric, Value) then
                Exit(False);
            end
            else
              Value := TGpJsValue.MakeNumber(-Numeric.Number);
          end
          else
          begin
            if Numeric.IsBigInt then
            begin
              if not GpJsBigIntBitNot(Numeric, Value) then
                Exit(False);
            end
            else
              Value := TGpJsValue.MakeNumber(ToInt32(Numeric.Number) xor -1);
          end;
        end
        else if Op = '!' then
          Value := TGpJsValue.MakeBoolean(not Arg.ToBoolean)
        else if Op = 'void' then
          Value := TGpJsValue.MakeUndefined
        else if Op = 'typeof' then
        begin
          // Unresolvable identifiers were handled before evaluation
          // above; a resolvable operand evaluates normally here.
          TypeName := TypeOfValue(Arg);
          Value := TGpJsValue.MakeString(TypeName);
        end
        else if Op = 'delete' then
        begin
          if Node.Children[0].Kind = gpJsNodeIdentifier then
            Value := TGpJsValue.MakeBoolean(Env.Delete(Node.Children[0].Text))
          else
            Value := TGpJsValue.MakeBoolean(True);
        end
        else
          Exit(False);
      end;
    gpJsNodeBinary:
      begin
        Op := Node.Operator;
        if Op = '&&' then
        begin
          if not EvalNode(Node.Children[0], Env, Left) then
            Exit(False);
          if not Left.ToBoolean then
          begin
            Value := Left;
            Exit(True);
          end;
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          Value := Right;
          Exit(True);
        end;
        if Op = '||' then
        begin
          if not EvalNode(Node.Children[0], Env, Left) then
            Exit(False);
          if Left.ToBoolean then
          begin
            Value := Left;
            Exit(True);
          end;
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          Value := Right;
          Exit(True);
        end;
        if Op = '??' then
        begin
          if not EvalNode(Node.Children[0], Env, Left) then
            Exit(False);
          if not Left.IsNullish then
          begin
            Value := Left;
            Exit(True);
          end;
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          Value := Right;
          Exit(True);
        end;

        // 65.m: #name in obj evaluates only the right operand,
        // then brand-checks it.
        if (Op = 'in') and (Node.Children[0].Kind = gpJsNodePrivateName) then
        begin
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          var PrivHas := False;
          if not PrivateHasBrand(Env, Right, Node.Children[0], PrivHas) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean(PrivHas);
          Exit(True);
        end;

        if not EvalNode(Node.Children[0], Env, Left) then
          Exit(False);
        if not EvalNode(Node.Children[1], Env, Right) then
          Exit(False);

        if ApplyBinaryOp(Op, Left, Right, Value) then
        begin
          // arithmetic/bitwise handled above
        end
        else if Op = '===' then
          Value := TGpJsValue.MakeBoolean(StrictEqual(Left, Right))
        else if Op = '!==' then
          Value := TGpJsValue.MakeBoolean(not StrictEqual(Left, Right))
        else if Op = '==' then
        begin
          if not LooseEqual(Left, Right, B) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean(B);
        end
        else if Op = '!=' then
        begin
          if not LooseEqual(Left, Right, B) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean(not B);
        end
        else if (Op = '<') or (Op = '<=') or (Op = '>') or (Op = '>=') then
        begin
          B := False;
          // 44.a: Compare failure (Symbol operand) is a TypeError,
          // not a false result.
          if not Compare(Left, Right, Op, B) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean(B);
        end
        else if Op = 'in' then
        begin
          if not TryAsJsObject(Right, Ctor) then
            Exit(FailTypeError('Right-hand side of in must be an object'));
          if not JsToPropertyKey(Left, KeyVal) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean(Ctor.HasByKey(KeyVal));
          if GpJsHasPendingThrow then
            Exit(False);
        end
        else if Op = 'instanceof' then
          Exit(InstanceOf(Left, Right, Value))
        else
          Exit(False);
      end;
    gpJsNodeConditional:
      begin
        if not EvalNode(Node.Children[0], Env, Cond) then
          Exit(False);
        if Cond.ToBoolean then
        begin
          if not EvalNode(Node.Children[1], Env, ThenValue) then
            Exit(False);
          Value := ThenValue;
        end
        else
        begin
          if not EvalNode(Node.Children[2], Env, ElseValue) then
            Exit(False);
          Value := ElseValue;
        end;
      end;
    gpJsNodeCall:
      begin
        if not EvalChainNode(Node, Env, Value, AAllowCollection) then
          Exit(False);
      end;
    gpJsNodeNew:
      begin
        if not EvalNode(Node.Children[0], Env, CallFuncVal) then
          Exit(False);
        CallArgs := nil;
        for I := 1 to High(Node.Children) do
        begin
          if Node.Children[I].Kind = gpJsNodeSpread then
          begin
            if not EvalNode(Node.Children[I].Children[0], Env, CallArg) then
              Exit(False);
            if not CollectIterableValues(CallArg, Items) then
              Exit(False);
            for Idx := 0 to High(Items) do
            begin
              SetLength(CallArgs, Length(CallArgs) + 1);
              CallArgs[High(CallArgs)] := Items[Idx];
            end;
          end
          else
          begin
            if not EvalNode(Node.Children[I], Env, CallArg) then
              Exit(False);
            SetLength(CallArgs, Length(CallArgs) + 1);
            CallArgs[High(CallArgs)] := CallArg;
          end;
        end;
        if not TGpJsEvaluator.Construct(CallFuncVal, CallArgs, Value) then
          Exit(False);
      end;
    gpJsNodeObjectLiteral:
      begin
        LitObj := TGpJsObject.Create;
        // 44.f: ordinary literal objects inherit Object.prototype.
        var LitProto := ResolveCtorPrototype(Env, 'Object');
        if LitProto <> nil then
          LitObj.TrySetPrototype(LitProto);
        for I := 0 to High(Node.Children) do
        begin
          var Entry := Node.Children[I];
          if Entry.Kind = gpJsNodeSpread then
          begin
            if not EvalNode(Entry.Children[0], Env, LitVal) then
              Exit(False);
            if LitVal.IsNullish then
              Continue;
            if LitVal.IsString then
            begin
              var Text := LitVal.StringValue;
              for Idx := 1 to Length(Text) do
                LitObj.DefineOwnProperty(IntToStr(Idx - 1), TGpJsValue.MakeString(Text[Idx]),
                  True, True, True);
            end
            else if TryAsJsObject(LitVal, LitSrc) then
            begin
              var SpreadKeys := LitSrc.OwnKeys;
              if GpJsHasPendingThrow then
                Exit(False);
              for LitKeyVal in SpreadKeys do
              begin
                var Present := LitSrc.TryGetOwnByKey(LitKeyVal, LitProp);
                if GpJsHasPendingThrow then
                  Exit(False);
                if not Present or not LitProp.Enumerable then
                  Continue;
                if not LitSrc.TryGetByKey(LitKeyVal, LitVal) and GpJsHasPendingThrow then
                  Exit(False);
                LitObj.DefineOwnByKey(LitKeyVal, LitVal, True, True, True);
              end;
            end;
            Continue;
          end;
          // ObjectProperty: Children = [key, value-or-function]
          if Entry.Children[0].Kind = gpJsNodeComputedKey then
          begin
            if not EvalNode(Entry.Children[0].Children[0], Env, LitKeyVal) then
              Exit(False);
          end
          else
          begin
            if not EvalNode(Entry.Children[0], Env, LitKeyVal) then
              Exit(False);
          end;
          // 44.e: ToPropertyKey runs before the value is evaluated.
          if not JsToPropertyKey(LitKeyVal, LitKeyVal) then
            Exit(False);
          // 65.m: method/accessor functions take their name from
          // the property key (with get/set prefix).
          var ValueNode := Entry.Children[1];
          if (Entry.Text = 'method') or (Entry.Text = 'get') or
            (Entry.Text = 'set') then
          begin
            var ObjFuncName := '';
            if LitKeyVal.IsString then
              ObjFuncName := LitKeyVal.StringValue;
            if Entry.Text = 'get' then
              ObjFuncName := 'get ' + ObjFuncName
            else if Entry.Text = 'set' then
              ObjFuncName := 'set ' + ObjFuncName;
            ValueNode.Text := ObjFuncName;
          end;
           if not EvalNode(ValueNode, Env, LitVal) then
             Exit(False);
           if ((Entry.Text = 'method') or (Entry.Text = 'get') or (Entry.Text = 'set')) and
             TryAsJsFunction(LitVal, CallFunc) then
             CallFunc.SetHomePrototype(LitObj);
           if Entry.Text = 'prototype' then
          begin
            if LitVal.IsNull then
              LitObj.TrySetPrototype(nil)
            else if TryAsJsObject(LitVal, LitSrc) then
              LitObj.TrySetPrototype(LitSrc);
          end
          else if Entry.Text = 'get' then
            LitObj.DefineAccessorByKey(LitKeyVal, LitVal,
              TGpJsValue.MakeUndefined, True, True)
          else if Entry.Text = 'set' then
            LitObj.DefineAccessorByKey(LitKeyVal,
              TGpJsValue.MakeUndefined, LitVal, True, True)
          else
            LitObj.DefineOwnByKey(LitKeyVal, LitVal, True, True, True);
        end;
        Value := TGpJsValue.MakeObject(LitObj);
      end;
    gpJsNodeArrayLiteral:
      begin
        LitObj := TGpJsObject.Create;
        // 44.f: array literals carry the Array brand and inherit
        // Array.prototype (length remains a staged data property).
        LitObj.SetArrayBrand(True);
        var ArrProto := ResolveCtorPrototype(Env, 'Array');
        if ArrProto <> nil then
          LitObj.TrySetPrototype(ArrProto);
        Idx := 0;
        for I := 0 to High(Node.Children) do
        begin
          if Node.Children[I].Kind = gpJsNodeInvalid then
          begin
            Inc(Idx); // hole: no own property, length still advances
            Continue;
          end;
          if Node.Children[I].Kind = gpJsNodeSpread then
          begin
            if not EvalNode(Node.Children[I].Children[0], Env, LitVal) then
              Exit(False);
            if not CollectIterableValues(LitVal, Items) then
              Exit(False);
            for var J := 0 to High(Items) do
            begin
              LitObj.DefineOwnProperty(IntToStr(Idx), Items[J], True, True, True);
              Inc(Idx);
            end;
          end
          else
          begin
            if not EvalNode(Node.Children[I], Env, LitVal) then
              Exit(False);
            LitObj.DefineOwnProperty(IntToStr(Idx), LitVal, True, True, True);
            Inc(Idx);
          end;
        end;
        LitObj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Idx), True, False, False);
        Value := TGpJsValue.MakeObject(LitObj);
      end;
    gpJsNodeClassExpr:
      begin
        if not MakeClassObject(Node, Env, CallFunc) then
          Exit(False);
        Value := TGpJsValue.MakeObject(CallFunc);
      end;
    gpJsNodeSuper:
      begin
        if not Env.TryGet('__superProto', Value) then
          Value := TGpJsValue.MakeUndefined;
      end;
    gpJsNodeYield:
      begin
        var Gen := GCurrentGenerator;
        if Gen = nil then
          Exit(False);
        var YieldSrc: TGpJsValue := TGpJsValue.MakeUndefined;
        var SendVal: TGpJsValue;
        var Mode: Integer;
        if Length(Node.Children) > 0 then
        begin
          if not EvalNode(Node.Children[0], Env, YieldSrc) then
            Exit(False);
        end;
        if Node.Operator = '*' then
        begin
          if Gen.FRequests <> nil then
            Exit(YieldFromAsyncIterator(Env, YieldSrc, Value));
          // Iterator delegation (GeneratorYield): forward the
          // received completion (next/throw/return) into the inner
          // iterator per resume; done is read before value. Sources
          // without an iterator fall back to the staged snapshot.
          var Delegated := False;
          var IterObjD: IGpJsObject := nil;
          var IterValD: TGpJsValue;
          var IterFnValD: TGpJsValue;
          var IterFnD: TGpJsFunction;
          if TryAsJsObject(YieldSrc, YieldObj) then
          begin
            if YieldObj.TryGetByKey(GpJsWellKnownSymbol('iterator'), IterFnValD) and
              TryAsJsFunction(IterFnValD, IterFnD) then
            begin
              if not TGpJsEvaluator.CallFunction(IterFnD, YieldSrc, nil, IterValD) then
                Exit(False);
               if not TryAsJsObject(IterValD, IterObjD) then
                 Exit(FailTypeError('Iterator is not an object'));
               Delegated := True;
            end
            else if YieldObj.TryGet('next', CallFuncVal) and
              TryAsJsFunction(CallFuncVal, NextFunc) then
            begin
              IterObjD := YieldObj;
              IterValD := YieldSrc;
              Delegated := True;
            end;
          end;
          if Delegated then
          begin
            var ReceivedKind := 0; // 0 next, 1 throw, 2 return
            var ReceivedValue: TGpJsValue := TGpJsValue.MakeUndefined;
            var MethodValD, DoneValD: TGpJsValue;
            var MethodFnD: TGpJsFunction;
            var ResObjD: IGpJsObject;
            var ThrownD: TGpJsValue;
            var HasThrownD: Boolean;
            while True do
            begin
              if ReceivedKind = 1 then
              begin
                if not IterObjD.TryGet('throw', MethodValD) then
                begin
                  if GpJsHasPendingThrow then
                    Exit(False);
                  // No inner throw: close, then throw a TypeError.
                  CallIteratorReturn(IterObjD, ThrownD, HasThrownD);
                  if HasThrownD then
                  begin
                    GThrowPending := True;
                    GThrowValue := ThrownD;
                    Exit(False);
                  end;
                  Exit(FailTypeError('Iterator does not have a throw method'));
                end;
                if not TryAsJsFunction(MethodValD, MethodFnD) then
                begin
                  if MethodValD.IsUndefined then
                  begin
                    CallIteratorReturn(IterObjD, ThrownD, HasThrownD);
                    if HasThrownD then
                    begin
                      GThrowPending := True;
                      GThrowValue := ThrownD;
                      Exit(False);
                    end;
                    Exit(FailTypeError('Iterator does not have a throw method'));
                  end;
                  Exit(FailTypeError('Iterator throw is not callable'));
                end;
              end
              else if ReceivedKind = 2 then
              begin
                if not IterObjD.TryGet('return', MethodValD) then
                begin
                  if GpJsHasPendingThrow then
                    Exit(False);
                  GReturnPending := True;
                  GReturnValue := ReceivedValue;
                  Exit(False);
                end;
                if not TryAsJsFunction(MethodValD, MethodFnD) then
                begin
                  if MethodValD.IsUndefined then
                  begin
                    GReturnPending := True;
                    GReturnValue := ReceivedValue;
                    Exit(False);
                  end;
                  Exit(FailTypeError('Iterator return is not callable'));
                end;
              end
              else
              begin
                if (not IterObjD.TryGet('next', MethodValD)) or
                  (not TryAsJsFunction(MethodValD, MethodFnD)) then
                begin
                  if GpJsHasPendingThrow then
                    Exit(False);
                  Exit(FailTypeError('Iterator next is not callable'));
                end;
              end;
              if not TGpJsEvaluator.CallFunction(MethodFnD, IterValD,
                TArray<TGpJsValue>.Create(ReceivedValue), LitVal) then
                Exit(False);
              if not TryAsJsObject(LitVal, ResObjD) then
                Exit(FailTypeError('Iterator result is not an object'));
              if not ResObjD.TryGet('done', DoneValD) then
              begin
                if GpJsHasPendingThrow then
                  Exit(False);
                DoneValD := TGpJsValue.MakeUndefined;
              end;
              if DoneValD.ToBoolean then
              begin
                if not ResObjD.TryGet('value', LitKeyVal) then
                begin
                  if GpJsHasPendingThrow then
                    Exit(False);
                  LitKeyVal := TGpJsValue.MakeUndefined;
                end;
                if ReceivedKind = 2 then
                begin
                  // Inner return completed: forced generator return.
                  GReturnPending := True;
                  GReturnValue := LitKeyVal;
                  Exit(False);
                end;
                Value := LitKeyVal; // yield* result is the inner return value
                Break;
              end;
              // Not done: yield without reading value (the inner
              // result object becomes the outer result verbatim).
              if not Gen.SuspendResult(ResObjD, SendVal, Mode) then
                Exit(False);
              ReceivedValue := SendVal;
              ReceivedKind := Mode;
            end;
          end;
          if not Delegated then
          begin
            if not CollectIterableValues(YieldSrc, Items) then
              Exit(False);
            for I := 0 to High(Items) do
            begin
              if not Gen.Suspend(Items[I], SendVal, Mode) then
                Exit(False);
              if Mode = 1 then
              begin
                GThrowPending := True;
                GThrowValue := SendVal;
                Exit(False);
              end;
              if Mode = 2 then
              begin
                GReturnPending := True;
                GReturnValue := SendVal;
                Exit(False);
              end;
            end;
            Value := TGpJsValue.MakeUndefined;
          end;
        end
        else
        begin
          if not Gen.Suspend(YieldSrc, SendVal, Mode, True, AAllowCollection) then
            Exit(False);
          if Mode = 1 then
          begin
            GThrowPending := True;
            GThrowValue := SendVal;
            Exit(False);
          end;
          if Mode = 2 then
          begin
            GReturnPending := True;
            GReturnValue := SendVal;
            Exit(False);
          end;
          Value := SendVal;
        end;
      end;
    gpJsNodeAwait:
      begin
        if not EvalNode(Node.Children[0], Env, Value) then
          Exit(False);
        Exit(AwaitAsyncValue(Env, Value));
      end;
    gpJsNodeTemplateLiteral:
      begin
        KeyStr := '';
        if Length(Node.StringParts) > 0 then
          KeyStr := Node.StringParts[0];
        for I := 0 to High(Node.Children) do
        begin
          if not EvalNode(Node.Children[I], Env, LitVal) then
            Exit(False);
          // 44.e: template substitution is ToString after
          // ToPrimitive(string hint) — a Symbol result throws.
          var PrimVal: TGpJsValue;
          var PrimStr: string;
          if not JsToPrimitive(LitVal, gpJsHintString, PrimVal) then
            Exit(False);
          if not JsToString(PrimVal, PrimStr) then
            Exit(False);
          KeyStr := KeyStr + PrimStr;
          if I + 1 < Length(Node.StringParts) then
            KeyStr := KeyStr + Node.StringParts[I + 1];
        end;
        Value := TGpJsValue.MakeString(KeyStr);
      end;
    gpJsNodeTaggedTemplate:
      begin
        var TagNode := Node.Children[0];
        var TplNode := Node.Children[1];
        CallThis := TGpJsValue.MakeUndefined;
        if TagNode.Kind = gpJsNodeMember then
        begin
          if not EvalNode(TagNode.Children[0], Env, Left) then
            Exit(False);
          if IsPrivateMember(TagNode) then
          begin
            // 65.m: tagged templates on a private method/accessor.
            CallThis := Left;
            if not PrivateGetValue(Env, Left, TagNode.Children[1],
              CallFuncVal) then
              Exit(False);
          end
          else
          begin
          if not EvalNode(TagNode.Children[1], Env, KeyVal) then
            Exit(False);
          if not JsToPropertyKey(KeyVal, KeyVal) then
            Exit(False);
          if not TryAsJsObject(Left, DelObj) then
            Exit(False);
          CallThis := Left;
          if not DelObj.TryGetByKey(KeyVal, CallFuncVal) then
            CallFuncVal := TGpJsValue.MakeUndefined;
          end;
        end
        else if TagNode.Kind = gpJsNodeIdentifier then
        begin
          if not ReadIdentifier(Env, TagNode.Text, CallFuncVal, DelObj) then
            Exit(False);
          if DelObj <> nil then
            CallThis := TGpJsValue.MakeObject(DelObj);
        end
        else
        begin
          if not EvalNode(TagNode, Env, CallFuncVal) then
            Exit(False);
        end;
        // strings array (cooked parts) with .raw (raw parts)
        PartsArr := nil;
        for I := 0 to High(TplNode.StringParts) do
        begin
          SetLength(PartsArr, Length(PartsArr) + 1);
          PartsArr[High(PartsArr)] := TGpJsValue.MakeString(TplNode.StringParts[I]);
        end;
        LitObj := MakeArrayLike(PartsArr);
        PartsArr := nil;
        for I := 0 to High(TplNode.RawParts) do
        begin
          SetLength(PartsArr, Length(PartsArr) + 1);
          PartsArr[High(PartsArr)] := TGpJsValue.MakeString(TplNode.RawParts[I]);
        end;
        LitObj.DefineOwnProperty('raw',
          TGpJsValue.MakeObject(MakeArrayLike(PartsArr)), True, False, True);
        CallArgs := nil;
        SetLength(CallArgs, 1);
        CallArgs[0] := TGpJsValue.MakeObject(LitObj);
        for I := 0 to High(TplNode.Children) do
        begin
          if not EvalNode(TplNode.Children[I], Env, CallArg) then
            Exit(False);
          SetLength(CallArgs, Length(CallArgs) + 1);
          CallArgs[High(CallArgs)] := CallArg;
        end;
        if not TryAsJsFunction(CallFuncVal, CallFunc) then
          Exit(FailTypeError('Template tag is not callable'));
        if not TGpJsEvaluator.CallFunction(CallFunc, CallThis, CallArgs, Value) then
          Exit(False);
      end;
    gpJsNodeRegExpLiteral:
      begin
        var CompiledRe: TGpJsRegExp;
        if not TGpJsRegExp.TryCreate(Node.Text, Node.Operator, CompiledRe) then
          Exit(False);
        LitObj := TGpJsObject.Create;
        LitObj.SetInternalData(CompiledRe);
        var ReProto := GpJsCurrentIntrinsicPrototype('RegExp');
        if ReProto = nil then
          ReProto := ResolveCtorPrototype(Env, 'RegExp');
        if ReProto <> nil then
          LitObj.TrySetPrototype(ReProto);
        CompiledRe.LegacyRealm := GpJsRegExpRealm(ReProto);
        LitObj.DefineOwnProperty('lastIndex', TGpJsValue.MakeNumber(0), True, False, False);
        Value := TGpJsValue.MakeObject(LitObj);
      end;
    gpJsNodeMember:
      begin
        if not EvalChainNode(Node, Env, Value) then
          Exit(False);
      end;
    gpJsNodeAssign:
      begin
        if (Node.Children[0].Kind = gpJsNodeObjectPattern) or
          (Node.Children[0].Kind = gpJsNodeArrayPattern) then
        begin
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          if not BindPattern(Node.Children[0], Right, Env, True) then
            Exit(False);
          Value := Right;
        end
        else if Node.Operator = '' then
        begin
          if IsPrivateMember(Node.Children[0]) then
          begin
            // 65.m: private member target: base, then RHS, then
            // the brand-checked private write.
            if not EvalNode(Node.Children[0].Children[0], Env, Left) then
              Exit(False);
            if not EvalNode(Node.Children[1], Env, Right) then
              Exit(False);
            if not PrivateSetValue(Env, Left,
              Node.Children[0].Children[1], Right) then
              Exit(False);
            Value := Right;
          end
          else if Node.Children[0].Kind = gpJsNodeMember then
          begin
            // member target: eval object, key (44.e ToPropertyKey),
            // then RHS; set own property
            if not EvalNode(Node.Children[0].Children[0], Env, Left) then
              Exit(False);
            if not EvalNode(Node.Children[0].Children[1], Env, KeyVal) then
              Exit(False);
            if not JsToPropertyKey(KeyVal, KeyVal) then
              Exit(False);
            if not EvalNode(Node.Children[1], Env, Right) then
              Exit(False);
            // 44.f: assignment on a primitive base writes to a
            // discarded wrapper (sloppy no-op); nullish still fails.
            if Left.IsNullish then
            begin
              FailTypeError('Cannot set properties of null (setting a property)');
              Exit(False);
            end;
            if TryAsJsObject(Left, DelObj) then
            begin
              var TaIdx2: Int64;
              if TypedElementIndex(DelObj, KeyVal, TaIdx2) then
              begin
                var TaNum2: Double;
                if not JsToNumber(Right, TaNum2) then
                  Exit(False);
                DelObj.TypedArraySetNumber(TaIdx2, TaNum2);
              end
              else if Node.Children[0].Children[0].Kind = gpJsNodeSuper then
              begin
                Env.TryGet('this', Arg);
                if not CheckSetResult(DelObj.SetWithReceiver(KeyVal, Right, Arg), KeyVal) then
                  Exit(False);
              end
              else if not CheckSetResult(DelObj.SetByKey(KeyVal, Right), KeyVal) then
                Exit(False);
            end
            else if not CheckSetResult(SetPrimitiveProperty(Env, Left, KeyVal, Right), KeyVal) then
              Exit(False);
            Value := Right;
          end
          else
          begin
            // identifier target: PutValue via AssignIdentifier
            // (const TypeError; unresolvable strict ReferenceError /
            // sloppy global creation)
            if not ResolveWithBinding(Env, Node.Children[0].Text, DelObj) then
              Exit(False);
            if not EvalNode(Node.Children[1], Env, Right) then
              Exit(False);
            if not AssignIdentifier(Env, Node.Children[0].Text, Right, DelObj) then
              Exit(False);
            Value := Right;
          end;
        end
        else
        begin
          // 43.d compound (+=, **=, <<=, ...) and logical (&&=, ||=, ??=)
          // assignment: read target once, maybe short-circuit, else
          // evaluate RHS, combine, write back.
          var IsMemberTarget := Node.Children[0].Kind = gpJsNodeMember;
          var IsLogical := (Node.Operator = '&&=') or (Node.Operator = '||=') or
            (Node.Operator = '??=');
          var CurVal, NewVal: TGpJsValue;
          var DoWrite := True;
          if IsMemberTarget then
          begin
            if IsPrivateMember(Node.Children[0]) then
            begin
              if not EvalNode(Node.Children[0].Children[0], Env, Left) then
                Exit(False);
              if not PrivateGetValue(Env, Left,
                Node.Children[0].Children[1], CurVal) then
                Exit(False);
            end
            else
            begin
            if not EvalNode(Node.Children[0].Children[0], Env, Left) then
              Exit(False);
             if not EvalNode(Node.Children[0].Children[1], Env, KeyVal) then
               Exit(False);
             if Left.IsNullish then
               Exit(GpJsTypeError('Cannot read properties of ' + Left.ToJsString));
             if not JsToPropertyKey(KeyVal, KeyVal) then
              Exit(False);
            if not TryAsJsObject(Left, DelObj) then
              Exit(False);
            var TaIdxC: Int64;
            var TaNumC: Double;
            if TypedElementIndex(DelObj, KeyVal, TaIdxC) then
            begin
              if DelObj.TypedArrayGetNumber(TaIdxC, TaNumC) then
                CurVal := TGpJsValue.MakeNumber(TaNumC)
              else
                CurVal := TGpJsValue.MakeUndefined;
            end
            else if not DelObj.TryGetByKey(KeyVal, CurVal) then
            begin
              if GpJsHasPendingThrow then
                Exit(False);
              CurVal := TGpJsValue.MakeUndefined;
            end;
            end;
          end
          else
          begin
            // compound/logical assignment reads the target first:
            // an unresolvable name is a ReferenceError even in
            // sloppy code (no global is created by the read).
            if not ReadIdentifier(Env, Node.Children[0].Text, CurVal, DelObj) then
              Exit(False);
          end;
          if Node.Operator = '&&=' then
            DoWrite := CurVal.ToBoolean
          else if Node.Operator = '||=' then
            DoWrite := not CurVal.ToBoolean
          else if Node.Operator = '??=' then
            DoWrite := CurVal.IsNullish;
          if not DoWrite then
          begin
            Value := CurVal;
          end
          else
          begin
            var RightNode := Node.Children[1];
            if IsLogical and (Node.Children[0].Kind = gpJsNodeIdentifier) then
              RightNode := WithInferredName(RightNode, Node.Children[0].Text);
            if not EvalNode(RightNode, Env, Right) then
              Exit(False);
            if IsLogical then
              NewVal := Right
            else if not ApplyBinaryOp(Copy(Node.Operator, 1, Length(Node.Operator) - 1),
              CurVal, Right, NewVal) then
              Exit(False);
            if IsMemberTarget then
            begin
              if IsPrivateMember(Node.Children[0]) then
              begin
                if not PrivateSetValue(Env, Left,
                  Node.Children[0].Children[1], NewVal) then
                  Exit(False);
              end
              else
              begin
              var TaIdxW: Int64;
              if TypedElementIndex(DelObj, KeyVal, TaIdxW) then
              begin
                var TaNumW: Double;
                if not JsToNumber(NewVal, TaNumW) then
                  Exit(False);
                DelObj.TypedArraySetNumber(TaIdxW, TaNumW);
              end
              else if not CheckSetResult(DelObj.SetByKey(KeyVal, NewVal), KeyVal) then
                Exit(False);
              end;
            end
            else if not AssignIdentifier(Env, Node.Children[0].Text, NewVal, DelObj) then
              Exit(False);
            Value := NewVal;
          end;
        end;
      end;
    gpJsNodeUpdate:
      begin
        // 43.d ++/--: read once (base/key evaluated once for members),
        // numeric increment, write back; prefix yields the new value,
        // postfix the old numeric value.
        var Target := Node.Children[0];
        var CurVal2, NewNum: Double;
        var IsMemberU := Target.Kind = gpJsNodeMember;
        if IsMemberU then
        begin
          if IsPrivateMember(Target) then
          begin
            if not EvalNode(Target.Children[0], Env, Left) then
              Exit(False);
            if not PrivateGetValue(Env, Left, Target.Children[1], Arg) then
              Exit(False);
          end
          else
          begin
          if not EvalNode(Target.Children[0], Env, Left) then
            Exit(False);
          if not EvalNode(Target.Children[1], Env, KeyVal) then
            Exit(False);
          if not JsToPropertyKey(KeyVal, KeyVal) then
            Exit(False);
          if not TryAsJsObject(Left, DelObj) then
            Exit(False);
          var TaIdxU: Int64;
          var TaNumU: Double;
          if TypedElementIndex(DelObj, KeyVal, TaIdxU) then
          begin
            if DelObj.TypedArrayGetNumber(TaIdxU, TaNumU) then
              Arg := TGpJsValue.MakeNumber(TaNumU)
            else
              Arg := TGpJsValue.MakeUndefined;
          end
          else if not DelObj.TryGetByKey(KeyVal, Arg) then
          begin
            if GpJsHasPendingThrow then
              Exit(False);
            Arg := TGpJsValue.MakeUndefined;
          end;
          end;
        end
        else
        begin
          if not ReadIdentifier(Env, Target.Text, Arg, DelObj) then
            Exit(False);
        end;
        // 44.e: update converts the old value through ToNumeric
        // (object valueOf/toString included); a Symbol result fails.
        var OldNumeric: TGpJsValue;
        if not JsToNumeric(Arg, OldNumeric) then
          Exit(False);
        Arg := OldNumeric;
        if Arg.IsBigInt then
        begin
          // 44.a: ++/-- on BigInt stays BigInt (prefix: new, postfix: old).
          var NewBig: TGpJsValue;
          var OneBig := TGpJsValue.MakeBigInt64(1);
          if Node.Operator = '++' then
          begin
            if not GpJsBigIntAdd(Arg, OneBig, NewBig) then
              Exit(False);
          end
          else if not GpJsBigIntSub(Arg, OneBig, NewBig) then
            Exit(False);
          if IsMemberU then
          begin
            if IsPrivateMember(Target) then
            begin
              if not PrivateSetValue(Env, Left, Target.Children[1], NewBig) then
                Exit(False);
            end
            else if not CheckSetResult(DelObj.SetByKey(KeyVal, NewBig), KeyVal) then
              Exit(False);
          end
          else if not AssignIdentifier(Env, Target.Text, NewBig, DelObj) then
            Exit(False);
          if Node.Text = 'prefix' then
            Value := NewBig
          else
            Value := Arg;
        end
        else
        begin
          CurVal2 := Arg.ToNumber;
          if Node.Operator = '++' then
            NewNum := CurVal2 + 1
          else
            NewNum := CurVal2 - 1;
          if IsMemberU then
          begin
            if IsPrivateMember(Target) then
            begin
              if not PrivateSetValue(Env, Left, Target.Children[1],
                TGpJsValue.MakeNumber(NewNum)) then
                Exit(False);
            end
            else
            begin
              var TaIdxW2: Int64;
              if TypedElementIndex(DelObj, KeyVal, TaIdxW2) then
                DelObj.TypedArraySetNumber(TaIdxW2, NewNum)
              else if not CheckSetResult(DelObj.SetByKey(KeyVal,
                TGpJsValue.MakeNumber(NewNum)), KeyVal) then
                Exit(False);
            end;
          end
          else if not AssignIdentifier(Env, Target.Text, TGpJsValue.MakeNumber(NewNum), DelObj) then
            Exit(False);
          if Node.Text = 'prefix' then
            Value := TGpJsValue.MakeNumber(NewNum)
          else
            Value := TGpJsValue.MakeNumber(CurVal2);
        end;
      end;
    gpJsNodeSequence:
      begin
        N := Length(Node.Children);
        if N = 0 then
        begin
          Value := TGpJsValue.MakeUndefined;
          Exit(True);
        end;
        for I := 0 to N - 1 do
        begin
          if not EvalNode(Node.Children[I], Env, Last) then
            Exit(False);
        end;
        Value := Last;
      end;
  else
    Exit(False);
  end;
  Result := True;
end;

// ---------- 43.a statement execution (completion records) ----------

function ExecLoop(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  const ALabel: string; out Completion: TGpJsCompletion;
  const AAllowCollection: Boolean): Boolean; forward;

function ThrowString(const AMessage: string): TGpJsCompletion;
begin
  Result := TGpJsCompletion.Throw(TGpJsValue.MakeString(AMessage));
end;

// Evaluate an expression into a completion: failure becomes a Throw
// completion carrying a staged string error value (no Error objects yet).
function EvalToCompletion(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Completion: TGpJsCompletion; const AAllowCollection: Boolean = False): Boolean;
var
  V: TGpJsValue;
  Ok: Boolean;
begin
  V := TGpJsValue.MakeUndefined;
  try
    Ok := EvalNode(Node, Env, V, AAllowCollection);
  except
    Ok := False;
  end;
  // Deadline expiry must not become a (catchable) Throw completion:
  // propagate the infrastructure failure so try/catch unwinds.
  if ExecutionDeadlineExpired then
  begin
    Result := False;
    Exit;
  end;
  if Ok then
    Completion := TGpJsCompletion.Normal(V)
  else if GReturnPending then
  begin
    // 43.f.x: generator return() resumed at a yield point.
    Completion := TGpJsCompletion.Return(GReturnValue);
    GReturnPending := False;
    GReturnValue := TGpJsValue.MakeUndefined; // release the injected value
  end
  else if GThrowPending then
  begin
    Completion := TGpJsCompletion.Throw(GThrowValue);
    GThrowPending := False;
    GThrowValue := TGpJsValue.MakeUndefined; // release the thrown value
  end
  else if GpJsTakePendingThrow(V) then
  begin
    // 44.g: conversion/native/call failures carry their thrown
    // value (identity preserved) through completions.
    Completion := TGpJsCompletion.Throw(V);
  end
  else
    Completion := ThrowString('Unsupported AST node or operator');
  Result := True;
end;

procedure CollectBoundNames(const Pattern: TGpJsNode;
  const Names: TDictionary<string, Boolean>); forward;

procedure PredeclareLexicals(const Children: TArray<TGpJsNode>; const Env: IGpJsEnvironment);
begin
  var Names: TDictionary<string, Boolean> := nil;
  try
    for var Stmt in Children do
    begin
      if (Stmt.Kind <> gpJsNodeClassDecl) and
        ((Stmt.Kind <> gpJsNodeVarDecl) or (Stmt.Text = 'var')) then
        Continue;
      if Names = nil then
        Names := TDictionary<string, Boolean>.Create;
      if Stmt.Kind = gpJsNodeClassDecl then
        Names.AddOrSetValue(Stmt.Text, True)
      else
        for var Decl in Stmt.Children do
          if Decl.Text <> '' then
            Names.AddOrSetValue(Decl.Text, True)
          else
            CollectBoundNames(Decl.Children[0], Names);
    end;
    if Names <> nil then
      for var Name in Names.Keys do
      begin
        Env.Define(Name, TGpJsValue.MakeUndefined);
        Env.Define('#tdz:' + Name, TGpJsValue.MakeBoolean(True));
      end;
  finally
    Names.Free;
  end;
end;

function ExecStmtList(const Children: TArray<TGpJsNode>; const Env: IGpJsEnvironment;
  out Completion: TGpJsCompletion; const AVarEnv: IGpJsEnvironment = nil;
  const AInstantiated: Boolean = False; const AAllowCollection: Boolean = False): Boolean;
var
  I: Integer;
  C: TGpJsCompletion;
  CompletionRoot: TJsTemporaryRoot;
begin
  Completion := TGpJsCompletion.Empty;
  Result := True;
  if not AInstantiated then
  begin
    PredeclareLexicals(Children, Env);
    // Function declarations hoist within the list (program/block level).
    for I := 0 to High(Children) do
      if Children[I].Kind = gpJsNodeFunctionDecl then
        if not ExecStmt(Children[I], Env, C) then
          Exit(False);
  end;
  for I := 0 to High(Children) do
  begin
    if Children[I].Kind = gpJsNodeFunctionDecl then
      Continue;
    if AAllowCollection then
    begin
      var Heap := GpJsCurrentGCHeap;
      CompletionRoot.Pin(Heap, Completion.Value);
      Heap.CollectIfNeeded;
    end;
    if not ExecStmt(Children[I], Env, C, AVarEnv, AAllowCollection) then
    begin
      Result := False;
      Exit;
    end;
    if C.Kind <> gpJsCompletionNormal then
    begin
      if not C.HasValue and Completion.HasValue then
      begin
        C.HasValue := True;
        C.Value := Completion.Value;
      end;
      Completion := C;
      Exit;
    end;
    // Declarations have empty completion; expression statements,
    // blocks, loops and labels can propagate a value.
    case Children[I].Kind of
      gpJsNodeVarDecl, gpJsNodeClassDecl,
      gpJsNodeImport, gpJsNodeExport:
        C.HasValue := False;
    end;
    if C.HasValue then
      Completion := C;
  end;
end;

function IsLoopKind(const AK: TGpJsNodeKind): Boolean;
begin
  Result := (AK = gpJsNodeWhile) or (AK = gpJsNodeDoWhile) or (AK = gpJsNodeFor) or
    (AK = gpJsNodeForIn) or (AK = gpJsNodeForOf);
end;

function ConsumesBreak(const C: TGpJsCompletion; const ALabel: string): Boolean; inline;
begin
  Result := (C.Kind = gpJsCompletionBreak) and ((C.LabelName = '') or (C.LabelName = ALabel));
end;

function ConsumesContinue(const C: TGpJsCompletion; const ALabel: string): Boolean; inline;
begin
  Result := (C.Kind = gpJsCompletionContinue) and ((C.LabelName = '') or (C.LabelName = ALabel));
end;

function ReadPatternTarget(const ATarget: TGpJsNode; const Env: IGpJsEnvironment;
  out ABase, AKey: TGpJsValue): Boolean;
begin
  Result := EvalNode(ATarget.Children[0], Env, ABase);
  if Result and not IsPrivateMember(ATarget) then
    Result := EvalNode(ATarget.Children[1], Env, AKey) and JsToPropertyKey(AKey, AKey);
end;

function WritePatternTarget(const ATarget: TGpJsNode; const Env: IGpJsEnvironment;
  const ABase, AKey, AValue: TGpJsValue): Boolean;
begin
  if IsPrivateMember(ATarget) then
    Exit(PrivateSetValue(Env, ABase, ATarget.Children[1], AValue));
  if ABase.IsNullish then
    Exit(FailTypeError('Cannot set properties of null or undefined'));
  var Obj: IGpJsObject;
  if TryAsJsObject(ABase, Obj) then
    Result := CheckSetResult(Obj.SetByKey(AKey, AValue), AKey)
  else
    Result := CheckSetResult(SetPrimitiveProperty(Env, ABase, AKey, AValue), AKey);
end;

// 43.f: bind a destructuring pattern target to a source value.
// AIsAssign selects Env.Assign (assignment destructuring) vs Define
// (declaration destructuring; const-ness is handled by callers via
// fresh per-iteration envs for declarations in for heads).
function BindPattern(const Target: TGpJsNode; const ASrc: TGpJsValue;
  const Env: IGpJsEnvironment; const AIsAssign: Boolean;
  const AIsConst: Boolean): Boolean;
var
  I: Integer;
  Entry, KeyNode: TGpJsNode;
  Obj: IGpJsObject;
  Val, KeyVal: TGpJsValue;
  Handled: TArray<TGpJsValue>;
  Items: TArray<TgPJsValue>;
  RestObj: IGpJsObject;
  Prop: TGpJsProperty;
  SliceVals: TArray<TGpJsValue>;
begin
  Result := False;
  case Target.Kind of
    gpJsNodeIdentifier:
      begin
        if AIsAssign then
          Result := AssignIdentifier(Env, Target.Text, ASrc)
        else if AIsConst then
        begin
          Env.DefineConst(Target.Text, ASrc);
          Env.Delete('#tdz:' + Target.Text);
          Result := True;
        end
        else
        begin
          Env.Define(Target.Text, ASrc);
          Env.Delete('#tdz:' + Target.Text);
          Result := True;
        end;
      end;
    gpJsNodeMember:
      begin
        Result := ReadPatternTarget(Target, Env, Val, KeyVal) and
          WritePatternTarget(Target, Env, Val, KeyVal, ASrc);
      end;
    gpJsNodeWithDefault:
      begin
        Val := ASrc;
        if Val.IsUndefined then
        begin
          var Init := Target.Children[1];
          if Target.Children[0].Kind = gpJsNodeIdentifier then
            Init := WithInferredName(Init, Target.Children[0].Text);
          if not EvalNode(Init, Env, Val) then
            Exit;
        end;
        Result := BindPattern(Target.Children[0], Val, Env, AIsAssign, AIsConst);
      end;
    gpJsNodeObjectPattern:
      begin
        if ASrc.IsNullish then
          Exit(FailTypeError('Cannot destructure null or undefined'));
        if not TryAsJsObject(ASrc, Obj) then
        begin
          Obj := TGpJsObject.Create;
          Obj.TrySetPrototype(PrimitivePrototype(Env, ASrc));
          Obj.SetInternalValue(ASrc);
          if ASrc.IsString then
          begin
            var Text := ASrc.StringValue;
            Obj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Length(Text)), False, False, False);
            for var J := 1 to Length(Text) do
              Obj.DefineOwnProperty(IntToStr(J - 1), TGpJsValue.MakeString(Text[J]),
                False, True, False);
          end;
        end;
        Handled := nil;
        for I := 0 to High(Target.Children) do
        begin
          Entry := Target.Children[I];
          if Entry.Text = 'rest' then
          begin
            var MemberTarget := AIsAssign and (Entry.Children[0].Kind = gpJsNodeMember);
            var MemberBase, MemberKey: TGpJsValue;
            if MemberTarget and not ReadPatternTarget(Entry.Children[0], Env, MemberBase, MemberKey) then
              Exit;
            RestObj := TGpJsObject.Create;
            RestObj.TrySetPrototype(ResolveCtorPrototype(Env, 'Object'));
            var Keys := Obj.OwnKeys;
            if GpJsHasPendingThrow then
              Exit;
            for var RestKey in Keys do
            begin
              var Seen := False;
              for var Excluded in Handled do
                if StrictEqual(Excluded, RestKey) then
                begin
                  Seen := True;
                  Break;
                end;
              if Seen then
                Continue;
              var Present := Obj.TryGetOwnByKey(RestKey, Prop);
              if GpJsHasPendingThrow then
                Exit;
              if not Present or not Prop.Enumerable then
                Continue;
              Obj.TryGetByKey(RestKey, Val);
              if GpJsHasPendingThrow then
                Exit;
              RestObj.DefineOwnByKey(RestKey, Val, True, True, True);
            end;
            Val := TGpJsValue.MakeObject(RestObj);
            if MemberTarget then
            begin
              if not WritePatternTarget(Entry.Children[0], Env, MemberBase, MemberKey, Val) then
                Exit;
            end
            else if not BindPattern(Entry.Children[0], Val, Env, AIsAssign, AIsConst) then
              Exit;
            Continue;
          end;
          KeyNode := Entry.Children[0];
          if KeyNode.Kind = gpJsNodeComputedKey then
          begin
            if not EvalNode(KeyNode.Children[0], Env, KeyVal) then
              Exit;
          end
          else if not EvalNode(KeyNode, Env, KeyVal) then
            Exit;
          if not JsToPropertyKey(KeyVal, KeyVal) then
            Exit;
          SetLength(Handled, Length(Handled) + 1);
          Handled[High(Handled)] := KeyVal;
          var MemberTarget := AIsAssign and (Entry.Children[1].Kind = gpJsNodeMember);
          var MemberBase, MemberKey: TGpJsValue;
          if MemberTarget and not ReadPatternTarget(Entry.Children[1], Env, MemberBase, MemberKey) then
            Exit;
          if not Obj.TryGetByKey(KeyVal, Val) then
          begin
            if GpJsHasPendingThrow then
              Exit;
            Val := TGpJsValue.MakeUndefined;
          end;
          if (Length(Entry.Children) > 2) and Val.IsUndefined then
          begin
            var Init := Entry.Children[2];
            if Entry.Children[1].Kind = gpJsNodeIdentifier then
              Init := WithInferredName(Init, Entry.Children[1].Text);
            if not EvalNode(Init, Env, Val) then
              Exit;
          end;
          if MemberTarget then
          begin
            if not WritePatternTarget(Entry.Children[1], Env, MemberBase, MemberKey, Val) then
              Exit;
          end
          else if not BindPattern(Entry.Children[1], Val, Env, AIsAssign, AIsConst) then
            Exit;
        end;
        Result := True;
      end;
    gpJsNodeArrayPattern:
      begin
        if ASrc.IsNullish then
          Exit(FailTypeError('Cannot destructure null or undefined'));
         // Bind each element before stepping again, and close an unfinished iterator.
         var IterObjB: IGpJsObject := nil;
         var IterValB, IterFnValB: TGpJsValue;
         var IterFnB: TGpJsFunction;
         var StreamB := False;
         if not TryAsJsObject(ASrc, Obj) then
           Obj := PrimitivePrototype(Env, ASrc);
         if Obj <> nil then
         begin
           Obj.GetWithReceiver(GpJsWellKnownSymbol('iterator'), ASrc, IterFnValB);
           if GpJsHasPendingThrow then
             Exit;
           if TryAsJsFunction(IterFnValB, IterFnB) then
           begin
             if not TGpJsEvaluator.CallFunction(IterFnB, ASrc, nil, IterValB) then
               Exit;
             if not TryAsJsObject(IterValB, IterObjB) then
               Exit(FailTypeError('Iterator is not an object'));
             StreamB := True;
           end
           else if not IterFnValB.IsNullish or (IntrinsicPrototype(Env.Scope, 'Array') <> nil) then
             Exit(FailTypeError('Destructuring source is not iterable'));
         end;
        if StreamB then
        begin
          var DoneB := False;
           var NextValB, StepValB, DoneValB, ItemValB: TGpJsValue;
           var NextFnB: TGpJsFunction;
           var StepObjB: IGpJsObject;
           IterObjB.TryGet('next', NextValB);
           if GpJsHasPendingThrow then
             Exit;
           for I := 0 to High(Target.Children) do
           begin
             var Element := Target.Children[I];
             var IsRest := Element.Kind = gpJsNodeSpread;
             var HasDefault := Element.Kind = gpJsNodeWithDefault;
             if IsRest or HasDefault then
               Element := Element.Children[0];
             var MemberTarget := AIsAssign and (Element.Kind = gpJsNodeMember);
             var MemberBase, MemberKey: TGpJsValue;
             if MemberTarget and not ReadPatternTarget(Element, Env, MemberBase, MemberKey) then
             begin
               if not DoneB then
                 CloseIteratorPreservingPending(IterObjB);
               Exit;
             end;
             if IsRest then
            begin
              SliceVals := nil;
              while not DoneB do
              begin
                 if not TryAsJsFunction(NextValB, NextFnB) then
                   Exit(FailTypeError('Iterator next is not callable'));
                 if not TGpJsEvaluator.CallFunction(NextFnB, IterValB, nil, StepValB) then
                  Exit(False);
                if not TryAsJsObject(StepValB, StepObjB) then
                  Exit(FailTypeError('Iterator result is not an object'));
                if not StepObjB.TryGet('done', DoneValB) then
                begin
                  if GpJsHasPendingThrow then
                    Exit(False);
                  DoneValB := TGpJsValue.MakeUndefined;
                end;
                if DoneValB.ToBoolean then
                begin
                  DoneB := True;
                  Break;
                end;
                if not StepObjB.TryGet('value', ItemValB) then
                begin
                   if GpJsHasPendingThrow then
                     Exit(False);
                  ItemValB := TGpJsValue.MakeUndefined;
                end;
                SetLength(SliceVals, Length(SliceVals) + 1);
                SliceVals[High(SliceVals)] := ItemValB;
              end;
               Val := MakeRestArray(SliceVals, Env);
               if MemberTarget then
               begin
                 if not WritePatternTarget(Element, Env, MemberBase, MemberKey, Val) then
                   Exit;
               end
               else if not BindPattern(Element, Val, Env, AIsAssign, AIsConst) then
                 Exit;
              Break;
            end;
            Val := TGpJsValue.MakeUndefined;
            if not DoneB then
            begin
               if not TryAsJsFunction(NextValB, NextFnB) then
                 Exit(FailTypeError('Iterator next is not callable'));
               if not TGpJsEvaluator.CallFunction(NextFnB, IterValB, nil, StepValB) then
                Exit(False);
              if not TryAsJsObject(StepValB, StepObjB) then
                Exit(FailTypeError('Iterator result is not an object'));
              if not StepObjB.TryGet('done', DoneValB) then
              begin
                if GpJsHasPendingThrow then
                  Exit(False);
                DoneValB := TGpJsValue.MakeUndefined;
              end;
              if DoneValB.ToBoolean then
                DoneB := True
               else if Target.Children[I].Kind <> gpJsNodeInvalid then
              begin
                if not StepObjB.TryGet('value', ItemValB) then
                begin
                   if GpJsHasPendingThrow then
                     Exit(False);
                  ItemValB := TGpJsValue.MakeUndefined;
                end;
                Val := ItemValB;
              end;
            end;
             if Element.Kind <> gpJsNodeInvalid then
             begin
               var Bound: Boolean;
               if MemberTarget then
               begin
                 Bound := not HasDefault or not Val.IsUndefined or
                   EvalNode(Target.Children[I].Children[1], Env, Val);
                 if Bound then
                   Bound := WritePatternTarget(Element, Env, MemberBase, MemberKey, Val);
               end
               else
                 Bound := BindPattern(Target.Children[I], Val, Env, AIsAssign, AIsConst);
               if not Bound then
              begin
                if not DoneB then
                  CloseIteratorPreservingPending(IterObjB);
                Exit;
              end;
            end;
          end;
           if not DoneB then
             CloseIteratorPreservingPending(IterObjB);
           Result := not GpJsHasPendingThrow;
        end
        else
        begin
          if not CollectIterableValues(ASrc, Items) then
            Exit;
          for I := 0 to High(Target.Children) do
          begin
            if Target.Children[I].Kind = gpJsNodeInvalid then
              Continue;
            if Target.Children[I].Kind = gpJsNodeSpread then
            begin
              SliceVals := nil;
              for var J := I to High(Items) do
              begin
                SetLength(SliceVals, Length(SliceVals) + 1);
                SliceVals[High(SliceVals)] := Items[J];
              end;
              if not BindPattern(Target.Children[I].Children[0],
                 MakeRestArray(SliceVals, Env), Env, AIsAssign, AIsConst) then
                Exit;
              Break;
            end;
            if I <= High(Items) then
              Val := Items[I]
            else
              Val := TGpJsValue.MakeUndefined;
            if not BindPattern(Target.Children[I], Val, Env, AIsAssign, AIsConst) then
              Exit;
          end;
          Result := True;
        end;
      end;
  else
    Result := False;
  end;
end;

// Bound names of a declaration pattern (destructuring targets).
procedure CollectBoundNames(const Pattern: TGpJsNode;
  const Names: TDictionary<string, Boolean>);
var
  Child: TGpJsNode;
begin
  case Pattern.Kind of
    gpJsNodeIdentifier:
      Names.AddOrSetValue(Pattern.Text, True);
    gpJsNodeObjectPattern:
      for Child in Pattern.Children do
        if (Child.Kind = gpJsNodePatternProperty) and
          (Length(Child.Children) > 0) then
          CollectBoundNames(Child.Children[Ord(Child.Text <> 'rest')], Names);
    gpJsNodeArrayPattern:
      for Child in Pattern.Children do
        CollectBoundNames(Child, Names);
    gpJsNodeWithDefault:
      if Length(Pattern.Children) > 0 then
        CollectBoundNames(Pattern.Children[0], Names);
    gpJsNodeSpread:
      if Length(Pattern.Children) > 0 then
        CollectBoundNames(Pattern.Children[0], Names);
  end;
end;

// Every `var`-declared name in a body, excluding nested function
// and class bodies (their vars belong to their own scopes).
procedure CollectVarNames(const Node: TGpJsNode;
  const Names: TDictionary<string, Boolean>);
var
  Child, Decl: TGpJsNode;
begin
  if (Node.Kind = gpJsNodeFunction) or (Node.Kind = gpJsNodeFunctionDecl) or
    (Node.Kind = gpJsNodeClassDecl) or (Node.Kind = gpJsNodeClassExpr) then
    Exit;
  if (Node.Kind = gpJsNodeVarDecl) and (Node.Text = 'var') then
    for Decl in Node.Children do
      if Decl.Text <> '' then
        Names.AddOrSetValue(Decl.Text, True)
      else if Length(Decl.Children) > 0 then
        CollectBoundNames(Decl.Children[0], Names);
  for Child in Node.Children do
    CollectVarNames(Child, Names);
end;

// Var hoisting: instantiate every var binding of the body as
// undefined before its first statement runs (skipping names the
// environment already binds locally, e.g. parameters).
procedure HoistVarNames(const Body: TGpJsNode;
  const Env: IGpJsEnvironment);
var
  Names: TDictionary<string, Boolean>;
  Name: string;
  Dummy: TGpJsValue;
  GO: IGpJsObject;
begin
  if Env = nil then
    Exit;
  Env.Scope.MarkVariableScope;
  Names := TDictionary<string, Boolean>.Create;
  try
    CollectVarNames(Body, Names);
    for Name in Names.Keys do
      if not Env.TryGetLocal(Name, Dummy) then
      begin
        // 65.k: a program-level var whose name is already an own
        // property of the global object reuses that binding; a
        // fresh scope binding would shadow its value.
        if (Body.Kind = gpJsNodeProgram) and IsGlobalProgramEnv(Env) and
          GlobalObjectOf(Env, GO) and
          GO.HasOwn(Name) then
          Continue;
        Env.Define(Name, TGpJsValue.MakeUndefined);
        if Body.Kind = gpJsNodeProgram then
        begin
          SyncGlobalVar(Env, Name, TGpJsValue.MakeUndefined);
          if GDirectEvalActive and (Env.Scope <> nil) then
            Env.Scope.MarkEvalGlobalVar(Name);
        end;
      end;
  finally
    Names.Free;
  end;
end;

// 65.k: lexical binding in the declarative scopes above the global
// scope (let/const/class bindings are marked; var/function bindings
// are global-var marked, eval-introduced ones eval-marked).
function ScopeHasLexical(const Env: IGpJsEnvironment;
  const AName: string): Boolean;
var
  S: IGpJsScope;
  Dummy: TGpJsValue;
begin
  Result := False;
  if Env = nil then
    Exit;
  S := Env.Scope;
  while (S <> nil) and not S.TryGetLocal('globalThis', Dummy) do
  begin
    if S.TryGetLocal(AName, Dummy) and (not S.IsGlobalVarMarked(AName)) and
      (not S.IsEvalGlobalVar(AName)) then
      Exit(True);
    S := S.Parent;
  end;
end;

function ScopeHasEvalGlobalVar(const Env: IGpJsEnvironment;
  const AName: string): Boolean;
var
  S: IGpJsScope;
begin
  Result := False;
  if Env = nil then
    Exit;
  S := Env.Scope;
  while S <> nil do
  begin
    if S.IsEvalGlobalVar(AName) then
      Exit(True);
    S := S.Parent;
  end;
end;

class function TGpJsEvaluator.ValidateGlobalDeclaration(
  const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out AErrorClass, AErrorMessage: string): Boolean;
var
  VarNames, FuncNames, LexNames: TDictionary<string, Boolean>;
  Child, Decl: TGpJsNode;
  GO: IGpJsObject;
  Prop: TGpJsProperty;
  Name: string;
begin
  Result := True;
  AErrorClass := '';
  AErrorMessage := '';
  VarNames := TDictionary<string, Boolean>.Create;
  FuncNames := TDictionary<string, Boolean>.Create;
  LexNames := TDictionary<string, Boolean>.Create;
  try
    CollectVarNames(Node, VarNames);
    for Child in Node.Children do
    begin
      if Child.Kind = gpJsNodeFunctionDecl then
        FuncNames.AddOrSetValue(Child.Text, True)
      else if (Child.Kind = gpJsNodeVarDecl) and
        ((Child.Text = 'let') or (Child.Text = 'const')) then
        for Decl in Child.Children do
          if Decl.Text <> '' then
          begin
            if LexNames.ContainsKey(Decl.Text) then
            begin
              AErrorClass := 'SyntaxError';
              AErrorMessage := Format('Identifier %s has already been declared', [Decl.Text]);
              Exit(False);
            end;
            LexNames.AddOrSetValue(Decl.Text, True);
          end
          else if Length(Decl.Children) > 0 then
            CollectBoundNames(Decl.Children[0], LexNames)
      else if Child.Kind = gpJsNodeClassDecl then
      begin
        if LexNames.ContainsKey(Child.Text) then
        begin
          AErrorClass := 'SyntaxError';
          AErrorMessage := Format('Identifier %s has already been declared', [Child.Text]);
          Exit(False);
        end;
        LexNames.AddOrSetValue(Child.Text, True);
      end;
    end;
    // Duplicate or var/function-shadowed lexical names.
    for Name in LexNames.Keys do
    begin
      if VarNames.ContainsKey(Name) or FuncNames.ContainsKey(Name) then
      begin
        AErrorClass := 'SyntaxError';
        AErrorMessage := Format('Identifier %s has already been declared', [Name]);
        Exit(False);
      end;
      if ScopeHasLexical(Env, Name) then
      begin
        AErrorClass := 'SyntaxError';
        AErrorMessage := Format('Identifier %s has already been declared', [Name]);
        Exit(False);
      end;
    end;
    // A var/function name on an existing lexical binding.
    for Name in VarNames.Keys do
      if ScopeHasLexical(Env, Name) then
      begin
        AErrorClass := 'SyntaxError';
        AErrorMessage := Format('Identifier %s has already been declared', [Name]);
        Exit(False);
      end;
    for Name in FuncNames.Keys do
      if ScopeHasLexical(Env, Name) then
      begin
        AErrorClass := 'SyntaxError';
        AErrorMessage := Format('Identifier %s has already been declared', [Name]);
        Exit(False);
      end;
    if (Env = nil) or (not GlobalObjectOf(Env, GO)) then
      Exit;
    // Lexical names on restricted (non-configurable, non-eval) globals.
    for Name in LexNames.Keys do
      if GO.TryGetOwn(Name, Prop) and (not Prop.Configurable) and
        (not ScopeHasEvalGlobalVar(Env, Name)) then
      begin
        AErrorClass := 'SyntaxError';
        AErrorMessage := Format('Identifier %s has already been declared', [Name]);
        Exit(False);
      end;
    // var names: an existing own property is fine; a fresh one needs
    // an extensible global object.
    for Name in VarNames.Keys do
      if (not GO.HasOwn(Name)) and (not GO.IsExtensible) then
      begin
        AErrorClass := 'TypeError';
        AErrorMessage := Format('Cannot declare global var %s on a non-extensible global object', [Name]);
        Exit(False);
      end;
    // Function names: a non-configurable existing property must be
    // a writable, enumerable data property (a configurable one is
    // always redefinable); a fresh one needs extensibility.
    for Name in FuncNames.Keys do
      if GO.TryGetOwn(Name, Prop) then
      begin
        if (not Prop.Configurable) and
          (Prop.IsAccessor or (not Prop.Writable) or
           (not Prop.Enumerable)) then
        begin
          AErrorClass := 'TypeError';
          AErrorMessage := Format('Cannot declare global function %s', [Name]);
          Exit(False);
        end;
      end
      else if not GO.IsExtensible then
      begin
        AErrorClass := 'TypeError';
        AErrorMessage := Format('Cannot declare global function %s on a non-extensible global object', [Name]);
        Exit(False);
      end;
  finally
    LexNames.Free;
    FuncNames.Free;
    VarNames.Free;
  end;
end;

// 65.b: True when a program-level lexical name collides with a
// restricted global (a non-configurable own property of the global
// object, e.g. `undefined`); Completion carries the SyntaxError throw.
// Checked at declaration execution (not a pre-scan) so the throw can
// be caught by an enclosing try, as the test262 runtime-negative
// harness wraps the source that way; GProgramDepth/GFunctionDepth
// delimit script-level execution from function bodies.
function CheckRestrictedGlobalName(const Env: IGpJsEnvironment;
  const AName: string; out Completion: TGpJsCompletion): Boolean;
var
  GO: IGpJsObject;
  Prop: TGpJsProperty;
  Thrown: TGpJsValue;
begin
  Result := True;
  if (AName = '') or (GProgramDepth = 0) or (GFunctionDepth > 0) or
    (GBlockDepth > 0) or (not GlobalObjectOf(Env, GO)) or
    (not GO.TryGetOwn(AName, Prop)) or Prop.Configurable then
    Exit;
  // 65.k: a global-object property introduced by a non-strict direct
  // eval is not a restricted global; a lexical binding may shadow it.
  if Env.Scope <> nil then
  begin
    var S: IGpJsScope := Env.Scope;
    while S <> nil do
    begin
      if S.IsEvalGlobalVar(AName) then
        Exit;
      S := S.Parent;
    end;
  end;
  FailSyntaxError(Env, 'Lexical declaration collides with a restricted global: ' + AName);
  if GpJsTakePendingThrow(Thrown) then
    Completion := TGpJsCompletion.Throw(Thrown)
  else
    Completion := ThrowString('Lexical declaration collides with a restricted global: ' + AName);
  Result := False;
end;

function ExecVarDecl(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  const ATargetEnv: IGpJsEnvironment; out Completion: TGpJsCompletion): Boolean;
var
  I: Integer;
  Decl: TGpJsNode;
  Val: TGpJsValue;
  C: TGpJsCompletion;
begin
  Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
  Result := True;
  if (Node.Text = 'let') or (Node.Text = 'const') then
    for I := 0 to High(Node.Children) do
    begin
      Decl := Node.Children[I];
      if Decl.Text <> '' then
      begin
        if not CheckRestrictedGlobalName(Env, Decl.Text, Completion) then
          Exit;
      end
      else if Length(Decl.Children) > 0 then
      begin
        var Names := TDictionary<string, Boolean>.Create;
        try
          CollectBoundNames(Decl.Children[0], Names);
          for var Name in Names.Keys do
            if not CheckRestrictedGlobalName(Env, Name, Completion) then
              Exit;
        finally
          Names.Free;
        end;
      end;
    end;
  for I := 0 to High(Node.Children) do
  begin
    Decl := Node.Children[I];
    Val := TGpJsValue.MakeUndefined;
    if Decl.Text = '' then
    begin
      // 43.f pattern declarator: Children = [pattern, init]
      if Length(Decl.Children) < 2 then
      begin
        Completion := ThrowString('Destructuring declaration requires an initializer');
        Exit;
      end;
      if not EvalToCompletion(Decl.Children[1], Env, C) then
      begin
        Result := False;
        Exit;
      end;
      if C.Kind <> gpJsCompletionNormal then
      begin
        Completion := C;
        Exit;
      end;
      if not BindPattern(Decl.Children[0], C.Value, ATargetEnv, Node.Text = 'var',
        Node.Text = 'const') then
      begin
        var PendingVal: TGpJsValue;
        if GpJsTakePendingThrow(PendingVal) then
          Completion := TGpJsCompletion.Throw(PendingVal)
        else
          Completion := ThrowString('Destructuring failed (staged TypeError)');
        Exit;
      end;
      Completion := TGpJsCompletion.Normal(C.Value);
      Continue;
    end;
    var BindingObject: IGpJsObject := nil;
    if Length(Decl.Children) > 0 then
    begin
      if (Node.Text = 'var') and not ResolveWithBinding(Env, Decl.Text, BindingObject) then
      begin
        if not GpJsTakePendingThrow(Val) then
          Exit(False);
        Completion := TGpJsCompletion.Throw(Val);
        Exit;
      end;
      if not EvalToCompletion(WithInferredName(Decl.Children[0], Decl.Text), Env, C) then
      begin
        Result := False;
        Exit;
      end;
      if C.Kind <> gpJsCompletionNormal then
      begin
        Completion := C;
        Exit;
      end;
      Val := C.Value;
    end;
    if Node.Text = 'const' then
    begin
      ATargetEnv.DefineConst(Decl.Text, Val);
      ATargetEnv.Delete('#tdz:' + Decl.Text);
      if ATargetEnv.Scope <> nil then
        ATargetEnv.Scope.MarkLexical(Decl.Text);
    end
    else if (Node.Text = 'var') and (Length(Decl.Children) = 0) then
    begin
      // A var declaration without initializer does not assign: an
      // existing local binding (parameter, hoisted var) keeps its
      // value. A name already on the global object is that binding
      // (65.k: no shadowing scope entry).
      var GO2: IGpJsObject;
      if not BindingExistsBeforeGlobal(ATargetEnv, Decl.Text) and
        ((not GlobalObjectOf(ATargetEnv, GO2)) or
         (not GO2.HasOwn(Decl.Text))) then
      begin
        ATargetEnv.Define(Decl.Text, Val);
        SyncGlobalVar(ATargetEnv, Decl.Text, Val);
      end;
    end
    else if (Node.Text = 'var') then
    begin
      // `var` is function-scoped: assign to the hoisted binding up
      // the chain instead of shadowing it in a block child env
      // (65.i: a block env is discarded per iteration, so a
      // block-local shadow made `while(1){ if(x) break; var x=1; }`
      // loop forever).
      if not AssignIdentifier(Env, Decl.Text, Val, BindingObject) then
      begin
        var Pending: TGpJsValue;
        if GpJsTakePendingThrow(Pending) then
          Completion := TGpJsCompletion.Throw(Pending)
        else
          Completion := ThrowString('Assignment to variable failed');
        Exit;
      end;
    end
    else
    begin
      ATargetEnv.Define(Decl.Text, Val);
      if Node.Text = 'let' then
      begin
        ATargetEnv.Delete('#tdz:' + Decl.Text);
        if ATargetEnv.Scope <> nil then
          ATargetEnv.Scope.MarkLexical(Decl.Text);
      end;
    end;
    Completion := TGpJsCompletion.Normal(Val);
  end;
end;

// Bind a for-in/of target to AValue. ATargetEnv is used for declaration
// targets (per-iteration env); expression targets evaluate in Env.
function BindForTarget(const Target: TGpJsNode; const Env: IGpJsEnvironment;
  const ATargetEnv: IGpJsEnvironment; const AValue: TGpJsValue;
  out Completion: TGpJsCompletion): Boolean;
var
  Base, KeyVal: TGpJsValue;
  C: TGpJsCompletion;
begin
  Completion := TGpJsCompletion.Normal(AValue);
  Result := True;
  if Target.Kind = gpJsNodeVarDecl then
  begin
    if Length(Target.Children) <> 1 then
    begin
      Completion := ThrowString('Invalid for-in/of declaration (staged)');
      Exit;
    end;
    if Target.Children[0].Text = '' then
    begin
      // 43.f pattern declaration target (per-iteration env already made)
      if not BindPattern(Target.Children[0].Children[0], AValue, ATargetEnv,
        Target.Text = 'var', Target.Text = 'const') then
      begin
        var PendingVal: TGpJsValue;
        if GpJsTakePendingThrow(PendingVal) then
          Completion := TGpJsCompletion.Throw(PendingVal)
        else
          Completion := ThrowString('Destructuring failed (staged TypeError)');
      end;
      Exit;
    end;
    if Target.Text = 'var' then
    begin
      if not AssignIdentifier(Env, Target.Children[0].Text, AValue) then
      begin
        var Pending: TGpJsValue;
        if GpJsTakePendingThrow(Pending) then
          Completion := TGpJsCompletion.Throw(Pending)
        else
          Result := False;
      end;
    end
    else if Target.Text = 'const' then
      ATargetEnv.DefineConst(Target.Children[0].Text, AValue)
    else
      ATargetEnv.Define(Target.Children[0].Text, AValue);
    Exit;
  end;
  if Target.Kind in [gpJsNodeArrayPattern, gpJsNodeObjectPattern] then
  begin
    if not BindPattern(Target, AValue, Env, True) then
    begin
      var Reason: TGpJsValue;
      if not GpJsTakePendingThrow(Reason) then
        Exit(False);
      Completion := TGpJsCompletion.Throw(Reason);
    end;
    Exit;
  end;
  if Target.Kind = gpJsNodeIdentifier then
  begin
    if not AssignIdentifier(Env, Target.Text, AValue) then
    begin
      var PendVal: TGpJsValue;
      if GpJsTakePendingThrow(PendVal) then
        Completion := TGpJsCompletion.Throw(PendVal)
      else
        Completion := ThrowString('Assignment to undeclared or const variable (staged)');
    end;
    Exit;
  end;
  if Target.Kind = gpJsNodeMember then
  begin
    if not EvalToCompletion(Target.Children[0], Env, C) then
    begin
      Result := False;
      Exit;
    end;
    if C.Kind <> gpJsCompletionNormal then
    begin
      Completion := C;
      Exit;
    end;
    Base := C.Value;
    if not EvalToCompletion(Target.Children[1], Env, C) then
    begin
      Result := False;
      Exit;
    end;
    if C.Kind <> gpJsCompletionNormal then
    begin
      Completion := C;
      Exit;
    end;
    KeyVal := C.Value;
    if not JsToPropertyKey(KeyVal, KeyVal) then
    begin
      Completion := ThrowString('Property key conversion failed (staged TypeError)');
      Exit;
    end;
    var BaseObj: IGpJsObject;
    if not TryAsJsObject(Base, BaseObj) then
    begin
      Completion := ThrowString('Member assignment on non-object (staged)');
      Exit;
    end;
    if not CheckSetResult(BaseObj.SetByKey(KeyVal, AValue), KeyVal) then
    begin
      var PendingVal2: TGpJsValue;
      if GpJsTakePendingThrow(PendingVal2) then
        Completion := TGpJsCompletion.Throw(PendingVal2);
    end;
    Exit;
  end;
  Completion := ThrowString('Invalid for-in/of target');
end;

function ExecForAwait(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  const ALabel: string; out Completion: TGpJsCompletion): Boolean;
var
  Iterator, Next: TGpJsValue;
  FromSync: Boolean;

  function Abrupt: Boolean;
  begin
    var Reason: TGpJsValue;
    if not GpJsTakePendingThrow(Reason) then
      Exit(False);
    Completion := TGpJsCompletion.Throw(Reason);
    Result := True;
  end;

begin
  var Target := Node.Children[0];
  var LexicalHead := (Target.Kind = gpJsNodeVarDecl) and (Target.Text <> 'var');
  var HeadEnv := Env;
  if LexicalHead then
    HeadEnv := Env.CreateChild;
  PushEnvRoot(HeadEnv);
  var Evaluated: Boolean;
  try
    if LexicalHead then
      PredeclareLexicals([Target], HeadEnv);
    Evaluated := EvalToCompletion(Node.Children[1], HeadEnv, Completion);
  finally
    PopEnvRoot(HeadEnv);
  end;
  if not Evaluated then
    Exit(False);
  if Completion.Kind <> gpJsCompletionNormal then
    Exit(True);
  if not GetAsyncIterator(Env, Completion.Value, Iterator, Next, FromSync) then
    Exit(Abrupt);
  var Func: TGpJsFunction;
  if not TryAsJsFunction(Next, Func) then
  begin
    FailTypeError('Iterator next is not callable');
    Exit(Abrupt);
  end;
  var Last := TGpJsValue.MakeUndefined;
  while not ExecutionDeadlineExpired do
  begin
    var Item: TGpJsValue;
    var Done: Boolean;
    if not AsyncIteratorStep(Env, Iterator, Next, nil, FromSync, False, True, Done, Item) then
      Exit(Abrupt);
    if Done then
    begin
      Completion := TGpJsCompletion.Normal(Last);
      Exit(True);
    end;
    var IterEnv := Env;
    if LexicalHead then
      IterEnv := Env.CreateChild;
    PushEnvRoot(IterEnv);
    var Executed: Boolean;
    try
      if LexicalHead then
        PredeclareLexicals([Target], IterEnv);
      Executed := BindForTarget(Target, Env, IterEnv, Item, Completion);
      if LexicalHead and (Length(Target.Children) = 1) and (Target.Children[0].Text <> '') then
        IterEnv.Delete('#tdz:' + Target.Children[0].Text);
      if Executed and (Completion.Kind = gpJsCompletionNormal) then
        Executed := ExecStmt(Node.Children[2], IterEnv, Completion);
      if not Executed then
        Executed := Abrupt;
    finally
      PopEnvRoot(IterEnv);
    end;
    if not Executed then
      Exit(False);
    if (Completion.Kind = gpJsCompletionNormal) or ConsumesContinue(Completion, ALabel) then
    begin
      if Completion.HasValue then
        Last := Completion.Value;
      Continue;
    end;
    if not CloseAsyncIterator(Env, Iterator, FromSync) then
    begin
      if Completion.Kind <> gpJsCompletionThrow then
        Exit(Abrupt);
      var Ignored: TGpJsValue;
      GpJsTakePendingThrow(Ignored);
    end;
    if ConsumesBreak(Completion, ALabel) then
      Completion := TGpJsCompletion.Normal(Last);
    Exit(True);
  end;
  Result := False;
end;

function ExecLoop(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  const ALabel: string; out Completion: TGpJsCompletion;
  const AAllowCollection: Boolean): Boolean;
var
  C, InitC: TGpJsCompletion;
  Last: TGpJsValue;
  BodyNode: TGpJsNode;
  Keys: TArray<TGpJsValue>;
  KeyCount, I: Integer;
  Obj: IGpJsObject;
  Seen: TDictionary<string, Boolean>;
  SeenVal: Boolean;
  Names: TArray<string>;
  Name: string;
  IterEnv, ExecEnv: IGpJsEnvironment;
  SrcVal: TGpJsValue;
  Prop: TGpJsProperty;
  LastRoot, IteratorRoot: TJsTemporaryRoot;

  procedure IterationCheckpoint;
  begin
    var Heap := GpJsCurrentGCHeap;
    LastRoot.Pin(Heap, Last);
    Heap.CollectIfNeeded;
  end;

begin
  if (Node.Kind = gpJsNodeForOf) and (Node.Operator = 'await') then
    Exit(ExecForAwait(Node, Env, ALabel, Completion));
  Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
  Last := TGpJsValue.MakeUndefined;
  Result := True;
  if Node.Kind = gpJsNodeDoWhile then
    BodyNode := Node.Children[0] // Children = [body, cond]; body is last elsewhere
  else
    BodyNode := Node.Children[High(Node.Children)];
  case Node.Kind of
    gpJsNodeWhile:
      begin
        while True do
        begin
          if AAllowCollection then
            IterationCheckpoint;
          if not EvalToCompletion(Node.Children[0], Env, C) then
            Exit(False);
          if C.Kind <> gpJsCompletionNormal then
          begin
            Completion := C;
            Exit;
          end;
          if not C.Value.ToBoolean then
          begin
            Completion := TGpJsCompletion.Normal(Last);
            Exit;
          end;
          if not ExecStmt(BodyNode, Env, C, nil, AAllowCollection) then
            Exit(False);
          if C.HasValue then
            Last := C.Value;
          if ConsumesBreak(C, ALabel) then
          begin
            Completion := TGpJsCompletion.Normal(Last);
            Exit;
          end
          else if (C.Kind <> gpJsCompletionNormal) and not ConsumesContinue(C, ALabel) then
          begin
            if not C.HasValue then
            begin
              C.Value := Last;
              C.HasValue := True;
            end;
            Completion := C;
            Exit;
          end;
        end;
      end;
    gpJsNodeDoWhile:
      begin
        while True do
        begin
          if AAllowCollection then
            IterationCheckpoint;
          if not ExecStmt(BodyNode, Env, C, nil, AAllowCollection) then
            Exit(False);
          if C.HasValue then
            Last := C.Value;
          if ConsumesBreak(C, ALabel) then
          begin
            Completion := TGpJsCompletion.Normal(Last);
            Exit;
          end
          else if (C.Kind <> gpJsCompletionNormal) and not ConsumesContinue(C, ALabel) then
          begin
            if not C.HasValue then
            begin
              C.Value := Last;
              C.HasValue := True;
            end;
            Completion := C;
            Exit;
          end;
          if not EvalToCompletion(Node.Children[1], Env, C) then
            Exit(False);
          if C.Kind <> gpJsCompletionNormal then
          begin
            Completion := C;
            Exit;
          end;
          if not C.Value.ToBoolean then
          begin
            Completion := TGpJsCompletion.Normal(Last);
            Exit;
          end;
        end;
      end;
    gpJsNodeFor:
      begin
        if Node.Children[0].Kind = gpJsNodeVarDecl then
        begin
          if not ExecVarDecl(Node.Children[0], Env, Env, InitC) then
            Exit(False);
          if InitC.Kind <> gpJsCompletionNormal then
          begin
            Completion := InitC;
            Exit;
          end;
        end
        else if Node.Children[0].Kind <> gpJsNodeInvalid then
        begin
          if not EvalToCompletion(Node.Children[0], Env, InitC) then
            Exit(False);
          if InitC.Kind <> gpJsCompletionNormal then
          begin
            Completion := InitC;
            Exit;
          end;
        end;
        while True do
        begin
          if AAllowCollection then
            IterationCheckpoint;
          if Node.Children[1].Kind <> gpJsNodeInvalid then
          begin
            if not EvalToCompletion(Node.Children[1], Env, C) then
              Exit(False);
            if C.Kind <> gpJsCompletionNormal then
            begin
              Completion := C;
              Exit;
            end;
            if not C.Value.ToBoolean then
            begin
              Completion := TGpJsCompletion.Normal(Last);
              Exit;
            end;
          end;
          if not ExecStmt(BodyNode, Env, C, nil, AAllowCollection) then
            Exit(False);
          if C.HasValue then
            Last := C.Value;
          if ConsumesBreak(C, ALabel) then
          begin
            Completion := TGpJsCompletion.Normal(Last);
            Exit;
          end
          else if (C.Kind <> gpJsCompletionNormal) and not ConsumesContinue(C, ALabel) then
          begin
            C.Value := Last;
            C.HasValue := True;
            Completion := C;
            Exit;
          end;
          // update runs on normal completion and on continue
          if Node.Children[2].Kind <> gpJsNodeInvalid then
          begin
            if not EvalToCompletion(Node.Children[2], Env, C) then
              Exit(False);
            if C.Kind <> gpJsCompletionNormal then
            begin
              Completion := C;
              Exit;
            end;
          end;
        end;
      end;
    gpJsNodeForIn, gpJsNodeForOf:
      begin
        if not EvalToCompletion(Node.Children[1], Env, C) then
          Exit(False);
        if C.Kind <> gpJsCompletionNormal then
        begin
          Completion := C;
          Exit;
        end;
        SrcVal := C.Value;
        if Node.Kind = gpJsNodeForOf then
        begin
          // Streaming for-of over the iterator protocol: step the
          // iterator per iteration (never snapshot-collect, so
          // unbounded iterators and break/return/throw interruption
          // work) and IteratorClose on abrupt body completions.
          // Non-iterator sources fall through to the snapshot path.
          var IterObjOf: IGpJsObject := nil;
          var IterFnValOf, IterValOf: TGpJsValue;
          var IterFnOf: TGpJsFunction;
          var NextValOf, StepValOf, DoneValOf, ItemValOf: TGpJsValue;
          var NextFnOf: TGpJsFunction;
          var StepObjOf: IGpJsObject;
          var ThrOf: TGpJsValue;
          var StepCountOf: Integer;
          if TryAsJsObject(SrcVal, Obj) and
            Obj.TryGetByKey(GpJsWellKnownSymbol('iterator'), IterFnValOf) and
            TryAsJsFunction(IterFnValOf, IterFnOf) then
          begin
            if not TGpJsEvaluator.CallFunction(IterFnOf, SrcVal, nil, IterValOf) then
            begin
              if GpJsTakePendingThrow(ThrOf) then
              begin
                Completion := TGpJsCompletion.Throw(ThrOf);
                Exit;
              end;
              Exit(False);
            end;
            if not TryAsJsObject(IterValOf, IterObjOf) then
            begin
              FailTypeError('Iterator is not an object');
              GpJsTakePendingThrow(ThrOf);
              Completion := TGpJsCompletion.Throw(ThrOf);
              Exit;
            end;
            StepCountOf := 0;
            if AAllowCollection then
              IteratorRoot.Pin(GpJsCurrentGCHeap, IterValOf);
            while StepCountOf < 1000000 do
            begin
              if AAllowCollection then
                IterationCheckpoint;
              if (not IterObjOf.TryGet('next', NextValOf)) or
                (not TryAsJsFunction(NextValOf, NextFnOf)) then
              begin
                if GpJsTakePendingThrow(ThrOf) then
                begin
                  Completion := TGpJsCompletion.Throw(ThrOf);
                  Exit;
                end;
                FailTypeError('Iterator next is not callable');
                GpJsTakePendingThrow(ThrOf);
                Completion := TGpJsCompletion.Throw(ThrOf);
                Exit;
              end;
              if not TGpJsEvaluator.CallFunction(NextFnOf, IterValOf,
                TArray<TGpJsValue>.Create(TGpJsValue.MakeUndefined), StepValOf) then
              begin
                if GpJsTakePendingThrow(ThrOf) then
                begin
                  Completion := TGpJsCompletion.Throw(ThrOf);
                  Exit;
                end;
                Exit(False);
              end;
              if not TryAsJsObject(StepValOf, StepObjOf) then
              begin
                FailTypeError('Iterator result is not an object');
                GpJsTakePendingThrow(ThrOf);
                Completion := TGpJsCompletion.Throw(ThrOf);
                Exit;
              end;
              if not StepObjOf.TryGet('done', DoneValOf) then
              begin
                // IteratorStep abrupt: propagate without closing.
                if GpJsTakePendingThrow(ThrOf) then
                begin
                  Completion := TGpJsCompletion.Throw(ThrOf);
                  Exit;
                end;
                DoneValOf := TGpJsValue.MakeUndefined;
              end;
              if DoneValOf.ToBoolean then
              begin
                Completion := TGpJsCompletion.Normal(Last);
                Exit;
              end;
              if not StepObjOf.TryGet('value', ItemValOf) then
              begin
                // IteratorValue abrupt: propagate without closing.
                if GpJsTakePendingThrow(ThrOf) then
                begin
                  Completion := TGpJsCompletion.Throw(ThrOf);
                  Exit;
                end;
                ItemValOf := TGpJsValue.MakeUndefined;
              end;
              IterEnv := nil;
              if Node.Children[0].Kind = gpJsNodeVarDecl then
              begin
                IterEnv := Env.CreateChild;
                PushEnvRoot(IterEnv);
                if not BindForTarget(Node.Children[0], Env, IterEnv, ItemValOf, C) then
                begin
                  PopEnvRoot(IterEnv);
                  CloseIteratorPreservingPending(IterObjOf);
                  if GpJsTakePendingThrow(ThrOf) then
                  begin
                    Completion := TGpJsCompletion.Throw(ThrOf);
                    Exit;
                  end;
                  Exit(False);
                end;
              end
              else if not BindForTarget(Node.Children[0], Env, Env, ItemValOf, C) then
              begin
                CloseIteratorPreservingPending(IterObjOf);
                if GpJsTakePendingThrow(ThrOf) then
                begin
                  Completion := TGpJsCompletion.Throw(ThrOf);
                  Exit;
                end;
                Exit(False);
              end;
              if C.Kind = gpJsCompletionNormal then
              begin
                if IterEnv <> nil then
                  ExecEnv := IterEnv
                else
                  ExecEnv := Env;
                if not ExecStmt(BodyNode, ExecEnv, C, nil, AAllowCollection) then
                begin
                  PopEnvRoot(IterEnv);
                  Exit(False);
                end;
              end;
              PopEnvRoot(IterEnv);
              if C.Kind = gpJsCompletionNormal then
              begin
                Last := C.Value;
                Inc(StepCountOf);
                Continue;
              end;
              if ConsumesContinue(C, ALabel) then
              begin
                Last := C.Value;
                Inc(StepCountOf);
                Continue;
              end;
              CloseIteratorForCompletion(IterObjOf, C);
              if ConsumesBreak(C, ALabel) then
              begin
                Completion := TGpJsCompletion.Normal(C.Value);
                Exit;
              end;
              Completion := C;
              Exit;
            end;
            CloseIteratorPreservingPending(IterObjOf);
            Exit(False); // staged guard: unbounded iterator
          end;
        end;
        Keys := nil;
        KeyCount := 0;
        if Node.Kind = gpJsNodeForIn then
        begin
          if TryAsJsObject(SrcVal, Obj) then
          begin
            var Thrown: TGpJsValue;
            var Depth := 0;
            Seen := TDictionary<string, Boolean>.Create;
            try
              while Obj <> nil do
              begin
                Names := Obj.PropertyNames;
                if GpJsTakePendingThrow(Thrown) then
                begin
                  Completion := TGpJsCompletion.Throw(Thrown);
                  Exit;
                end;
                for Name in Names do
                begin
                  if Seen.TryGetValue(Name, SeenVal) then
                    Continue;
                  var Present := Obj.TryGetOwn(Name, Prop);
                  if GpJsTakePendingThrow(Thrown) then
                  begin
                    Completion := TGpJsCompletion.Throw(Thrown);
                    Exit;
                  end;
                  if not Present then
                    Continue;
                  Seen.Add(Name, True);
                  if Prop.Enumerable then
                  begin
                    SetLength(Keys, KeyCount + 1);
                    Keys[KeyCount] := TGpJsValue.MakeString(Name);
                    Inc(KeyCount);
                  end;
                end;
                Obj := Obj.Prototype;
                Inc(Depth);
                if Depth > 4096 then
                  FailTypeError('Prototype chain exceeds the engine limit');
                if GpJsTakePendingThrow(Thrown) then
                begin
                  Completion := TGpJsCompletion.Throw(Thrown);
                  Exit;
                end;
              end;
            finally
              Seen.Free;
            end;
          end;
          // non-object sources iterate zero times (null/undefined spec
          // behavior; primitive boxing is staged out)
        end
        else
        begin
          // 44.f: for-of uses the shared iterable collector
          // (strings by code point, @@iterator protocol objects
          // such as Map/Set/generators, then array-likes).
          if CollectIterableValues(SrcVal, Keys) then
            KeyCount := Length(Keys)
          else
          begin
            Completion := ThrowString('Value is not iterable (staged: string, array-like and @@iterator objects)');
            Exit;
          end;
        end;
        // for-in keys are strings. The for-of fallback retains an untraced
        // snapshot of arbitrary values, so don't collect inside that path.
        var AllowSnapshotCollection := AAllowCollection and (Node.Kind = gpJsNodeForIn);
        for I := 0 to KeyCount - 1 do
        begin
          if AllowSnapshotCollection then
            IterationCheckpoint;
          IterEnv := nil;
          if Node.Children[0].Kind = gpJsNodeVarDecl then
          begin
            IterEnv := Env.CreateChild;
            PushEnvRoot(IterEnv);
            if not BindForTarget(Node.Children[0], Env, IterEnv, Keys[I], C) then
            begin
              PopEnvRoot(IterEnv);
              Exit(False);
            end;
          end
          else
          begin
            if not BindForTarget(Node.Children[0], Env, Env, Keys[I], C) then
              Exit(False);
          end;
          if C.Kind = gpJsCompletionNormal then
          begin
            if IterEnv <> nil then
              ExecEnv := IterEnv
            else
              ExecEnv := Env;
            if not ExecStmt(BodyNode, ExecEnv, C, nil, AllowSnapshotCollection) then
            begin
              PopEnvRoot(IterEnv);
              Exit(False);
            end;
          end;
          PopEnvRoot(IterEnv);
          if C.Kind = gpJsCompletionNormal then
          begin
            Last := C.Value;
            Continue;
          end;
          if ConsumesBreak(C, ALabel) then
          begin
            Completion := TGpJsCompletion.Normal(C.Value);
            Exit;
          end;
          if ConsumesContinue(C, ALabel) then
          begin
            Last := C.Value;
            Continue;
          end;
          Completion := C;
          Exit;
        end;
        Completion := TGpJsCompletion.Normal(Last);
      end;
  else
    Exit(False);
  end;
end;

function ExecStmt(const Node: TGpJsNode; const Env: IGpJsEnvironment;
  out Completion: TGpJsCompletion; const AVarEnv: IGpJsEnvironment;
  const AAllowCollection: Boolean): Boolean;
var
  C, FC: TGpJsCompletion;
  ChildEnv: IGpJsEnvironment;
  I, J, StartIdx, DefaultIdx: Integer;
  DiscVal: TGpJsValue;
  CatchNode, FinallyNode, CaseNode: TGpJsNode;
  Done: Boolean;
begin
  Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
  Result := True;
  if Env = nil then
    Exit(False);
  if ExecutionDeadlineExpired then
    Exit(False);
  case Node.Kind of
    gpJsNodeProgram:
      begin
        if Node.Operator = 'module' then
        begin
          Completion := ThrowString('Module programs must be linked before evaluation');
          Exit(True);
        end;
        var LexEnv := Env;
        var VarEnv := Env;
        if GDirectEvalActive and Env.Scope.HasObjectEnvironment then
        begin
          var Scope := Env.Scope;
          var CrossedWith := False;
          while (Scope <> nil) and not Scope.IsVariableScope do
          begin
            CrossedWith := CrossedWith or Scope.BindingObject.IsObject;
            Scope := Scope.Parent;
          end;
          if CrossedWith then
          begin
            LexEnv := Env.CreateChild;
            VarEnv := LexEnv;
            if not GStrictMode and (Scope <> nil) then
              VarEnv := TGpJsEnvironment.FromScope(Scope);
          end;
        end;
        HoistVarNames(Node, VarEnv);
        if LexEnv <> Env then
          PushEnvRoot(LexEnv);
        Inc(GProgramDepth);
        try
          Result := ExecStmtList(Node.Children, LexEnv, Completion, VarEnv, False, AAllowCollection);
        finally
          Dec(GProgramDepth);
          if LexEnv <> Env then
            PopEnvRoot(LexEnv);
        end;
      end;
    gpJsNodeBlock:
      begin
        ChildEnv := Env.CreateChild;
        PushEnvRoot(ChildEnv);
        Inc(GBlockDepth);
        try
          Result := ExecStmtList(Node.Children, ChildEnv, Completion, nil, False, AAllowCollection);
        finally
          Dec(GBlockDepth);
          PopEnvRoot(ChildEnv);
        end;
      end;
    gpJsNodeVarDecl:
      Result := ExecVarDecl(Node, Env, Env, Completion);
    gpJsNodeFunctionDecl:
      begin
        var FnObj := MakeFunctionObject(Node, Env);
        var FnVal := TGpJsValue.MakeObject(FnObj);
        var DeclEnv := Env;
        if AVarEnv <> nil then
          DeclEnv := AVarEnv;
        DeclEnv.Define(Node.Text, FnVal);
        // Program-level function declarations also create a global
        // object property (CreateGlobalFunctionBinding: writable,
        // enumerable, non-configurable).
        var FnGO: IGpJsObject;
        if IsGlobalProgramEnv(DeclEnv) and GlobalObjectOf(DeclEnv, FnGO) then
        begin
          var FnProp: TGpJsProperty;
          if FnGO.TryGetOwn(Node.Text, FnProp) then
          begin
            // 65.k: a configurable existing property becomes a
            // non-configurable function binding; a non-configurable
            // one only takes the new value (attributes preserved).
            if FnProp.Configurable then
              FnGO.DefineOwnProperty(Node.Text, FnVal, True, True, False)
            else
              FnGO.SetByKey(TGpJsValue.MakeString(Node.Text), FnVal);
          end
          else
            FnGO.DefineOwnProperty(Node.Text, FnVal, True, True, False);
          // Mirror mark so assignments to the name update the property (48).
          if DeclEnv.Scope <> nil then
          begin
            DeclEnv.Scope.MarkGlobalVar(Node.Text);
            if GDirectEvalActive then
              DeclEnv.Scope.MarkEvalGlobalVar(Node.Text);
          end;
        end;
        Completion := TGpJsCompletion.Normal(FnVal);
      end;
    gpJsNodeClassDecl:
      begin
        if not CheckRestrictedGlobalName(Env, Node.Text, Completion) then
          Exit(True);
        var ClassFn: TGpJsFunction;
        if not MakeClassObject(Node, Env, ClassFn) then
        begin
          // 65.m: class-definition failures (bad superclass,
          // throwing computed names/static elements) are JS
          // throws, not infrastructure failures.
          var ClassPending: TGpJsValue;
          if GpJsTakePendingThrow(ClassPending) then
          begin
            Completion := TGpJsCompletion.Throw(ClassPending);
            Exit(True);
          end;
          Exit(False);
        end;
        var ClassVal := TGpJsValue.MakeObject(ClassFn);
        Env.Define(Node.Text, ClassVal);
        Env.Delete('#tdz:' + Node.Text);
        if Env.Scope <> nil then
          Env.Scope.MarkLexical(Node.Text);
        Completion := TGpJsCompletion.Normal(ClassVal);
      end;
    gpJsNodeEmpty:
      Completion := TGpJsCompletion.Empty;
    gpJsNodeIf:
      begin
        if Length(Node.Children) < 2 then
          Exit(False);
        if not EvalToCompletion(Node.Children[0], Env, C) then
          Exit(False);
        if C.Kind <> gpJsCompletionNormal then
        begin
          Completion := C;
          Exit;
        end;
        if C.Value.ToBoolean then
          Result := ExecStmt(Node.Children[1], Env, Completion, nil, AAllowCollection)
        else if Length(Node.Children) > 2 then
          Result := ExecStmt(Node.Children[2], Env, Completion, nil, AAllowCollection)
        else
          Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
        if Result and not Completion.HasValue then
        begin
          Completion.Value := TGpJsValue.MakeUndefined;
          Completion.HasValue := True;
        end;
      end;
    gpJsNodeWhile, gpJsNodeDoWhile, gpJsNodeFor, gpJsNodeForIn, gpJsNodeForOf:
      Result := ExecLoop(Node, Env, '', Completion, AAllowCollection);
    gpJsNodeWith:
      begin
        if not EvalToCompletion(Node.Children[0], Env, C) then
          Exit(False);
        Completion := C;
        if C.Kind <> gpJsCompletionNormal then
          Exit;
        if C.Value.IsNullish then
        begin
          FailTypeError('Cannot convert undefined or null to object');
          var Thrown: TGpJsValue;
          if not GpJsTakePendingThrow(Thrown) then
            Exit(False);
          Completion := TGpJsCompletion.Throw(Thrown);
          Exit;
        end;
        var Binding := C.Value;
        if not Binding.IsObject then
          Binding := GpJsWrapPrimitive(PrimitivePrototype(Env, Binding), Binding);
        ChildEnv := Env.CreateChild;
        ChildEnv.Scope.BindingObject := Binding;
        PushEnvRoot(ChildEnv);
        Inc(GBlockDepth);
        try
          Result := ExecStmt(Node.Children[1], ChildEnv, Completion);
        finally
          Dec(GBlockDepth);
          PopEnvRoot(ChildEnv);
        end;
        if Result and (not Completion.HasValue or
          ((Completion.Kind = gpJsCompletionNormal) and (Node.Children[1].Kind = gpJsNodeVarDecl))) then
        begin
          Completion.Value := TGpJsValue.MakeUndefined;
          Completion.HasValue := True;
        end;
      end;
    gpJsNodeBreak:
      Completion := TGpJsCompletion.Break(Node.Text);
    gpJsNodeContinue:
      Completion := TGpJsCompletion.Continue(Node.Text);
    gpJsNodeReturn:
      begin
        if Length(Node.Children) > 0 then
        begin
          if not EvalToCompletion(Node.Children[0], Env, C, AAllowCollection) then
            Exit(False);
          if C.Kind <> gpJsCompletionNormal then
          begin
            Completion := C;
            Exit;
          end;
          if (GFunctionDepth = 1) and (GCurrentGenerator <> nil) and
            (GCurrentGenerator.FRequests <> nil) and not AwaitAsyncValue(Env, C.Value) then
          begin
            GpJsTakePendingThrow(C.Value);
            Completion := TGpJsCompletion.Throw(C.Value);
          end
          else
            Completion := TGpJsCompletion.Return(C.Value);
        end
        else
          Completion := TGpJsCompletion.Return(TGpJsValue.MakeUndefined);
      end;
    gpJsNodeThrow:
      begin
        if Length(Node.Children) < 1 then
          Exit(False);
        if not EvalToCompletion(Node.Children[0], Env, C) then
          Exit(False);
        if C.Kind = gpJsCompletionNormal then
          Completion := TGpJsCompletion.Throw(C.Value)
        else
          Completion := C;
      end;
    gpJsNodeTry:
      begin
        if Length(Node.Children) < 1 then
          Exit(False);
        CatchNode := Default(TGpJsNode);
        FinallyNode := Default(TGpJsNode);
        for I := 1 to High(Node.Children) do
        begin
          if Node.Children[I].Kind = gpJsNodeCatch then
            CatchNode := Node.Children[I]
          else
            FinallyNode := Node.Children[I];
        end;
        // 65.b: the try block itself does not count as a nested
        // block for the restricted-global check (the test262
        // runtime-negative wrapper puts script source in a try block);
        // nested blocks inside it still count. Pre-decrement so the
        // block's own Inc lands back at the enclosing depth.
        var SavedBlockDepth := GBlockDepth;
        Dec(GBlockDepth);
        try
          if not ExecStmt(Node.Children[0], Env, C) then
            Exit(False);
        finally
          GBlockDepth := SavedBlockDepth;
        end;
        if (C.Kind = gpJsCompletionThrow) and (CatchNode.Kind = gpJsNodeCatch) then
        begin
          ChildEnv := Env.CreateChild;
          PushEnvRoot(ChildEnv);
          try
            if CatchNode.Text <> '' then
              ChildEnv.Define(CatchNode.Text, C.Value);
            if Length(CatchNode.Children) < 1 then
            begin
              Result := False;
              Exit;
            end;
             if (Length(CatchNode.Children) > 1) and
               not BindPattern(CatchNode.Children[1], C.Value, ChildEnv, False) then
             begin
               var Reason: TGpJsValue;
               if not GpJsTakePendingThrow(Reason) then
                 Exit(False);
               C := TGpJsCompletion.Throw(Reason);
             end
             else if not ExecStmt(CatchNode.Children[0], ChildEnv, C) then
            begin
              Result := False;
              Exit;
            end;
          finally
            PopEnvRoot(ChildEnv);
          end;
        end;
        Completion := C;
        if FinallyNode.Kind = gpJsNodeBlock then
        begin
          if not ExecStmt(FinallyNode, Env, FC) then
            Exit(False);
          if FC.Kind <> gpJsCompletionNormal then
            Completion := FC;
        end;
        if not Completion.HasValue then
        begin
          Completion.Value := TGpJsValue.MakeUndefined;
          Completion.HasValue := True;
        end;
      end;
    gpJsNodeSwitch:
      begin
        if Length(Node.Children) < 1 then
          Exit(False);
        if not EvalToCompletion(Node.Children[0], Env, C) then
          Exit(False);
        if C.Kind <> gpJsCompletionNormal then
        begin
          Completion := C;
          Exit;
        end;
        DiscVal := C.Value;
        ChildEnv := Env.CreateChild;
        PushEnvRoot(ChildEnv);
        try
          StartIdx := -1;
          DefaultIdx := -1;
          for I := 1 to High(Node.Children) do
          begin
            CaseNode := Node.Children[I];
            if (Length(CaseNode.Children) > 0) and (CaseNode.Children[0].Kind <> gpJsNodeInvalid) then
            begin
              if not EvalToCompletion(CaseNode.Children[0], ChildEnv, C) then
              begin
                Result := False;
                Exit;
              end;
              if C.Kind <> gpJsCompletionNormal then
              begin
                Completion := C;
                Exit;
              end;
              if StrictEqual(DiscVal, C.Value) then
              begin
                StartIdx := I;
                Break;
              end;
            end
            else
              DefaultIdx := I;
          end;
          if StartIdx < 0 then
            StartIdx := DefaultIdx;
          Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
          if StartIdx >= 0 then
          begin
            Done := False;
            I := StartIdx;
            while (I <= High(Node.Children)) and (not Done) do
            begin
              CaseNode := Node.Children[I];
              for J := 1 to High(CaseNode.Children) do
              begin
                if not ExecStmt(CaseNode.Children[J], ChildEnv, C) then
                begin
                  Result := False;
                  Exit;
                end;
                if C.Kind = gpJsCompletionBreak then
                begin
                  // Unlabeled break exits the switch; a labeled break
                  // propagates to the enclosing labeled statement.
                  if C.LabelName = '' then
                    Completion := TGpJsCompletion.Normal(C.Value)
                  else
                    Completion := C;
                  Done := True;
                  Break;
                end;
                Completion := C;
                if C.Kind <> gpJsCompletionNormal then
                begin
                  Done := True;
                  Break;
                end;
              end;
              Inc(I);
            end;
          end;
        finally
          PopEnvRoot(ChildEnv);
        end;
      end;
    gpJsNodeLabeled:
      begin
        if Length(Node.Children) < 1 then
          Exit(False);
        if IsLoopKind(Node.Children[0].Kind) then
          Result := ExecLoop(Node.Children[0], Env, Node.Text, Completion, AAllowCollection)
        else
        begin
          if not ExecStmt(Node.Children[0], Env, Completion, nil, AAllowCollection) then
            Exit(False);
          if (Completion.Kind = gpJsCompletionBreak) and (Completion.LabelName = Node.Text) then
            Completion := TGpJsCompletion.Normal(Completion.Value);
        end;
      end;
  else
    // Expression statement (any expression node kind).
    Result := EvalToCompletion(Node, Env, Completion, AAllowCollection);
  end;
end;

// 45: microtask checkpoint at Eval/Execute task boundaries (not
// on generator/async body threads, where the loop thread owns
// draining; the loop's own re-entrancy guard covers handlers that
// re-enter an entry point).
procedure DrainJobsAtBoundary(const AHeap: TGpJsGCHeap);
begin
  if (AHeap <> nil) and (GCurrentAsync = nil) and
    (GCurrentGenerator = nil) and not AHeap.ExecutionExpired then
    AHeap.EventLoop.RunMicrotasks;
end;

class function TGpJsEvaluator.Eval(const Node: TGpJsNode; const Env: IGpJsEnvironment): TGpJsEvalResult;
var
  Value: TGpJsValue;
  PrevHeap, Heap: TGpJsGCHeap;
  RootedEnv: Boolean;
begin
  Value := TGpJsValue.MakeUndefined;
  RootedEnv := False;
  Heap := nil;
  if Env <> nil then
    Heap := Env.Heap;
  PrevHeap := GpJsPushGCHeap(Heap);
  var PrevErrVal: TGpJsValue;
  var PrevErrSet: Boolean;
  PushErrorCtorFromEnv(Env, PrevErrVal, PrevErrSet);
  var PrevStrict: Boolean;
  PushStrictMode(Node.StrictMode, PrevStrict);
  try
    if Heap <> nil then
    begin
      Heap.AddRoot(Env);
      RootedEnv := True;
      if PrevHeap = nil then
        Heap.CollectIfNeeded;
    end;
    try
      if not EvalNode(Node, Env, Value) then
      begin
        Result := TGpJsEvalResult.Err(MakeEvalError('Unsupported AST node or operator', Node));
        Exit;
      end;
    except
      // Boundary: no Pascal exception (e.g. malformed hand-built AST)
      // crosses the evaluator.
      on E: Exception do
      begin
        Result := TGpJsEvalResult.Err(MakeEvalError(E.Message, Node));
        Exit;
      end;
    end;
    Result := TGpJsEvalResult.Ok(Value);
  finally
    if RootedEnv then
      Heap.RemoveRoot(Env);
    DrainJobsAtBoundary(Heap);
    PopStrictMode(PrevStrict);
    PopErrorCtor(PrevErrVal, PrevErrSet);
    ClearPendingThrow;
    GpJsPopGCHeap(PrevHeap);
  end;
end;

class function TGpJsEvaluator.EvalSource(const Source: string; const Env: IGpJsEnvironment): TGpJsEvalResult;
var
  Parsed: TGpJsParseResult;
begin
  Parsed := TGpJsParser.ParseExpression(Source);
  if not Parsed.IsOk then
  begin
    Result := TGpJsEvalResult.Err(Parsed.Error);
    Exit;
  end;
  Result := Eval(Parsed.Value, Env);
end;

class function TGpJsEvaluator.Execute(const Node: TGpJsNode; const Env: IGpJsEnvironment): TGpJsEvalResult;
var
  Completion: TGpJsCompletion;
  Ok: Boolean;
  Msg: string;
  PrevHeap, Heap: TGpJsGCHeap;
  RootedEnv: Boolean;
begin
  RootedEnv := False;
  if Env = nil then
  begin
    Result := TGpJsEvalResult.Err(TGpJsError.Create(gpJsErrorUnsupported,
      'nil environment', Node.Start, Node.EndPos, Node.Line, Node.Column));
    Exit;
  end;
  Heap := Env.Heap;
  PrevHeap := GpJsPushGCHeap(Heap);
  var PrevErrVal: TGpJsValue;
  var PrevErrSet: Boolean;
  PushErrorCtorFromEnv(Env, PrevErrVal, PrevErrSet);
  var PrevStrict: Boolean;
  PushStrictMode(Node.StrictMode, PrevStrict);
  try
    var AllowCollection := (Heap <> nil) and (PrevHeap = nil);
    var ErrorRoot, PreviousErrorRoot: TJsTemporaryRoot;
    if Heap <> nil then
    begin
      Heap.AddRoot(Env);
      RootedEnv := True;
      if AllowCollection then
      begin
        ErrorRoot.Pin(Heap, GErrorCtorVal);
        PreviousErrorRoot.Pin(Heap, PrevErrVal);
        Heap.CollectIfNeeded;
      end;
    end;
    Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
    try
      Ok := ExecStmt(Node, Env, Completion, nil, AllowCollection);
    except
      on E: Exception do
      begin
        Result := TGpJsEvalResult.Err(MakeEvalError(E.Message, Node));
        Exit;
      end;
    end;
    if not Ok then
    begin
      Result := TGpJsEvalResult.Err(MakeEvalError('Unsupported AST node or operator', Node));
      Exit;
    end;
    case Completion.Kind of
      gpJsCompletionNormal, gpJsCompletionReturn:
        Result := TGpJsEvalResult.Ok(Completion.Value);
      gpJsCompletionThrow:
        begin
          if Completion.Value.IsString then
            Msg := Completion.Value.StringValue
          else if Completion.Value.IsObject then
          begin
            // Surface a meaningful message for thrown objects (e.g. a
            // Test262Error carries it in the 'message' property) instead
            // of the unhelpful '[object Object]' stringification.
            var Obj: IGpJsObject;
            var MsgVal: TGpJsValue;
            if Supports(Completion.Value.ObjectValue, IGpJsObject, Obj) and
              Obj.TryGetOwnValue('message', MsgVal) and MsgVal.IsString then
              Msg := MsgVal.StringValue
            else
              Msg := Completion.Value.ToJsString;
          end
          else
            Msg := Completion.Value.ToJsString;
          Result := TGpJsEvalResult.Err(TGpJsError.Create(gpJsErrorUnsupported,
            Msg, Node.Start, Node.EndPos, Node.Line, Node.Column));
        end;
    else
      Result := TGpJsEvalResult.Err(MakeEvalError('break/continue outside loop or label', Node));
    end;
  finally
    if RootedEnv then
      Heap.RemoveRoot(Env);
    ClearPendingThrow;
    DrainJobsAtBoundary(Heap);
    PopStrictMode(PrevStrict);
    PopErrorCtor(PrevErrVal, PrevErrSet);
    ClearPendingThrow;
    GpJsPopGCHeap(PrevHeap);
  end;
end;

class function TGpJsEvaluator.ExecCompletion(const Node: TGpJsNode;
  const Env: IGpJsEnvironment; out ACompletion: TGpJsCompletion): Boolean;
var
  PrevHeap, Heap: TGpJsGCHeap;
  RootedEnv: Boolean;
  PrevErrVal: TGpJsValue;
  PrevErrSet: Boolean;
begin
  ACompletion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
  Result := False;
  if Env = nil then
    Exit;
  Heap := Env.Heap;
  PrevHeap := GpJsPushGCHeap(Heap);
  PushErrorCtorFromEnv(Env, PrevErrVal, PrevErrSet);
  var PrevStrict2: Boolean;
  PushStrictMode(Node.StrictMode, PrevStrict2);
  RootedEnv := False;
  var PrevDirectEval := GDirectEvalActive;
  // 65.k: only the eval builtin calls ExecCompletion; a pushed
  // caller env marks a direct eval (its var/function bindings are
  // eval-introduced, not restricted globals).
  GDirectEvalActive := CurrentEvalEnv <> nil;
  try
    var Flag: TGpJsValue;
    if GDirectEvalActive and not Node.StrictMode and (Node.Kind = gpJsNodeProgram) and
      Env.TryGetLocal('#parameter-initializers', Flag) then
    begin
      var Names := TDictionary<string, Boolean>.Create;
      try
        CollectVarNames(Node, Names);
        for var Stmt in Node.Children do
          if Stmt.Kind = gpJsNodeFunctionDecl then
            Names.AddOrSetValue(Stmt.Text, True);
        for var Name in Names.Keys do
          if Env.Scope.IsLexical(Name) then
          begin
            FailSyntaxError(Env, 'Eval declaration conflicts with parameter ' + Name);
            GpJsTakePendingThrow(Flag);
            ACompletion := TGpJsCompletion.Throw(Flag);
            Exit(True);
          end;
      finally
        Names.Free;
      end;
    end;
    if Heap <> nil then
    begin
      Heap.AddRoot(Env);
      RootedEnv := True;
      if PrevHeap = nil then
        Heap.CollectIfNeeded;
    end;
    try
      Result := ExecStmt(Node, Env, ACompletion);
    except
      Result := False;
    end;
  finally
    GDirectEvalActive := PrevDirectEval;
    if RootedEnv then
      Heap.RemoveRoot(Env);
    PopStrictMode(PrevStrict2);
    PopErrorCtor(PrevErrVal, PrevErrSet);
    ClearPendingThrow;
    GpJsPopGCHeap(PrevHeap);
  end;
end;

class function TGpJsEvaluator.ExecSource(const Source: string; const Env: IGpJsEnvironment): TGpJsEvalResult;
var
  Parsed: TGpJsParseResult;
begin
  Parsed := TGpJsParser.ParseProgram(Source);
  if not Parsed.IsOk then
  begin
    Result := TGpJsEvalResult.Err(Parsed.Error);
    Exit;
  end;
  Result := Execute(Parsed.Value, Env);
end;

function PatternHasParameterExpression(const APattern: TGpJsNode): Boolean;
begin
  if APattern.Kind in [gpJsNodeWithDefault, gpJsNodeComputedKey] then
    Exit(True);
  if (APattern.Kind = gpJsNodePatternProperty) and (Length(APattern.Children) > 2) then
    Exit(True);
  for var Child in APattern.Children do
    if PatternHasParameterExpression(Child) then
      Exit(True);
  Result := False;
end;

function PrepareCallEnv(const Func: TGpJsFunction; const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out ACallEnv: IGpJsEnvironment;
  const ANewTarget: TGpJsValue): Boolean; forward;

constructor TGpJsGeneratorThread.CreateSuspended(const AGen: TGpJsGeneratorObject);
begin
  inherited Create(True);
  FGen := AGen;
end;

procedure TGpJsGeneratorThread.Execute;
begin
  FGen.ThreadMain;
end;

constructor TGpJsGeneratorObject.Create(const AFunc: TGpJsFunction;
  const ACallEnv: IGpJsEnvironment);
begin
  inherited Create;
  var ProtoValue: TGpJsValue;
  var Proto: IGpJsObject;
  if AFunc.TryGet('prototype', ProtoValue) and TryAsJsObject(ProtoValue, Proto) then
    TrySetPrototype(Proto)
  else
  begin
    if AFunc.IsAsync then
      Proto := IntrinsicPrototype(AFunc.Scope, 'AsyncGenerator')
    else
      Proto := IntrinsicPrototype(AFunc.Scope, 'Iterator');
    if Proto <> nil then
      TrySetPrototype(Proto);
  end;
  FGCHeap := GpJsCurrentGCHeap;
  FFunc := AFunc;
  FCallEnv := ACallEnv;
  FThread := nil;
  FState := 0;
  FExecuting := False;
  FResumeMode := 0;
  FFinalIsThrow := False;
  FYieldValue := TGpJsValue.MakeUndefined;
  FYieldPassthrough := nil;
  FResumeValue := TGpJsValue.MakeUndefined;
  FFinalValue := TGpJsValue.MakeUndefined;
  FResumeEvent := TEvent.Create(nil, False, False, '');
  FYieldEvent := TEvent.Create(nil, False, False, '');
  if AFunc.IsAsync then
  begin
    FRequests := TQueue<TAsyncRequest>.Create;
    Exit;
  end;
  DefineOwnProperty('next', TGpJsValue.MakeObject(TGpJsNativeFunction.Create('next',
    function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
      out AResult2: TGpJsValue): Boolean
    var
      SendVal: TGpJsValue;
    begin
      SendVal := TGpJsValue.MakeUndefined;
      if Length(AArgs2) > 0 then
        SendVal := AArgs2[0];
      Result := Self.NextCalling(SendVal, AResult2);
    end, 1)), True, False, True);
  DefineOwnProperty('throw', TGpJsValue.MakeObject(TGpJsNativeFunction.Create('throw',
    function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
      out AResult2: TGpJsValue): Boolean
    var
      ThrownVal: TGpJsValue;
    begin
      ThrownVal := TGpJsValue.MakeUndefined;
      if Length(AArgs2) > 0 then
        ThrownVal := AArgs2[0];
      Result := Self.ThrowCalling(ThrownVal, AResult2);
    end, 1)), True, False, True);
  DefineOwnProperty('return', TGpJsValue.MakeObject(TGpJsNativeFunction.Create('return',
    function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
      out AResult2: TGpJsValue): Boolean
    var
      RetVal: TGpJsValue;
    begin
      RetVal := TGpJsValue.MakeUndefined;
      if Length(AArgs2) > 0 then
        RetVal := AArgs2[0];
      Result := Self.ReturnCalling(RetVal, AResult2);
    end, 1)), True, False, True);
  // 44.f: generator objects are their own iterators.
  DefineOwnByKey(GpJsWellKnownSymbol('iterator'),
    TGpJsValue.MakeObject(TGpJsNativeFunction.Create('[Symbol.iterator]',
      function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
        out AResult2: TGpJsValue): Boolean
      begin
        AResult2 := AThis2;
        Result := True;
      end, 0)), True, False, True);
end;

procedure TGpJsGeneratorObject.ShutdownThread;
begin
  if FAsyncFrame <> nil then
    FAsyncFrame.AsyncStop;
  if FThread <> nil then
  begin
    if FState <> 2 then
    begin
      FResumeMode := 2;
      FResumeValue := TGpJsValue.MakeUndefined;
      FResumeEvent.SetEvent;
    end;
    FThread.WaitFor;
    FThread.Free;
    FThread := nil;
  end;
end;

destructor TGpJsGeneratorObject.Destroy;
begin
  ShutdownThread;
  FResumeEvent.Free;
  FYieldEvent.Free;
  FRequests.Free;
  inherited Destroy;
end;

function TGpJsGeneratorObject.ResultObject(const AValue: TGpJsValue;
  const ADone: Boolean): TGpJsValue;
var
  Obj: IGpJsObject;
begin
  if FRequests <> nil then
    Exit(MakeIteratorResult(AValue, ADone));
  Obj := TGpJsObject.Create;
  Obj.SetProperty('value', AValue);
  Obj.SetProperty('done', TGpJsValue.MakeBoolean(ADone));
  Result := TGpJsValue.MakeObject(Obj);
end;

procedure TGpJsGeneratorObject.TraceGC(const ATracer: IGpJsGCTracer);
begin
  inherited TraceGC(ATracer);
  if FFunc <> nil then
    ATracer.VisitObject(FFunc);
  ATracer.VisitValue(FYieldValue); // also traces the passthrough result
  ATracer.VisitValue(FResumeValue);
  ATracer.VisitValue(FFinalValue);
  ATracer.VisitValue(FAsyncFrameValue);
  if FRequests <> nil then
    for var Request in FRequests do
    begin
      ATracer.VisitValue(Request.Value);
      ATracer.VisitValue(Request.Promise);
    end;
  if FCallEnv <> nil then
    ATracer.VisitObject(FCallEnv);
end;

procedure TGpJsGeneratorObject.ClearGCEdges;
begin
  inherited ClearGCEdges;
  // Join a suspended thread while the heap is still alive (its
  // epilogue pops frame roots and may run finally-block JS).
  ShutdownThread;
  FFunc := nil;
  FYieldValue := TGpJsValue.MakeUndefined;
  FYieldPassthrough := nil;
  FResumeValue := TGpJsValue.MakeUndefined;
  FFinalValue := TGpJsValue.MakeUndefined;
  FCallEnv := nil;
  FAsyncFrame := nil;
  FAsyncFrameValue := TGpJsValue.MakeUndefined;
  if FRequests <> nil then
    FRequests.Clear;
end;

procedure TGpJsGeneratorObject.ThreadMain;
var
  CallEnv: IGpJsEnvironment;
  Completion: TGpJsCompletion;
  OkExec: Boolean;
  PrevHeap: TGpJsGCHeap;
  PrevErrVal: TGpJsValue;
  PrevErrSet: Boolean;
begin
  if FRequests <> nil then
  begin
    AsyncThreadMain;
    Exit;
  end;
  GCurrentGenerator := Self;
  CallEnv := FCallEnv;
  PrevErrVal := TGpJsValue.MakeUndefined;
  PrevErrSet := False;
  PrevHeap := GpJsPushGCHeap(FGCHeap);
  var Heap := FGCHeap;
  PushEnvRoot(CallEnv);
  if Heap <> nil then
    Heap.EnterUntracedFrame;
  try
    var FunctionRoot, ErrorRoot: TJsTemporaryRoot;
    Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
    try
      PushErrorCtorFromEnv(CallEnv, PrevErrVal, PrevErrSet);
      FunctionRoot.Pin(Heap, TGpJsValue.MakeObject(FFunc));
      ErrorRoot.Pin(Heap, GErrorCtorVal);
      var PrevStrictG: Boolean;
      PushStrictMode(FFunc.Body.StrictMode, PrevStrictG);
      try
        Inc(GFunctionDepth);
        try
          OkExec := ExecFunctionBody(FFunc, CallEnv, Completion, Heap <> nil);
        finally
          Dec(GFunctionDepth);
        end;
      finally
        PopStrictMode(PrevStrictG);
      end;
    except
      OkExec := False;
    end;
    FState := 2;
    if not OkExec then
    begin
      FFinalIsThrow := True;
      FFinalValue := TGpJsValue.MakeString('Generator execution failed (staged)');
    end
    else
      case Completion.Kind of
        gpJsCompletionReturn:
          FFinalValue := Completion.Value;
        gpJsCompletionNormal:
          FFinalValue := TGpJsValue.MakeUndefined;
        gpJsCompletionThrow:
          begin
            FFinalIsThrow := True;
            FFinalValue := Completion.Value;
          end;
      else
        begin
          FFinalIsThrow := True;
          FFinalValue := TGpJsValue.MakeString('break/continue outside loop or label');
        end;
      end;
  finally
    PopEnvRoot(CallEnv);
    FCallEnv := nil;
    if CallEnv <> nil then
      CallEnv.Shutdown;
    PopErrorCtor(PrevErrVal, PrevErrSet);
    if Heap <> nil then
      Heap.LeaveUntracedFrame;
    GpJsPopGCHeap(PrevHeap);
    GCurrentGenerator := nil;
    FExecuting := False;
    FYieldEvent.SetEvent;
  end;
end;

constructor TGpJsAsyncThread.CreateSuspended(const APromise: TGpJsPromise);
begin
  inherited Create(True);
  FPromise := APromise;
end;

class procedure TGpJsEvaluator.InstantiateModule(const Node: TGpJsNode;
  const Env: IGpJsEnvironment);
begin
  HoistVarNames(Node, Env);
  PredeclareLexicals(Node.Children, Env);
  for var Stmt in Node.Children do
    if Stmt.Kind = gpJsNodeFunctionDecl then
    begin
      var Func := MakeFunctionObject(Stmt, Env);
      if Stmt.Text = '#default' then
        Func.DefineOwnProperty('name', TGpJsValue.MakeString('default'), False, False, True);
      Env.Define(Stmt.Text, TGpJsValue.MakeObject(Func));
    end;
end;

procedure TGpJsGeneratorObject.UnrootAsync;
begin
  if FAsyncRooted then
  begin
    FAsyncRooted := False;
    FGCHeap.RemoveRoot(Self);
  end;
end;

function CreateDynamicAsyncFunction(const AScope: IGpJsScope; const AName, AKind: string;
  const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  var Params, Body, Text: string;
  for var I := 0 to High(AArgs) do
  begin
    if not JsToString(AArgs[I], Text) then
      Exit(False);
    if I = High(AArgs) then
      Body := Text
    else
    begin
      if I <> 0 then
        Params := Params + ',';
      Params := Params + Text;
    end;
  end;
  var Func := TGpJsEvaluator.MakeFunctionFromSource(Params, Body, AScope, AKind);
  if Func = nil then
    Exit(FailSyntaxError(TGpJsEnvironment.FromScope(AScope), 'Invalid async function source'));
  var Target: IGpJsObject;
  var ParentValue: TGpJsValue;
  var Parent: IGpJsObject;
  if TryAsJsObject(ANewTarget, Target) then
  begin
    if Target.TryGet('prototype', ParentValue) then
      TryAsJsObject(ParentValue, Parent);
    if Parent = nil then
    begin
      var TargetFn: TGpJsFunction;
      var TargetRealm: IGpJsScope;
      if TryAsJsFunction(ANewTarget, TargetFn) and TargetFn.GetFunctionRealm(TargetRealm) then
        Parent := IntrinsicPrototype(TargetRealm, AName);
    end;
    if Parent <> nil then
      Func.TrySetPrototype(Parent);
  end;
  if GpJsHasPendingThrow then
    Exit(False);
  AResult := TGpJsValue.MakeObject(Func);
  Result := True;
end;

procedure GpJsInstallAsyncIntrinsics(const AScope: IGpJsScope);
var
  GeneratorPrototype: IGpJsObject;

  procedure InstallMethod(const AName: string; const AMode: Integer);
  begin
    var Native := TGpJsNativeFunction.Create(AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        var First := TGpJsValue.MakeUndefined;
        if Length(AArgs) <> 0 then
          First := AArgs[0];
        if AThis.ObjectValue is TGpJsGeneratorObject then
        begin
          var Generator := AThis.ObjectValue as TGpJsGeneratorObject;
          if Generator.FRequests <> nil then
          begin
            AResult := Generator.EnqueueAsync(AMode, First);
            Exit(True);
          end;
        end;
        var Rejected := TGpJsPromise.CreateWithProto(IntrinsicPrototype(AScope, 'Promise'));
        var Reason: TGpJsValue;
        GpJsMakeTypeErrorValue('Async generator method called on an incompatible receiver', Reason);
        Rejected.RejectValue(Reason);
        AResult := TGpJsValue.MakeObject(Rejected);
        Result := True;
      end, 1, AScope);
    Native.TrySetPrototype(IntrinsicPrototype(AScope, 'Function'));
    GeneratorPrototype.DefineOwnProperty(AName, TGpJsValue.MakeObject(Native), True, False, True);
  end;

  procedure InstallConstructor(const AName, AKind: string; const AGenerator: Boolean);
  begin
    var Prototype: IGpJsObject := TGpJsObject.Create;
    Prototype.TrySetPrototype(IntrinsicPrototype(AScope, 'Function'));
    Prototype.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'), TGpJsValue.MakeString(AName),
      False, False, True);
    AScope.DefineConst('#intrinsic:' + AName, TGpJsValue.MakeObject(Prototype));
    var Ctor := TGpJsNativeFunction.Create(AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := CreateDynamicAsyncFunction(AScope, AName, AKind,
          TGpJsValue.MakeUndefined, AArgs, AResult);
      end, 1, AScope);
    Ctor.SetConstructible(True);
    Ctor.SetConstructImpl(
      function(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := CreateDynamicAsyncFunction(AScope, AName, AKind, ANewTarget, AArgs, AResult);
      end);
    var FunctionCtor: TGpJsValue;
    var Parent: IGpJsObject;
    if AScope.TryGet('Function', FunctionCtor) and TryAsJsObject(FunctionCtor, Parent) then
      Ctor.TrySetPrototype(Parent);
    Ctor.DefineOwnProperty('prototype', TGpJsValue.MakeObject(Prototype), False, False, False);
    Prototype.DefineOwnProperty('constructor', TGpJsValue.MakeObject(Ctor), False, False, True);
    if AGenerator then
    begin
      Prototype.DefineOwnProperty('prototype', TGpJsValue.MakeObject(GeneratorPrototype),
        False, False, True);
      GeneratorPrototype.DefineOwnProperty('constructor', TGpJsValue.MakeObject(Prototype),
        False, False, True);
    end;
  end;

begin
  var IteratorPrototype: IGpJsObject := TGpJsObject.Create;
  IteratorPrototype.TrySetPrototype(IntrinsicPrototype(AScope, 'Object'));
  var IteratorMethod := TGpJsNativeFunction.Create('[Symbol.asyncIterator]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := AThis;
      Result := True;
    end, 0, AScope);
  IteratorMethod.TrySetPrototype(IntrinsicPrototype(AScope, 'Function'));
  IteratorPrototype.DefineOwnByKey(GpJsWellKnownSymbol('asyncIterator'),
    TGpJsValue.MakeObject(IteratorMethod), True, False, True);
  AScope.DefineConst('#intrinsic:AsyncIterator', TGpJsValue.MakeObject(IteratorPrototype));
  GeneratorPrototype := TGpJsObject.Create;
  GeneratorPrototype.TrySetPrototype(IteratorPrototype);
  GeneratorPrototype.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('AsyncGenerator'), False, False, True);
  AScope.DefineConst('#intrinsic:AsyncGenerator', TGpJsValue.MakeObject(GeneratorPrototype));
  InstallMethod('next', 0);
  InstallMethod('throw', 1);
  InstallMethod('return', 2);
  InstallConstructor('AsyncFunction', 'async function', False);
  InstallConstructor('AsyncGeneratorFunction', 'async function*', True);
end;

function TGpJsGeneratorObject.EnqueueAsync(const AMode: Integer;
  const AValue: TGpJsValue): TGpJsValue;
begin
  var Request: TAsyncRequest;
  Request.Mode := AMode;
  Request.Value := AValue;
  var Promise := TGpJsPromise.CreateWithProto(IntrinsicPrototype(FFunc.Scope, 'Promise'));
  Request.Promise := TGpJsValue.MakeObject(Promise);
  Result := Request.Promise;
  if (FState = 2) and (FRequests.Count = 0) and (AMode <> 2) then
  begin
    if AMode = 1 then
      Promise.RejectValue(AValue)
    else
      Promise.ResolveValue(ResultObject(TGpJsValue.MakeUndefined, True));
    Exit;
  end;
  FRequests.Enqueue(Request);
  GpJsGCBarrierValue(Self, Request.Value);
  GpJsGCBarrierValue(Self, Request.Promise);
  if not FAsyncRooted and (FGCHeap <> nil) then
  begin
    FAsyncRooted := True;
    FGCHeap.AddRoot(Self);
  end;
  if (FAsyncFrame = nil) or FAsyncFrame.AsyncIsDone then
  begin
    if FAsyncFrame <> nil then
      FAsyncFrame.AsyncStop;
    FAsyncFrame := TGpJsPromise.CreateWithProto;
    FAsyncFrameValue := TGpJsValue.MakeObject(FAsyncFrame);
    GpJsGCBarrierValue(Self, FAsyncFrameValue);
    FAsyncFrame.AsyncInit(nil, TGpJsValue.MakeObject(Self), nil, False);
    var Worker := TGpJsGeneratorThread.CreateSuspended(Self);
    FAsyncFrame.AsyncSetThread(Worker);
    Worker.Start;
    FAsyncFrame.AsyncWaitSegment;
  end
  else if FAsyncIdle then
  begin
    FAsyncIdle := False;
    FAsyncFrame.ResumeAsync(False, TGpJsValue.MakeUndefined);
  end;
end;

procedure TGpJsGeneratorObject.FinishAsyncRequest(const AValue: TGpJsValue;
  const ADone, ARejected: Boolean);
begin
  var Request := FRequests.Dequeue;
  var Promise: TGpJsPromise;
  GpJsTryPromise(Request.Promise, Promise);
  if ARejected then
    Promise.RejectValue(AValue)
  else
    Promise.ResolveValue(ResultObject(AValue, ADone));
end;

procedure TGpJsGeneratorObject.AsyncThreadMain;
begin
  var Previous := GpJsPushGCHeap(FGCHeap);
  GCurrentGenerator := Self;
  GCurrentAsync := FAsyncFrame;
  var CallEnv := FCallEnv;
  if CallEnv = nil then
    CallEnv := TGpJsEnvironment.FromScope(FFunc.Scope);
  PushEnvRoot(CallEnv);
  var PreviousError: TGpJsValue;
  var HadPreviousError: Boolean;
  PushErrorCtorFromEnv(CallEnv, PreviousError, HadPreviousError);
  var PreviousStrict: Boolean;
  PushStrictMode(FFunc.Body.StrictMode, PreviousStrict);
  var Heap := FGCHeap;
  if Heap <> nil then
    Heap.EnterUntracedFrame;
  try
    if (FState = 0) and (FRequests.Peek.Mode = 0) then
    begin
      FState := 1;
      Inc(GFunctionDepth);
      var Completion: TGpJsCompletion;
      var Executed: Boolean;
      try
        try
          Executed := ExecFunctionBody(FFunc, CallEnv, Completion);
        except
          Executed := False;
        end;
      finally
        Dec(GFunctionDepth);
      end;
      FState := 2;
      if FRequests.Count = 0 then
        Exit;
      if not Executed then
      begin
        var Reason: TGpJsValue;
        if not GpJsTakePendingThrow(Reason) then
          GpJsMakeTypeErrorValue('Async generator execution failed', Reason);
        FinishAsyncRequest(Reason, True, True);
      end
      else
      begin
        if Completion.Kind = gpJsCompletionNormal then
          Completion.Value := TGpJsValue.MakeUndefined;
        FinishAsyncRequest(Completion.Value, True, Completion.Kind = gpJsCompletionThrow);
      end;
    end;
    FState := 2;
    while FRequests.Count > 0 do
    begin
      var Request := FRequests.Peek;
      case Request.Mode of
        0: FinishAsyncRequest(TGpJsValue.MakeUndefined, True, False);
        1: FinishAsyncRequest(Request.Value, True, True);
        2:
          begin
            var Value := Request.Value;
            var Rejected := not AwaitAsyncValue(CallEnv, Value);
            if Rejected then
              GpJsTakePendingThrow(Value);
            FinishAsyncRequest(Value, True, Rejected);
          end;
      end;
    end;
  finally
    FCallEnv := nil;
    PopStrictMode(PreviousStrict);
    PopErrorCtor(PreviousError, HadPreviousError);
    PopEnvRoot(CallEnv);
    UnrootAsync;
    GCurrentGenerator := nil;
    GCurrentAsync := nil;
    if Heap <> nil then
      Heap.LeaveUntracedFrame;
    GpJsPopGCHeap(Previous);
    FAsyncFrame.AsyncSignalDone;
  end;
end;

class function TGpJsEvaluator.ExecuteModule(const Node: TGpJsNode;
  const Env: IGpJsEnvironment): TGpJsValue;
begin
  var Promise := TGpJsPromise.CreateWithProto(IntrinsicPrototype(Env.Scope, 'Promise'));
  Promise.AsyncInit(nil, TGpJsValue.MakeUndefined, nil);
  var Worker := TGpJsAsyncThread.CreateSuspended(Promise);
  Worker.FModuleBody := Node;
  Worker.FModuleEnv := Env;
  Promise.AsyncSetThread(Worker);
  Worker.Start;
  Promise.AsyncWaitSegment;
  Result := TGpJsValue.MakeObject(Promise);
end;

procedure TGpJsAsyncThread.Execute;
begin
  ThreadMain;
end;

procedure TGpJsAsyncThread.ThreadMain;
var
  CallEnv: IGpJsEnvironment;
  Completion: TGpJsCompletion;
  Prepared, OkExec: Boolean;
  PrevHeap: TGpJsGCHeap;
  PrevErrVal: TGpJsValue;
  PrevErrSet: Boolean;
  Reason: TGpJsValue;
begin
  GCurrentAsync := FPromise;
  CallEnv := nil;
  PrevErrVal := TGpJsValue.MakeUndefined;
  PrevErrSet := False;
  PrevHeap := GpJsPushGCHeap(FPromise.GCHeap);
  var Heap := FPromise.GCHeap;
  if Heap <> nil then
    Heap.EnterUntracedFrame;
  try
    Prepared := False;
    OkExec := False;
    Completion := TGpJsCompletion.Normal(TGpJsValue.MakeUndefined);
    try
      if FModuleEnv <> nil then
      begin
        CallEnv := FModuleEnv;
        PushEnvRoot(CallEnv);
        Prepared := True;
      end
      else
        Prepared := PrepareCallEnv(FPromise.AsyncFunc, FPromise.AsyncThis,
          FPromise.AsyncArgs, CallEnv, TGpJsValue.MakeUndefined);
      if Prepared then
        FPromise.AsyncSetCallEnv(CallEnv);
      if Prepared then
      begin
        PushErrorCtorFromEnv(CallEnv, PrevErrVal, PrevErrSet);
        var PrevStrictA: Boolean;
        if FModuleEnv <> nil then
          PushStrictMode(True, PrevStrictA)
        else
          PushStrictMode(FPromise.AsyncFunc.Body.StrictMode, PrevStrictA);
        try
          Inc(GFunctionDepth);
          try
            if FModuleEnv <> nil then
              OkExec := ExecStmtList(FModuleBody.Children, CallEnv, Completion, CallEnv, True)
            else
              OkExec := ExecFunctionBody(FPromise.AsyncFunc, CallEnv, Completion);
          finally
            Dec(GFunctionDepth);
          end;
        finally
          PopStrictMode(PrevStrictA);
        end;
      end;
    except
      OkExec := False;
    end;
    // Settle the returned promise from the body outcome (45):
    // return adopts through ResolveValue, throw rejects with the
    // thrown value's identity, infrastructure failures reject
    // with the pending TypeError.
    if (not Prepared) or (not OkExec) then
    begin
      if GpJsTakePendingThrow(Reason) then
        FPromise.RejectValue(Reason)
      else
      begin
        var TE: TGpJsValue;
        FailTypeError('async function execution failed');
        if GpJsTakePendingThrow(TE) then
          FPromise.RejectValue(TE)
        else
          FPromise.RejectValue(
            TGpJsValue.MakeString('async function execution failed'));
      end;
    end
    else
      case Completion.Kind of
        gpJsCompletionReturn:
          FPromise.ResolveValue(Completion.Value);
        gpJsCompletionNormal:
          FPromise.ResolveValue(TGpJsValue.MakeUndefined);
        gpJsCompletionThrow:
          FPromise.RejectValue(Completion.Value);
      else
        var TE2: TGpJsValue;
        FailTypeError('break/continue outside loop or label');
        if GpJsTakePendingThrow(TE2) then
          FPromise.RejectValue(TE2)
        else
          FPromise.RejectValue(TGpJsValue.MakeString(
            'break/continue outside loop or label'));
      end;
  finally
    PopEnvRoot(CallEnv);
    FPromise.AsyncSetCallEnv(nil);
    if CallEnv <> nil then
      CallEnv.Shutdown;
    FModuleEnv := nil;
    FModuleBody := Default(TGpJsNode);
    PopErrorCtor(PrevErrVal, PrevErrSet);
    GCurrentAsync := nil;
    if Heap <> nil then
      Heap.LeaveUntracedFrame;
    GpJsPopGCHeap(PrevHeap);
    FPromise.AsyncSignalDone;
  end;
end;

function TGpJsGeneratorObject.Suspend(const AValue: TGpJsValue;
  out ASendValue: TGpJsValue; out AMode: Integer;
  const AAwaitValue, ATracedStack: Boolean): Boolean;
begin
  if FRequests <> nil then
  begin
    var Value := AValue;
    if AAwaitValue and not AwaitAsyncValue(FCallEnv, Value) then
      Exit(False);
    FinishAsyncRequest(Value, False, False);
    if FRequests.Count = 0 then
    begin
      FAsyncIdle := True;
      UnrootAsync;
      FAsyncFrame.AsyncSuspend(AMode, ASendValue);
      if AMode = 2 then
      begin
        GpJsSetPendingThrow(TGpJsValue.MakeString('Async generator abandoned'));
        Exit(False);
      end;
    end;
    var Request := FRequests.Peek;
    AMode := Request.Mode;
    ASendValue := Request.Value;
    if (AMode = 2) and not AwaitAsyncValue(FCallEnv, ASendValue) then
    begin
      AMode := 1;
      GpJsTakePendingThrow(ASendValue);
    end;
    Exit(True);
  end;
  FYieldValue := AValue;
  FYieldPassthrough := nil;
  FState := 1;
  FExecuting := False;
  // A statement-position yield on an audited path has published its
  // value and pinned the live temporaries before handing off control.
  var Heap := GpJsCurrentGCHeap;
  if ATracedStack then
    Heap.LeaveUntracedFrame;
  try
    FYieldEvent.SetEvent;
    FResumeEvent.WaitFor(INFINITE);
  finally
    if ATracedStack then
      Heap.EnterUntracedFrame;
  end;
  ASendValue := FResumeValue;
  AMode := FResumeMode;
  Result := True;
end;

function TGpJsGeneratorObject.SuspendResult(const AResultObj: IGpJsObject;
  out ASendValue: TGpJsValue; out AMode: Integer): Boolean;
begin
  FYieldValue := TGpJsValue.MakeObject(AResultObj);
  FYieldPassthrough := AResultObj;
  FState := 1;
  FExecuting := False;
  FYieldEvent.SetEvent;
  FResumeEvent.WaitFor(INFINITE);
  ASendValue := FResumeValue;
  AMode := FResumeMode;
  Result := True;
end;

function TGpJsGeneratorObject.YieldedResult: TGpJsValue;
begin
  if FYieldPassthrough <> nil then
  begin
    Result := TGpJsValue.MakeObject(FYieldPassthrough);
    FYieldPassthrough := nil;
  end
  else
    Result := ResultObject(FYieldValue, False);
end;

function TGpJsGeneratorObject.NextCalling(const ASend: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if FState = 2 then
  begin
    AResult := ResultObject(TGpJsValue.MakeUndefined, True);
    Exit;
  end;
  if FExecuting then
    Exit(FailTypeError('Generator is already executing'));
  FExecuting := True;
  if FState = 0 then
  begin
    FState := 1;
    FThread := TGpJsGeneratorThread.CreateSuspended(Self);
    FThread.Start;
  end
  else
  begin
    FResumeMode := 0;
    FResumeValue := ASend;
    FResumeEvent.SetEvent;
  end;
  FYieldEvent.WaitFor(INFINITE);
  if FState = 2 then
  begin
    if FFinalIsThrow then
    begin
      GpJsSetPendingThrow(FFinalValue);
      Result := False;
    end
    else
      AResult := ResultObject(FFinalValue, True);
  end
  else
    AResult := YieldedResult;
end;

function TGpJsGeneratorObject.ThrowCalling(const AThrown: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if FState = 2 then
  begin
    GpJsSetPendingThrow(AThrown);
    Exit(False);
  end;
  if FState = 0 then
  begin
    FState := 2;
    FCallEnv := nil;
    GpJsSetPendingThrow(AThrown);
    Exit(False);
  end;
  if FExecuting then
    Exit(FailTypeError('Generator is already executing'));
  FExecuting := True;
  FResumeMode := 1;
  FResumeValue := AThrown;
  FResumeEvent.SetEvent;
  FYieldEvent.WaitFor(INFINITE);
  if FState = 2 then
  begin
    if FFinalIsThrow then
    begin
      GpJsSetPendingThrow(FFinalValue);
      Result := False;
    end
    else
      AResult := ResultObject(FFinalValue, True);
  end
  else
    AResult := YieldedResult;
end;

function TGpJsGeneratorObject.ReturnCalling(const AValue: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if FState = 2 then
  begin
    AResult := ResultObject(AValue, True);
    Exit;
  end;
  if FState = 0 then
  begin
    FState := 2;
    FCallEnv := nil;
    AResult := ResultObject(AValue, True);
    Exit;
  end;
  if FExecuting then
    Exit(FailTypeError('Generator is already executing'));
  FExecuting := True;
  FResumeMode := 2;
  FResumeValue := AValue;
  FResumeEvent.SetEvent;
  FYieldEvent.WaitFor(INFINITE);
  if FState = 2 then
  begin
    if FFinalIsThrow then
    begin
      GpJsSetPendingThrow(FFinalValue);
      Result := False;
    end
    else
      AResult := ResultObject(FFinalValue, True);
  end
  else
    AResult := YieldedResult;
end;

function PrepareCallEnv(const Func: TGpJsFunction; const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out ACallEnv: IGpJsEnvironment;
  const ANewTarget: TGpJsValue): Boolean;
var
  ArgVal: TGpJsValue;
  RestArgs: TArray<TGpJsValue>;
  I: Integer;
begin
  ACallEnv := nil;
  Result := False;
  try
    ACallEnv := TGpJsEnvironment.CreateFrame(nil, Func.Scope);
    if not Func.IsArrow then
    begin
      var ThisVal := AThis;
      if not Func.Body.StrictMode then
      begin
        if ThisVal.IsNullish then
        begin
          var GlobalVal: TGpJsValue;
          if (Func.Scope <> nil) and Func.Scope.TryGet('globalThis', GlobalVal) and GlobalVal.IsObject then
            ThisVal := GlobalVal;
        end
        else if not ThisVal.IsObject then
          ThisVal := GpJsWrapPrimitive(PrimitivePrototype(ACallEnv, ThisVal), ThisVal);
      end;
      ACallEnv.Define('this', ThisVal);
      ACallEnv.Define('new.target', ANewTarget);
      ACallEnv.Define('arguments', TGpJsValue.MakeObject(MakeArrayLike(AArgs)));
      var SuperDepth := Ord(Func.HomePrototype <> nil);
      if Func.IsClass and Func.IsDerived then
        SuperDepth := 2;
      ACallEnv.Define('#eval-super-depth', TGpJsValue.MakeNumber(SuperDepth));
      ACallEnv.Define('#eval-class-initializer', TGpJsValue.MakeBoolean(False));
    end;
    // 43.f class environment bindings (super lookup starts at
    // __superProto; __classFunc/__fieldsDone drive field initialization
    // after super() in derived constructors).
    if Func.IsClass then
    begin
      ACallEnv.Define('__classFunc', TGpJsValue.MakeObject(Func));
      ACallEnv.Define('__fieldsDone', TGpJsValue.MakeBoolean(False));
      if Func.SuperConstructor <> nil then
        ACallEnv.Define('__superCtor', TGpJsValue.MakeObject(Func.SuperConstructor))
      else
        ACallEnv.Define('__superCtor', TGpJsValue.MakeUndefined);
      if (Func.HomePrototype <> nil) and (Func.HomePrototype.Prototype <> nil) then
        ACallEnv.Define('__superProto', TGpJsValue.MakeObject(Func.HomePrototype.Prototype))
      else
        ACallEnv.Define('__superProto', TGpJsValue.MakeNull);
      if not Func.IsDerived then
      begin
        var ThisObj: IGpJsObject;
        if not TryAsJsObject(AThis, ThisObj) then
          Exit;
        if not RunInstanceElements(Func, ThisObj) then
          Exit;
        ACallEnv.Define('__fieldsDone', TGpJsValue.MakeBoolean(True));
      end;
    end
    else if Func.HomePrototype <> nil then
    begin
      ACallEnv.Define('__superCtor', TGpJsValue.MakeUndefined);
      ACallEnv.Define('__classFunc', TGpJsValue.MakeUndefined);
      ACallEnv.Define('__fieldsDone', TGpJsValue.MakeBoolean(True));
      if Func.HomePrototype.Prototype <> nil then
        ACallEnv.Define('__superProto',
          TGpJsValue.MakeObject(Func.HomePrototype.Prototype))
      else
        ACallEnv.Define('__superProto', TGpJsValue.MakeUndefined);
    end;
    var HasInitializer := False;
    var HasParameterExpressions := False;
    for I := 0 to High(Func.ParamDefaults) do
    begin
      HasParameterExpressions := HasParameterExpressions or
        (Func.ParamDefaults[I].Kind <> gpJsNodeInvalid) or
        ((I <= High(Func.ParamPatterns)) and PatternHasParameterExpression(Func.ParamPatterns[I]));
      HasInitializer := HasInitializer or HasParameterExpressions or (Func.Parameters[I] = '');
    end;
    var ParamNames: TArray<string>;
    if HasInitializer then
    begin
      ACallEnv.Define('#parameter-initializers', TGpJsValue.MakeBoolean(True));
      var Names := TDictionary<string, Boolean>.Create;
      try
        for I := 0 to High(Func.Parameters) do
          if Func.Parameters[I] <> '' then
            Names.AddOrSetValue(Func.Parameters[I], True)
          else
            CollectBoundNames(Func.ParamPatterns[I], Names);
        ParamNames := Names.Keys.ToArray;
        for var Name in ParamNames do
        begin
          ACallEnv.Define(Name, TGpJsValue.MakeUndefined);
          ACallEnv.Define('#tdz:' + Name, TGpJsValue.MakeBoolean(True));
          ACallEnv.Scope.MarkLexical(Name);
        end;
      finally
        Names.Free;
      end;
    end;
    for I := 0 to High(Func.Parameters) do
    begin
      if I = Func.RestIndex then
      begin
        RestArgs := nil;
        if I <= High(AArgs) then
        begin
          SetLength(RestArgs, Length(AArgs) - I);
          for var J := I to High(AArgs) do
            RestArgs[J - I] := AArgs[J];
        end;
        ArgVal := MakeRestArray(RestArgs, ACallEnv);
      end
      else if I <= High(AArgs) then
        ArgVal := AArgs[I]
      else
        ArgVal := TGpJsValue.MakeUndefined;
      if ArgVal.IsUndefined and (I <= High(Func.ParamDefaults)) and
        (Func.ParamDefaults[I].Kind <> gpJsNodeInvalid) then
      begin
        if not EvalNode(Func.ParamDefaults[I], ACallEnv, ArgVal) then
          Exit;
      end;
      if (I <= High(Func.ParamPatterns)) and
        (Func.ParamPatterns[I].Kind <> gpJsNodeInvalid) then
      begin
        if not BindPattern(Func.ParamPatterns[I], ArgVal, ACallEnv, False) then
          Exit;
      end
      else
      begin
        ACallEnv.Define(Func.Parameters[I], ArgVal);
        if HasInitializer then
          ACallEnv.Delete('#tdz:' + Func.Parameters[I]);
      end;
    end;
    if HasInitializer then
      ACallEnv.Delete('#parameter-initializers');
    if HasParameterExpressions then
    begin
      var ParamEnv := ACallEnv;
      ACallEnv := ParamEnv.CreateChild;
      HoistVarNames(Func.Body, ACallEnv);
      // Body vars that share a parameter name start with its value, but
      // closures made by parameter expressions retain the original binding.
      if not Func.IsArrow then
        ParamNames := ParamNames + ['arguments'];
      for var Name in ParamNames do
      begin
        var ParamValue, BodyValue: TGpJsValue;
        if ACallEnv.TryGetLocal(Name, BodyValue) and ParamEnv.TryGetLocal(Name, ParamValue) then
          ACallEnv.Define(Name, ParamValue);
      end;
    end
    else
      HoistVarNames(Func.Body, ACallEnv);
    // 44.c.3: the caller owns the matching PopEnvRoot (CallFunction
    // pops in its finally; the generator thread pops at thread end).
    // Pushed only on success so failure exits above stay root-free.
    PushEnvRoot(ACallEnv);
    Result := True;
  except
    Result := False;
  end;
end;

class function TGpJsEvaluator.CallFunction(const Func: TGpJsFunction;
  const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
begin
  Result := CallWithNewTarget(Func, AThis, TGpJsValue.MakeUndefined, AArgs, AResult);
end;

class function TGpJsEvaluator.CallWithNewTarget(const Func: TGpJsFunction;
  const AThis, ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
begin
  Result := CallWithCollection(Func, AThis, ANewTarget, AArgs, AResult, False);
end;

function CallWithCollection(const Func: TGpJsFunction;
  const AThis, ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue; const AAllowCollection: Boolean): Boolean;
var
  CallEnv: IGpJsEnvironment;
  Completion: TGpJsCompletion;
  PrevHeap, DeriveHeap: TGpJsGCHeap;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := False;
  if Func = nil then
    Exit;
  if ExecutionDeadlineExpired then
    Exit;
  // Direct Pascal calls run with no current heap: derive it by
  // walking the function's scope chain to a registered ancestor
  // (e.g. the realm global scope) so frames register in its realm.
  DeriveHeap := GpJsCurrentGCHeap;
  var ScopeCursor := Func.Scope;
  while (DeriveHeap = nil) and (ScopeCursor <> nil) do
  begin
    DeriveHeap := ScopeCursor.GCHeap;
    ScopeCursor := ScopeCursor.Parent;
  end;
  PrevHeap := GpJsPushGCHeap(DeriveHeap);
  // 44.g: realm TypeError for conversion/native failures raised
  // anywhere inside this call (pushed from the function's scope).
  var PrevErrVal: TGpJsValue;
  var PrevErrSet: Boolean;
  PushErrorCtorFromScope(Func.Scope, PrevErrVal, PrevErrSet);
  try
  try
    if Func.IsClass and ANewTarget.IsUndefined then
      Exit(FailTypeError('Class constructor requires new'));
    if Func.IsNative then
    begin
      var PrevNewTarget := GNativeNewTarget;
      GNativeNewTarget := ANewTarget;
      try
        Result := Func.InvokeNative(AThis, AArgs, AResult);
      finally
        GNativeNewTarget := PrevNewTarget;
      end;
      if not Result then
        EnsurePendingTypeError('Native function failed');
      Exit;
    end;
    if Func.IsGenerator then
    begin
      var PrevGeneratorStrict: Boolean;
      PushStrictMode(Func.Body.StrictMode, PrevGeneratorStrict);
      try
        if not PrepareCallEnv(Func, AThis, AArgs, CallEnv, ANewTarget) then
        begin
          EnsurePendingTypeError('Generator call preparation failed');
          Exit;
        end;
        try
          AResult := TGpJsValue.MakeObject(TGpJsGeneratorObject.Create(Func, CallEnv));
        finally
          PopEnvRoot(CallEnv);
        end;
      finally
        PopStrictMode(PrevGeneratorStrict);
      end;
      Result := True;
      Exit;
    end;
    if Func.IsAsync then
    begin
      // 45: an async call creates its promise, runs the body on a
      // dedicated thread up to the first await (or completion),
      // and returns the promise without waiting for later segments.
      var Proto: IGpJsObject := nil;
      var CtorVal: TGpJsValue;
      var CtorObj: IGpJsObject;
      if (Func.Scope <> nil) and Func.Scope.TryGet('Promise', CtorVal) and
        Supports(CtorVal.ObjectValue, IGpJsObject, CtorObj) then
      begin
        var ProtoVal: TGpJsValue;
        if CtorObj.TryGet('prototype', ProtoVal) and
          Supports(ProtoVal.ObjectValue, IGpJsObject, Proto) then
        begin
        end;
      end;
      var AP: TGpJsPromise := TGpJsPromise.CreateWithProto(Proto);
      AP.AsyncInit(Func, AThis, AArgs);
      var AThread := TGpJsAsyncThread.CreateSuspended(AP);
      AP.AsyncSetThread(AThread);
      AThread.Start;
      AP.AsyncWaitSegment;
      AResult := TGpJsValue.MakeObject(AP);
      Result := True;
      Exit;
    end;
    var PrevStrict: Boolean;
    PushStrictMode(Func.Body.StrictMode, PrevStrict);
    if not PrepareCallEnv(Func, AThis, AArgs, CallEnv, ANewTarget) then
    begin
      PopStrictMode(PrevStrict);
      EnsurePendingTypeError('Function call preparation failed');
      Exit;
    end;
    // PrepareCallEnv pushed the call frame root; pop on every path.
    try
      try
        Inc(GFunctionDepth);
        try
          var AllowCollection := AAllowCollection and (DeriveHeap <> nil) and
            (Func.GCHeap = DeriveHeap);
          var FunctionRoot, ErrorRoot: TJsTemporaryRoot;
          if AllowCollection then
          begin
            FunctionRoot.Pin(DeriveHeap, TGpJsValue.MakeObject(Func));
            // The caller on an audited path already roots its error constructor.
            if GErrorCtorVal.ObjectValue <> PrevErrVal.ObjectValue then
              ErrorRoot.Pin(DeriveHeap, GErrorCtorVal);
          end;
          if not ExecFunctionBody(Func, CallEnv, Completion, AllowCollection) then
          begin
            EnsurePendingTypeError('Function execution failed');
            Exit;
          end;
        finally
          Dec(GFunctionDepth);
        end;
        case Completion.Kind of
          gpJsCompletionReturn:
            begin
              AResult := Completion.Value;
              Result := True;
            end;
          gpJsCompletionNormal:
            Result := True; // AResult stays undefined
          gpJsCompletionThrow:
            begin
              // 44.g: the thrown value travels through the
              // pending channel with its identity intact.
              GpJsSetPendingThrow(Completion.Value);
              Result := False;
            end;
        else
          begin
            EnsurePendingTypeError('break/continue outside loop or label');
            Result := False;
          end;
        end;
        if Result and Func.IsDerived and not AResult.IsObject then
        begin
          if not AResult.IsUndefined then
            Exit(FailTypeError('Derived constructor returned a primitive'));
          if not CallEnv.TryGet('this', AResult) or not AResult.IsObject then
            Exit(FailReferenceError(CallEnv, 'Must call super before returning'));
        end;
      except
        EnsurePendingTypeError('Function execution failed');
        Result := False;
      end;
    finally
      PopEnvRoot(CallEnv);
      PopStrictMode(PrevStrict);
    end;
  except
    EnsurePendingTypeError('Function execution failed');
    Result := False;
  end;
  finally
    PopErrorCtor(PrevErrVal, PrevErrSet);
    GpJsPopGCHeap(PrevHeap);
  end;
end;

// 25.4.1.5 NewPromiseCapability: Construct(C, «executor») — create a
// new object with C's prototype, call C as a constructor with this =
// new object, return the result (or the new object if C returns a
// non-object). C must have IsConstructor = True.
class function TGpJsEvaluator.Construct(const Ctor: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  Result := ConstructWithNewTarget(Ctor, Ctor, AArgs, AResult);
end;

class function TGpJsEvaluator.ConstructWithNewTarget(
  const Ctor, ANewTarget: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  CtorFunc, NtFunc: TGpJsFunction;
  NewObj, NtObj: IGpJsObject;
  NewProto: IGpJsObject;
  ProtoVal: TGpJsValue;
  LitVal: TGpJsValue;
  RootScope: IGpJsScope;
  Intrinsic: string;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := False;
  if not TryAsJsFunction(Ctor, CtorFunc) then
  begin
    FailTypeError('Constructor is not a function');
    Exit;
  end;
  if not CtorFunc.IsConstructor then
  begin
    FailTypeError('Constructor is not constructible');
    Exit;
  end;
  if not TryAsJsFunction(ANewTarget, NtFunc) or not NtFunc.IsConstructor then
  begin
    FailTypeError('newTarget is not constructible');
    Exit;
  end;
  if CtorFunc.HasCustomConstruct then
  begin
    var PrevErrVal: TGpJsValue;
    var PrevErrSet: Boolean;
    PushErrorCtorFromScope(CtorFunc.Scope, PrevErrVal, PrevErrSet);
    try
      Result := CtorFunc.InvokeConstruct(ANewTarget, AArgs, AResult);
      if not Result then
        EnsurePendingTypeError('Construction failed');
    finally
      PopErrorCtor(PrevErrVal, PrevErrSet);
    end;
    Exit;
  end;
  if CtorFunc.IsDerived then
    Exit(CallWithNewTarget(CtorFunc, TGpJsValue.MakeUndefined, ANewTarget, AArgs, AResult));
  NewProto := nil;
  NtObj := NtFunc;
  if NtObj.TryGet('prototype', ProtoVal) then
    TryAsJsObject(ProtoVal, NewProto);
  if GpJsHasPendingThrow then
    Exit(False);
  if NewProto = nil then
  begin
    // GetPrototypeFromConstructor fallback: the newTarget realm's
    // intrinsic prototype for this constructor (its [[Scope]] root
    // is that realm's global scope).
    Intrinsic := 'Object';
    if CtorFunc.IsNative then
      Intrinsic := CtorFunc.Name;
    if not NtFunc.GetFunctionRealm(RootScope) then
      Exit(False);
    if RootScope = nil then
      if not CtorFunc.GetFunctionRealm(RootScope) then
        Exit(False);
    NewProto := IntrinsicPrototype(RootScope, Intrinsic);
  end;
  NewObj := TGpJsObject.Create;
  if NewProto <> nil then
    NewObj.TrySetPrototype(NewProto);
  if not CallWithNewTarget(CtorFunc,
    TGpJsValue.MakeObject(NewObj), ANewTarget, AArgs, LitVal) then
    Exit;
  if LitVal.IsObject then
    AResult := LitVal
  else
    AResult := TGpJsValue.MakeObject(NewObj);
  Result := True;
end;

class function TGpJsEvaluator.CallValue(const AFunc: TGpJsValue;
  const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
var
  F: TGpJsFunction;
begin
  AResult := TGpJsValue.MakeUndefined;
  F := nil;
  Result := TryAsJsFunction(AFunc, F) and
    TGpJsEvaluator.CallFunction(F, AThis, AArgs, AResult);
end;

initialization
  GLegacyEnvRoots := TList<IGpJsGCObject>.Create;
  GpJsAccessorInvoker := TGpJsAccessorInvokerImpl.Create;

finalization
  GpJsAccessorInvoker := nil;
  GLegacyEnvRoots.Free;

end.
