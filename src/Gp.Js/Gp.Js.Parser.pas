{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Parser;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Base,
  Gp.Js;

const
  GpJsParserUnitVersion = 1;

type
  TGpJsNodeKind = (
    gpJsNodeInvalid,
    gpJsNodeLiteralNull,
    gpJsNodeLiteralBoolean,
    gpJsNodeLiteralNumber,
    gpJsNodeLiteralString,
    gpJsNodeIdentifier,
    gpJsNodeUnary,
    gpJsNodeBinary,
    gpJsNodeConditional,
    gpJsNodeSequence,
    gpJsNodeMember,
    gpJsNodeAssign
  );

  TGpJsNode = record
    Kind: TGpJsNodeKind;
    Text: string;
    Operator: string;
    StringValue: string;
    Number: Double;
    BooleanValue: Boolean;
    Start: Integer;
    EndPos: Integer;
    Line: Integer;
    Column: Integer;
    Children: TArray<TGpJsNode>;
    class function MakeLiteralNull(const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralBoolean(const AValue: Boolean; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralNumber(const AValue: Double; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralString(const AValue: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeIdentifier(const AName: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeUnary(const AOperator: string; const AArgument: TGpJsNode;
      const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static;
    class function MakeBinary(const AOperator: string; const ALeft, ARight: TGpJsNode): TGpJsNode; static;
    class function MakeConditional(const ACondition, AThenBranch, AElseBranch: TGpJsNode): TGpJsNode; static;
    class function MakeSequence(const AItems: TArray<TGpJsNode>): TGpJsNode; static;
    class function MakeMember(const AObject, AKey: TGpJsNode): TGpJsNode; static;
    class function MakeAssign(const ATarget, AValue: TGpJsNode): TGpJsNode; static;
  end;

  TGpJsAst = TGpJsNode;
  TGpJsParseResult = TGpResult<TGpJsAst, TGpJsError>;

  TGpJsParser = record
    class function ParseExpression(const Source: string): TGpJsParseResult; static;
  end;

implementation

type
  TGpJsParseState = record
    Tokens: TArray<TGpJsToken>;
    Index: Integer;
    Failed: Boolean;
    Error: TGpJsError;
  end;

function MakeNode(const Kind: TGpJsNodeKind): TGpJsNode; inline;
begin
  Result.Kind := Kind;
  Result.Text := '';
  Result.Operator := '';
  Result.StringValue := '';
  Result.Number := 0;
  Result.BooleanValue := False;
  Result.Start := 0;
  Result.EndPos := 0;
  Result.Line := 0;
  Result.Column := 0;
  Result.Children := nil;
end;

class function TGpJsNode.MakeLiteralNull(const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeLiteralNull);
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

class function TGpJsNode.MakeLiteralBoolean(const AValue: Boolean; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeLiteralBoolean);
  Result.BooleanValue := AValue;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

class function TGpJsNode.MakeLiteralNumber(const AValue: Double; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeLiteralNumber);
  Result.Number := AValue;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

class function TGpJsNode.MakeLiteralString(const AValue: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeLiteralString);
  Result.StringValue := AValue;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

class function TGpJsNode.MakeIdentifier(const AName: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeIdentifier);
  Result.Text := AName;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

class function TGpJsNode.MakeUnary(const AOperator: string; const AArgument: TGpJsNode;
  const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeUnary);
  Result.Operator := AOperator;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
  SetLength(Result.Children, 1);
  Result.Children[0] := AArgument;
end;

class function TGpJsNode.MakeBinary(const AOperator: string; const ALeft, ARight: TGpJsNode): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeBinary);
  Result.Operator := AOperator;
  Result.Start := ALeft.Start;
  Result.EndPos := ARight.EndPos;
  Result.Line := ALeft.Line;
  Result.Column := ALeft.Column;
  SetLength(Result.Children, 2);
  Result.Children[0] := ALeft;
  Result.Children[1] := ARight;
end;

class function TGpJsNode.MakeConditional(const ACondition, AThenBranch, AElseBranch: TGpJsNode): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeConditional);
  Result.Start := ACondition.Start;
  Result.EndPos := AElseBranch.EndPos;
  Result.Line := ACondition.Line;
  Result.Column := ACondition.Column;
  SetLength(Result.Children, 3);
  Result.Children[0] := ACondition;
  Result.Children[1] := AThenBranch;
  Result.Children[2] := AElseBranch;
end;

class function TGpJsNode.MakeSequence(const AItems: TArray<TGpJsNode>): TGpJsNode;
var
  N: Integer;
begin
  Result := MakeNode(gpJsNodeSequence);
  Result.Children := AItems;
  N := Length(AItems);
  if N > 0 then
  begin
    Result.Start := AItems[0].Start;
    Result.Line := AItems[0].Line;
    Result.Column := AItems[0].Column;
    Result.EndPos := AItems[N - 1].EndPos;
  end;
end;

class function TGpJsNode.MakeMember(const AObject, AKey: TGpJsNode): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeMember);
  Result.Start := AObject.Start;
  Result.Line := AObject.Line;
  Result.Column := AObject.Column;
  SetLength(Result.Children, 2);
  Result.Children[0] := AObject;
  Result.Children[1] := AKey;
  // EndPos set by caller when available; default to key end.
  Result.EndPos := AKey.EndPos;
end;

class function TGpJsNode.MakeAssign(const ATarget, AValue: TGpJsNode): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeAssign);
  Result.Start := ATarget.Start;
  Result.Line := ATarget.Line;
  Result.Column := ATarget.Column;
  Result.EndPos := AValue.EndPos;
  SetLength(Result.Children, 2);
  Result.Children[0] := ATarget;
  Result.Children[1] := AValue;
end;

function Current(const S: TGpJsParseState): TGpJsToken; inline;
begin
  if S.Index < Length(S.Tokens) then
    Result := S.Tokens[S.Index]
  else
    Result.Kind := gpJsTokenEof;
end;

procedure Advance(var S: TGpJsParseState); inline;
begin
  if Current(S).Kind <> gpJsTokenEof then
    Inc(S.Index);
end;

procedure Fail(var S: TGpJsParseState; const Code: TGpJsErrorCode; const Message: string);
var
  T: TGpJsToken;
begin
  if S.Failed then
    Exit;
  S.Failed := True;
  T := Current(S);
  S.Error := TGpJsError.Create(Code, Message, T.Start, T.EndPos, T.Line, T.Column);
end;

function MatchPunctuator(var S: TGpJsParseState; const AOperator: string): Boolean; inline;
begin
  Result := (Current(S).Kind = gpJsTokenPunctuator) and (Current(S).Text = AOperator);
  if Result then
    Advance(S);
end;

function MatchKeyword(var S: TGpJsParseState; const AKeyword: string): Boolean; inline;
begin
  Result := (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = AKeyword);
  if Result then
    Advance(S);
end;

function ExpectPunctuator(var S: TGpJsParseState; const AOperator: string): Boolean; inline;
begin
  Result := MatchPunctuator(S, AOperator);
  if not Result then
    Fail(S, gpJsErrorUnexpectedToken, 'Expected punctuator: ' + AOperator);
end;

function ParseSequence(var S: TGpJsParseState): TGpJsNode; forward;
function ParseConditional(var S: TGpJsParseState): TGpJsNode; forward;
function ParseAssignment(var S: TGpJsParseState): TGpJsNode; forward;
function ParseExpression(var S: TGpJsParseState): TGpJsNode; forward;

function ParsePrimary(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Inner: TGpJsNode;
begin
  T := Current(S);
  case T.Kind of
    gpJsTokenNumber:
      begin
        Advance(S);
        Result := TGpJsNode.MakeLiteralNumber(T.Number, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenString:
      begin
        Advance(S);
        Result := TGpJsNode.MakeLiteralString(T.StringValue, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenIdentifier:
      begin
        Advance(S);
        Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenKeyword:
      begin
        if T.Text = 'null' then
        begin
          Advance(S);
          Result := TGpJsNode.MakeLiteralNull(T.Start, T.EndPos, T.Line, T.Column);
        end
        else if T.Text = 'true' then
        begin
          Advance(S);
          Result := TGpJsNode.MakeLiteralBoolean(True, T.Start, T.EndPos, T.Line, T.Column);
        end
        else if T.Text = 'false' then
        begin
          Advance(S);
          Result := TGpJsNode.MakeLiteralBoolean(False, T.Start, T.EndPos, T.Line, T.Column);
        end
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Unexpected keyword: ' + T.Text);
          Result := MakeNode(gpJsNodeInvalid);
        end;
      end;
    gpJsTokenPunctuator:
      begin
        if T.Text = '(' then
        begin
          Advance(S);
          Inner := ParseSequence(S);
          if ExpectPunctuator(S, ')') then
            Result := Inner
          else
            Result := MakeNode(gpJsNodeInvalid);
        end
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Unexpected punctuator: ' + T.Text);
          Result := MakeNode(gpJsNodeInvalid);
        end;
      end;
    gpJsTokenEof:
      begin
        Fail(S, gpJsErrorUnexpectedEof, 'Unexpected end of expression');
        Result := MakeNode(gpJsNodeInvalid);
      end;
  else
    Fail(S, gpJsErrorUnexpectedToken, 'Unexpected token');
    Result := MakeNode(gpJsNodeInvalid);
  end;
end;

function ParseMember(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Key: TGpJsNode;
begin
  Result := ParsePrimary(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '.') then
    begin
      T := Current(S);
      if (T.Kind <> gpJsTokenIdentifier) and (T.Kind <> gpJsTokenKeyword) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected member name after .');
        Exit;
      end;
      Advance(S);
      Key := TGpJsNode.MakeLiteralString(T.Text, T.Start, T.EndPos, T.Line, T.Column);
      Result := TGpJsNode.MakeMember(Result, Key);
      Result.EndPos := T.EndPos;
    end
    else if MatchPunctuator(S, '[') then
    begin
      Key := ParseSequence(S);
      if S.Failed then
        Exit;
      if not ExpectPunctuator(S, ']') then
        Exit;
      Result := TGpJsNode.MakeMember(Result, Key);
      // EndPos from MakeMember (key end); close bracket not tracked.
    end
    else
      Break;
  end;
end;

function ParseUnary(var S: TGpJsParseState): TGpJsNode;
var
  Op: TGpJsToken;
  Argument: TGpJsNode;
begin
  Op := Current(S);
  if (Op.Kind = gpJsTokenPunctuator) and
     ((Op.Text = '+') or (Op.Text = '-') or (Op.Text = '!') or (Op.Text = '~')) then
  begin
    Advance(S);
    Argument := ParseUnary(S);
    Result := TGpJsNode.MakeUnary(Op.Text, Argument, Op.Start, Argument.EndPos, Op.Line, Op.Column);
  end
  else if MatchKeyword(S, 'typeof') or MatchKeyword(S, 'void') or MatchKeyword(S, 'delete') then
  begin
    Argument := ParseUnary(S);
    Result := TGpJsNode.MakeUnary(Op.Text, Argument, Op.Start, Argument.EndPos, Op.Line, Op.Column);
  end
  else
    Result := ParseMember(S);
end;

function ParseExponent(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
  T: TGpJsToken;
  IsUnaryStart: Boolean;
begin
  // ExponentiationExpression: UnaryExpression | UpdateExpression ** ExponentiationExpression.
  // A unary expression directly left of ** is a SyntaxError (-2 ** 2).
  T := Current(S);
  IsUnaryStart :=
    ((T.Kind = gpJsTokenPunctuator) and ((T.Text = '+') or (T.Text = '-') or
      (T.Text = '!') or (T.Text = '~'))) or
    ((T.Kind = gpJsTokenKeyword) and ((T.Text = 'typeof') or (T.Text = 'void') or (T.Text = 'delete')));
  Result := ParseUnary(S);
  if S.Failed then
    Exit;
  if IsUnaryStart and (Current(S).Kind = gpJsTokenPunctuator) and (Current(S).Text = '**') then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Unary expression cannot be the left operand of **');
    Exit;
  end;
  if MatchPunctuator(S, '**') then
  begin
    Right := ParseExponent(S);
    if not S.Failed then
      Result := TGpJsNode.MakeBinary('**', Result, Right);
  end;
end;

function ParseMultiplicative(var S: TGpJsParseState): TGpJsNode;
var
  Op: string;
  Right: TGpJsNode;
begin
  Result := ParseExponent(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '*') then
      Op := '*'
    else if MatchPunctuator(S, '/') then
      Op := '/'
    else if MatchPunctuator(S, '%') then
      Op := '%'
    else
      Break;
    Right := ParseExponent(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary(Op, Result, Right);
  end;
end;

function ParseAdditive(var S: TGpJsParseState): TGpJsNode;
var
  Op: string;
  Right: TGpJsNode;
begin
  Result := ParseMultiplicative(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '+') then
      Op := '+'
    else if MatchPunctuator(S, '-') then
      Op := '-'
    else
      Break;
    Right := ParseMultiplicative(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary(Op, Result, Right);
  end;
end;

function ParseShift(var S: TGpJsParseState): TGpJsNode;
var
  Op: string;
  Right: TGpJsNode;
begin
  Result := ParseAdditive(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '<<') then
      Op := '<<'
    else if MatchPunctuator(S, '>>') then
      Op := '>>'
    else if MatchPunctuator(S, '>>>') then
      Op := '>>>'
    else
      Break;
    Right := ParseAdditive(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary(Op, Result, Right);
  end;
end;

function ParseRelational(var S: TGpJsParseState): TGpJsNode;
var
  Op: string;
  Right: TGpJsNode;
begin
  Result := ParseShift(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '<') then
      Op := '<'
    else if MatchPunctuator(S, '<=') then
      Op := '<='
    else if MatchPunctuator(S, '>') then
      Op := '>'
    else if MatchPunctuator(S, '>=') then
      Op := '>='
    else if MatchKeyword(S, 'instanceof') then
      Op := 'instanceof'
    else if MatchKeyword(S, 'in') then
      Op := 'in'
    else
      Break;
    Right := ParseShift(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary(Op, Result, Right);
  end;
end;

function ParseEquality(var S: TGpJsParseState): TGpJsNode;
var
  Op: string;
  Right: TGpJsNode;
begin
  Result := ParseRelational(S);
  while not S.Failed do
  begin
    if MatchPunctuator(S, '==') then
      Op := '=='
    else if MatchPunctuator(S, '!=') then
      Op := '!='
    else if MatchPunctuator(S, '===') then
      Op := '==='
    else if MatchPunctuator(S, '!==') then
      Op := '!=='
    else
      Break;
    Right := ParseRelational(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary(Op, Result, Right);
  end;
end;

function ParseBitAnd(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseEquality(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '&') then
      Break;
    Right := ParseEquality(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('&', Result, Right);
  end;
end;

function ParseBitXor(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseBitAnd(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '^') then
      Break;
    Right := ParseBitAnd(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('^', Result, Right);
  end;
end;

function ParseBitOr(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseBitXor(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '|') then
      Break;
    Right := ParseBitXor(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('|', Result, Right);
  end;
end;

function ParseAnd(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseBitOr(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '&&') then
      Break;
    Right := ParseBitOr(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('&&', Result, Right);
  end;
end;

function ParseOr(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseAnd(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '||') then
      Break;
    Right := ParseAnd(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('||', Result, Right);
  end;
end;

function ParseNullish(var S: TGpJsParseState): TGpJsNode;
var
  Right: TGpJsNode;
begin
  Result := ParseOr(S);
  while not S.Failed do
  begin
    if not MatchPunctuator(S, '??') then
      Break;
    Right := ParseOr(S);
    if S.Failed then
      Exit;
    Result := TGpJsNode.MakeBinary('??', Result, Right);
  end;
end;

function ParseConditional(var S: TGpJsParseState): TGpJsNode;
var
  Condition, ThenBranch, ElseBranch: TGpJsNode;
begin
  Condition := ParseNullish(S);
  if S.Failed then
    Exit(Condition);
  if MatchPunctuator(S, '?') then
  begin
    // Consequent is AssignmentExpression (no unparenthesized comma).
    ThenBranch := ParseAssignment(S);
    if not S.Failed then
      ExpectPunctuator(S, ':');
    if S.Failed then
      Exit(MakeNode(gpJsNodeInvalid));
    ElseBranch := ParseAssignment(S);
    if S.Failed then
      Exit(MakeNode(gpJsNodeInvalid));
    Result := TGpJsNode.MakeConditional(Condition, ThenBranch, ElseBranch);
  end
  else
    Result := Condition;
end;

function ParseAssignment(var S: TGpJsParseState): TGpJsNode;
var
  Target, Value: TGpJsNode;
begin
  Target := ParseConditional(S);
  if S.Failed then
    Exit(Target);
  if not MatchPunctuator(S, '=') then
  begin
    Result := Target;
    Exit;
  end;
  if (Target.Kind <> gpJsNodeIdentifier) and (Target.Kind <> gpJsNodeMember) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Invalid assignment target');
    Exit(MakeNode(gpJsNodeInvalid));
  end;
  Value := ParseAssignment(S); // right-associative
  if S.Failed then
    Exit(MakeNode(gpJsNodeInvalid));
  Result := TGpJsNode.MakeAssign(Target, Value);
end;

function ParseSequence(var S: TGpJsParseState): TGpJsNode;
var
  Items: TArray<TGpJsNode>;
  N: Integer;
begin
  N := 0;
  SetLength(Items, 0);
  repeat
    SetLength(Items, N + 1);
    Items[N] := ParseAssignment(S);
    Inc(N);
    if S.Failed then
    begin
      Result := MakeNode(gpJsNodeInvalid);
      Exit;
    end;
  until not MatchPunctuator(S, ',');
  if N = 1 then
    Result := Items[0]
  else
    Result := TGpJsNode.MakeSequence(Items);
end;

function ParseExpression(var S: TGpJsParseState): TGpJsNode;
begin
  Result := ParseSequence(S);
end;

class function TGpJsParser.ParseExpression(const Source: string): TGpJsParseResult;
var
  Lexed: TGpJsLexResult;
  S: TGpJsParseState;
  Ast: TGpJsAst;
begin
  Lexed := TGpJsLexer.Tokenize(Source);
  if Lexed.IsError then
  begin
    Result := TGpJsParseResult.Err(Lexed.Error);
    Exit;
  end;
  S.Tokens := Lexed.Value;
  S.Index := 0;
  S.Failed := False;
  Ast := ParseSequence(S);
  if S.Failed then
  begin
    Result := TGpJsParseResult.Err(S.Error);
    Exit;
  end;
  if Current(S).Kind <> gpJsTokenEof then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Unexpected trailing token');
    Result := TGpJsParseResult.Err(S.Error);
    Exit;
  end;
  Result := TGpJsParseResult.Ok(Ast);
end;

end.
