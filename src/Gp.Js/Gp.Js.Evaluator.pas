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
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Value;

const
  GpJsEvaluatorUnitVersion = 1;

type
  TGpJsEvalResult = TGpResult<TGpJsValue, TGpJsError>;

  TGpJsEvaluator = record
    class function Eval(const Node: TGpJsNode; const Env: TGpJsEnvironment): TGpJsEvalResult; static;
    class function EvalSource(const Source: string; const Env: TGpJsEnvironment): TGpJsEvalResult; static;
  end;

implementation

uses
  System.Math,
  System.SysUtils;

function EvalNode(const Node: TGpJsNode; const Env: TGpJsEnvironment; out Value: TGpJsValue): Boolean; forward;

function MakeEvalError(const Message: string; const Node: TGpJsNode): TGpJsError; inline;
begin
  Result := TGpJsError.Create(gpJsErrorUnsupported, Message, Node.Start, Node.EndPos, Node.Line, Node.Column);
end;

function TypeOfValue(const Value: TGpJsValue): string;
begin
  case Value.Kind of
    gpJsValueUndefined: Result := 'undefined';
    gpJsValueNull: Result := 'object';
    gpJsValueBoolean: Result := 'boolean';
    gpJsValueNumber: Result := 'number';
    gpJsValueString: Result := 'string';
    gpJsValueObject: Result := 'object';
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

function JsPow(const A, B: Double): Double;
begin
  if IsNan(A) or IsNan(B) then
    Exit(Double.NaN);
  if B = 0 then
    Exit(1);
  if A = 1 then
    Exit(1);
  if A = -1 then
  begin
    if IsInfinite(B) then
      Exit(1);
    if B = Trunc(B) then
    begin
      if (Trunc(B) mod 2) = 0 then
        Exit(1);
      Exit(-1);
    end;
  end;
  if (A = 0) and (B < 0) then
  begin
    if B = Trunc(B) then
    begin
      if (Trunc(B) mod 2) = 0 then
        Exit(Double.PositiveInfinity);
      Exit(Double.NegativeInfinity);
    end;
    Exit(Double.PositiveInfinity);
  end;
  if IsInfinite(B) then
  begin
    if Abs(A) = 1 then
      Exit(Double.NaN);
    if ((B > 0) and (Abs(A) > 1)) or ((B < 0) and (Abs(A) < 1)) then
      Exit(Double.PositiveInfinity);
    Exit(0);
  end;
  if IsInfinite(A) then
  begin
    if A > 0 then
    begin
      if B > 0 then
        Exit(Double.PositiveInfinity);
      Exit(0);
    end;
    if (B = Trunc(B)) and ((Trunc(B) mod 2) <> 0) then
    begin
      if B > 0 then
        Exit(Double.NegativeInfinity);
      Exit(0);
    end;
    if B > 0 then
      Exit(Double.PositiveInfinity);
    Exit(0);
  end;
  try
    Result := Power(A, B);
  except
    Result := Double.NaN;
  end;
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
    gpJsValueObject:
      Result := A.ObjectValue = B.ObjectValue;
  else
    Result := False;
  end;
end;

function LooseEqual(const A, B: TGpJsValue): Boolean;
begin
  if StrictEqual(A, B) then
    Exit(True);
  if (A.Kind = gpJsValueNull) and (B.Kind = gpJsValueUndefined) then
    Exit(True);
  if (A.Kind = gpJsValueUndefined) and (B.Kind = gpJsValueNull) then
    Exit(True);
  if A.IsNullish or B.IsNullish then
    Exit(False);
  if (A.Kind = gpJsValueNumber) and (B.Kind = gpJsValueString) then
    Exit(StrictEqual(A, TGpJsValue.MakeNumber(B.ToNumber)));
  if (A.Kind = gpJsValueString) and (B.Kind = gpJsValueNumber) then
    Exit(StrictEqual(TGpJsValue.MakeNumber(A.ToNumber), B));
  if A.Kind = gpJsValueBoolean then
    Exit(LooseEqual(TGpJsValue.MakeNumber(A.ToNumber), B));
  if B.Kind = gpJsValueBoolean then
    Exit(LooseEqual(A, TGpJsValue.MakeNumber(B.ToNumber)));
  Result := False;
end;

function Compare(const A, B: TGpJsValue; const Op: string; var ResultValue: Boolean): Boolean;
var
  AN, BN: Double;
begin
  // Abstract relational comparison: two strings compare lexicographically
  // by UTF-16 code units (Delphi string comparison has the same order);
  // every other pairing goes through ToNumber (ToPrimitive for objects
  // is staged out, so objects currently compare as NaN).
  if A.IsString and B.IsString then
  begin
    if Op = '<' then
      ResultValue := A.StringValue < B.StringValue
    else if Op = '<=' then
      ResultValue := A.StringValue <= B.StringValue
    else if Op = '>' then
      ResultValue := A.StringValue > B.StringValue
    else
      ResultValue := A.StringValue >= B.StringValue;
    Exit(True);
  end;
  AN := A.ToNumber;
  BN := B.ToNumber;
  if IsNan(AN) or IsNan(BN) then
  begin
    ResultValue := False;
    Exit(True);
  end;
  if Op = '<' then
    ResultValue := AN < BN
  else if Op = '<=' then
    ResultValue := AN <= BN
  else if Op = '>' then
    ResultValue := AN > BN
  else
    ResultValue := AN >= BN;
  Result := True;
end;

function EvalNode(const Node: TGpJsNode; const Env: TGpJsEnvironment; out Value: TGpJsValue): Boolean;
var
  I, N, Shift: Integer;
  Left, Right, Cond, ThenValue, ElseValue, Arg, Last: TGpJsValue;
  Op, TypeName: string;
  B: Boolean;
  LeftInt, RightInt: Integer;
  LeftUint, RightUint: Cardinal;
  ProtoValue: TGpJsValue;
  Ctor, TargetProto, ProtoNode: TGpJsObject;
  KeyStr: string;
  KeyVal: TGpJsValue;
  DelProp: TGpJsProperty;
  DelObj: TGpJsObject;
begin
  Value := TGpJsValue.MakeUndefined;
  case Node.Kind of
    gpJsNodeLiteralNull:
      Value := TGpJsValue.MakeNull;
    gpJsNodeLiteralBoolean:
      Value := TGpJsValue.MakeBoolean(Node.BooleanValue);
    gpJsNodeLiteralNumber:
      Value := TGpJsValue.MakeNumber(Node.Number);
    gpJsNodeLiteralString:
      Value := TGpJsValue.MakeString(Node.StringValue);
    gpJsNodeIdentifier:
      begin
        if Node.Text = 'undefined' then
          Value := TGpJsValue.MakeUndefined
        else if not Env.TryGet(Node.Text, Value) then
          Value := TGpJsValue.MakeUndefined;
      end;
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
            if not Left.IsObject then
              Exit(False);
            if not (Left.ObjectValue is TGpJsObject) then
              Exit(False);
            DelObj := Left.ObjectValue as TGpJsObject;
            KeyStr := KeyVal.ToJsString;
            if not DelObj.TryGetOwn(KeyStr, DelProp) then
              Value := TGpJsValue.MakeBoolean(True) // inherited/absent: nothing own to delete
            else if not DelProp.Configurable then
              Value := TGpJsValue.MakeBoolean(False)
            else
            begin
              DelObj.Delete(KeyStr);
              Value := TGpJsValue.MakeBoolean(True);
            end;
            Exit(True);
          end;
          if Node.Children[0].Kind = gpJsNodeIdentifier then
          begin
            if not EvalNode(Node.Children[0], Env, Arg) then
              Exit(False);
            Value := TGpJsValue.MakeBoolean(Env.Delete(Node.Children[0].Text));
            Exit(True);
          end;
        end;
        if not EvalNode(Node.Children[0], Env, Arg) then
          Exit(False);
        if Op = '+' then
          Value := TGpJsValue.MakeNumber(Arg.ToNumber)
        else if Op = '-' then
          Value := TGpJsValue.MakeNumber(-Arg.ToNumber)
        else if Op = '!' then
          Value := TGpJsValue.MakeBoolean(not Arg.ToBoolean)
        else if Op = '~' then
          Value := TGpJsValue.MakeNumber(ToInt32(Arg.ToNumber) xor -1)
        else if Op = 'void' then
          Value := TGpJsValue.MakeUndefined
        else if Op = 'typeof' then
        begin
          if (Node.Children[0].Kind = gpJsNodeIdentifier) and (not Env.Has(Node.Children[0].Text)) and
             (Node.Children[0].Text <> 'undefined') then
            TypeName := 'undefined'
          else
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

        if not EvalNode(Node.Children[0], Env, Left) then
          Exit(False);
        if not EvalNode(Node.Children[1], Env, Right) then
          Exit(False);

        if Op = '+' then
        begin
          if Left.IsString or Right.IsString then
            Value := TGpJsValue.MakeString(Left.ToJsString + Right.ToJsString)
          else
            Value := TGpJsValue.MakeNumber(Left.ToNumber + Right.ToNumber);
        end
        else if Op = '-' then
          Value := TGpJsValue.MakeNumber(Left.ToNumber - Right.ToNumber)
        else if Op = '*' then
          Value := TGpJsValue.MakeNumber(Left.ToNumber * Right.ToNumber)
        else if Op = '/' then
          Value := TGpJsValue.MakeNumber(JsDiv(Left.ToNumber, Right.ToNumber))
        else if Op = '%' then
          Value := TGpJsValue.MakeNumber(JsMod(Left.ToNumber, Right.ToNumber))
        else if Op = '**' then
          Value := TGpJsValue.MakeNumber(JsPow(Left.ToNumber, Right.ToNumber))
        else if Op = '===' then
          Value := TGpJsValue.MakeBoolean(StrictEqual(Left, Right))
        else if Op = '!==' then
          Value := TGpJsValue.MakeBoolean(not StrictEqual(Left, Right))
        else if Op = '==' then
          Value := TGpJsValue.MakeBoolean(LooseEqual(Left, Right))
        else if Op = '!=' then
          Value := TGpJsValue.MakeBoolean(not LooseEqual(Left, Right))
        else if (Op = '<') or (Op = '<=') or (Op = '>') or (Op = '>=') then
        begin
          B := False;
          Compare(Left, Right, Op, B);
          Value := TGpJsValue.MakeBoolean(B);
        end
        else if Op = 'in' then
        begin
          if not Right.IsObject then
            Exit(False);
          if not (Right.ObjectValue is TGpJsObject) then
            Exit(False);
          Value := TGpJsValue.MakeBoolean((Right.ObjectValue as TGpJsObject).Has(Left.ToJsString));
        end
        else if Op = 'instanceof' then
        begin
          if not Right.IsObject then
            Exit(False);
          if not (Right.ObjectValue is TGpJsObject) then
            Exit(False);
          Ctor := Right.ObjectValue as TGpJsObject;
          if not Ctor.TryGet('prototype', ProtoValue) then
            Exit(False);
          if not ProtoValue.IsObject then
            Exit(False);
          if not (ProtoValue.ObjectValue is TGpJsObject) then
            Exit(False);
          TargetProto := ProtoValue.ObjectValue as TGpJsObject;
          B := False;
          if Left.IsObject and (Left.ObjectValue is TGpJsObject) then
          begin
            ProtoNode := (Left.ObjectValue as TGpJsObject).Prototype;
            while ProtoNode <> nil do
            begin
              if ProtoNode = TargetProto then
              begin
                B := True;
                Break;
              end;
              ProtoNode := ProtoNode.Prototype;
            end;
          end;
          Value := TGpJsValue.MakeBoolean(B);
        end
        else if Op = '&' then
        begin
          LeftInt := ToInt32(Left.ToNumber);
          RightInt := ToInt32(Right.ToNumber);
          Value := TGpJsValue.MakeNumber(LeftInt and RightInt);
        end
        else if Op = '|' then
        begin
          LeftInt := ToInt32(Left.ToNumber);
          RightInt := ToInt32(Right.ToNumber);
          Value := TGpJsValue.MakeNumber(LeftInt or RightInt);
        end
        else if Op = '^' then
        begin
          LeftInt := ToInt32(Left.ToNumber);
          RightInt := ToInt32(Right.ToNumber);
          Value := TGpJsValue.MakeNumber(LeftInt xor RightInt);
        end
        else if Op = '<<' then
        begin
          LeftInt := ToInt32(Left.ToNumber);
          Shift := ToUint32(Right.ToNumber) and 31;
          Value := TGpJsValue.MakeNumber(LeftInt shl Shift);
        end
        else if Op = '>>' then
        begin
          LeftInt := ToInt32(Left.ToNumber);
          Shift := ToUint32(Right.ToNumber) and 31;
          Value := TGpJsValue.MakeNumber(not ((not LeftInt) shr Shift));
        end
        else if Op = '>>>' then
        begin
          LeftUint := ToUint32(Left.ToNumber);
          Shift := ToUint32(Right.ToNumber) and 31;
          RightUint := LeftUint shr Shift;
          Value := TGpJsValue.MakeNumber(RightUint);
        end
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
    gpJsNodeMember:
      begin
        if not EvalNode(Node.Children[0], Env, Left) then
          Exit(False);
        if not EvalNode(Node.Children[1], Env, Right) then
          Exit(False);
        if not Left.IsObject then
          Exit(False);
        if not (Left.ObjectValue is TGpJsObject) then
          Exit(False);
        KeyStr := Right.ToJsString;
        if not (Left.ObjectValue as TGpJsObject).TryGet(KeyStr, Value) then
          Value := TGpJsValue.MakeUndefined;
      end;
    gpJsNodeAssign:
      begin
        if Node.Children[0].Kind = gpJsNodeMember then
        begin
          // member target: eval object, then key, then RHS; set own property
          if not EvalNode(Node.Children[0].Children[0], Env, Left) then
            Exit(False);
          if not EvalNode(Node.Children[0].Children[1], Env, KeyVal) then
            Exit(False);
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          if not Left.IsObject then
            Exit(False);
          if not (Left.ObjectValue is TGpJsObject) then
            Exit(False);
          KeyStr := KeyVal.ToJsString;
          (Left.ObjectValue as TGpJsObject).SetProperty(KeyStr, Right);
          Value := Right;
        end
        else
        begin
          // identifier target; assignment to undeclared name is an error (no sloppy-global)
          if not EvalNode(Node.Children[1], Env, Right) then
            Exit(False);
          if not Env.Assign(Node.Children[0].Text, Right) then
            Exit(False);
          Value := Right;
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

class function TGpJsEvaluator.Eval(const Node: TGpJsNode; const Env: TGpJsEnvironment): TGpJsEvalResult;
var
  Value: TGpJsValue;
begin
  Value := TGpJsValue.MakeUndefined;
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
end;

class function TGpJsEvaluator.EvalSource(const Source: string; const Env: TGpJsEnvironment): TGpJsEvalResult;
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

end.
