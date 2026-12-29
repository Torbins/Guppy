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
    gpJsNodeAssign,
    // 43.a statements (appended; existing ordinals are stable)
    gpJsNodeProgram,       // Children = statements
    gpJsNodeBlock,         // Children = statements
    gpJsNodeVarDecl,       // Text = var|let|const; Children = declarators
    gpJsNodeVarDeclarator, // Text = name; Children[0] = init or none
    gpJsNodeIf,            // Children = [cond, then] or [cond, then, else]
    gpJsNodeWhile,         // Children = [cond, body]
    gpJsNodeDoWhile,       // Children = [body, cond]
    gpJsNodeFor,           // Children = [init, cond, update, body]; empty slots = gpJsNodeInvalid
    gpJsNodeForIn,         // Children = [targetOrDecl, object, body]
    gpJsNodeForOf,         // Children = [targetOrDecl, iterable, body]
    gpJsNodeBreak,         // Text = label or ''
    gpJsNodeContinue,      // Text = label or ''
    gpJsNodeReturn,        // Children[0] optional
    gpJsNodeThrow,         // Children[0] = value expression
    gpJsNodeTry,           // Children = [block, catchNode?, finallyBlock?]
    gpJsNodeCatch,         // Text = param name or ''; Children[0] = block
    gpJsNodeSwitch,        // Children[0] = discriminant, then gpJsNodeCase nodes
    gpJsNodeCase,          // Children[0] = test (Invalid for default), rest = statements
    gpJsNodeLabeled,       // Text = label; Children[0] = statement
    gpJsNodeEmpty,         // ';'
    // 43.b functions (appended; existing ordinals stable)
    gpJsNodeFunction,      // Text = name ('' = anonymous); Operator 'arrow' for arrows; Children[0] = body, rest = params
    gpJsNodeFunctionDecl,  // like Function but a declaration statement; Text = name (required)
    gpJsNodeParam,         // Text = name or first child is pattern; default initializer is last child
    gpJsNodeThis,          // `this` (staged: env binding set by calls)
    gpJsNodeCall,          // Children[0] = callee, rest = arguments (landed early with 43.b)
    // 43.c literals / new / spread
    gpJsNodeNew,           // Children[0] = target, rest = arguments (possibly none)
    gpJsNodeNewTarget,
    gpJsNodeObjectLiteral, // Children = gpJsNodeObjectProperty / gpJsNodeSpread nodes
    gpJsNodeArrayLiteral,  // Children = element exprs (gpJsNodeInvalid = hole) / gpJsNodeSpread
    gpJsNodeObjectProperty,// Text = '' data | 'get' | 'set' | 'method'; Children = [keyNode, valueNode]
    gpJsNodeSpread,        // Children[0] = source expression
    gpJsNodeComputedKey,   // Children[0] = key expression (object literal computed keys)
    gpJsNodeUpdate,        // 43.d: Text = 'prefix'|'postfix'; Operator = '++'|'--'; Children[0] = target
    // 43.e templates / regex
    gpJsNodeTemplateLiteral, // StringParts/RawParts cooked+raw chunks; Children = substitution exprs
    gpJsNodeTaggedTemplate,  // Children = [tagExpr, gpJsNodeTemplateLiteral]
    gpJsNodeRegExpLiteral,   // Text = pattern; Operator = flags
    // 43.f classes / destructuring / async / modules
    gpJsNodeClassDecl,       // Text = name; Children[0] = extends expr or Invalid; rest = members
    gpJsNodeClassExpr,       // same layout; Text may be ''
    gpJsNodeClassMember,     // Text = method|constructor|get|set|field|static* ; Children = [keyNode, valueNode]
    gpJsNodeSuper,           // `super` (member/call base, staged home-object handling)
    gpJsNodeAwait,           // Children[0] = operand (45: suspends the async frame until it settles)
    gpJsNodeObjectPattern,   // Children = gpJsNodePatternProperty
    gpJsNodeArrayPattern,    // Children = targets/WithDefault/Spread/Invalid holes
    gpJsNodePatternProperty, // Text = 'rest' for rest; Children = [keyNode, target, defaultExpr?]
    gpJsNodeWithDefault,     // Children = [target, defaultExpr]
    gpJsNodeExport,          // Text = decl|default|list|from|all; Children per kind (see parser)
    gpJsNodeImport,          // Text = specifier; Children = gpJsNodeImportBinding
    gpJsNodeImportBinding,   // Text = local name; Operator = default|namespace|named; StringValue = imported name
    gpJsNodeDynamicImport,   // specifier and optional options expressions
    gpJsNodeImportMeta,
    gpJsNodeExportBinding,   // Text = local name; StringValue = exported name
    gpJsNodeYield,           // 43.f: Operator '*' = yield*; Children[0] optional operand
    gpJsNodeLiteralBigInt,   // 44.a: StringValue = digit text incl. base prefix, no 'n'
    // 65.m: PrivateIdentifier; Text = name without '#'. Only valid as a
    // Member key (obj.#x) or the left operand of `in` (#x in obj); the
    // post-parse validation walk rejects every other position.
    gpJsNodePrivateName,
    gpJsNodeWith          // Children = [object expression, body]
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
    // Effective strict mode for program/function-body nodes (the
    // directive prologue is otherwise parse-time only); the
    // evaluator pushes this as its current strict context.
    StrictMode: Boolean;
    Parenthesized: Boolean;
    // 43.e template literal parts (nil for non-template nodes)
    StringParts: TArray<string>;
    RawParts: TArray<string>;
    class function MakeLiteralNull(const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralBoolean(const AValue: Boolean; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralNumber(const AValue: Double; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
    class function MakeLiteralBigInt(const AText: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode; static; inline;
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

  TGpJsHasPrivateName = reference to function(const AName: string): Boolean;

  TGpJsParser = record
    class function ParseExpression(const Source: string): TGpJsParseResult; static;
    // 43.a: full program (statements); semicolons required except
    // before '}'/EOF (full ASI is 43.e). Script goal (65.b): rejects
    // import/export, top-level return, super outside methods and
    // yield outside generators.
    class function ParseProgram(const Source: string): TGpJsParseResult; static;
    // 65.b: module goal: import/export allowed at the top level and
    // the code is strict. Linking/execution stays staged (43.f).
    class function ParseModule(const Source: string): TGpJsParseResult; static;
    // 65.c: script goal parsed as strict from the outset (a direct
    // eval inheriting strictness from its caller): strict reserved
    // words and other strict early errors apply even when the eval
    // code itself has no 'use strict' directive.
    class function ParseProgramStrict(const Source: string): TGpJsParseResult; static;
    class function ParseEval(const Source: string; const AStrict,
      AAllowNewTarget: Boolean;
      const AHasPrivateName: TGpJsHasPrivateName = nil;
      const ASuperDepth: Integer = 0;
      const AClassInitializer: Boolean = False): TGpJsParseResult; static;
  end;

function GpJsBoundNames(const ADeclaration: TGpJsNode): TArray<string>;

implementation

uses
  System.Generics.Collections,
  System.Character, System.Math, System.SysUtils,
  Gp.Js.RegExp;

type
  TGpJsParseState = record
    Tokens: TArray<TGpJsToken>;
    Index: Integer;
    Failed: Boolean;
    Error: TGpJsError;
    NoIn: Integer; // >0 inside a for-init head: `in` is not an operator there
    StrictMode: Boolean; // 43.e: 'use strict' directive active in this scope
    LastLine: Integer;   // line of the most recently consumed token (ASI)
    AsyncDepth: Integer; // 43.f: >0 inside an async function body (await allowed)
    GeneratorDepth: Integer; // 43.f: >0 inside a generator body (yield allowed)
    GoalModule: Boolean; // 65.b: True for the module goal, False for script
    FunctionDepth: Integer; // 65.b: >0 inside a function/arrow body (return allowed)
    NewTargetAllowed: Boolean;
    SuperDepth: Integer; // 1 allows super properties; 2 also allows super()
    ClassInitializer: Boolean; // fields and static blocks have no arguments binding
    StmtDepth: Integer; // 65.b: ParseStatement nesting; 1 = outermost statement
  end;

// Strict-mode reserved words (future reserved + `enum`, which is
// reserved in all code): illegal as binding names and identifier
// references in strict code, legal as property names.
function IsStrictReservedWord(const AName: string): Boolean; inline;
begin
  Result := (AName = 'implements') or (AName = 'interface') or
    (AName = 'let') or (AName = 'package') or (AName = 'private') or
    (AName = 'protected') or (AName = 'public') or (AName = 'static') or
    (AName = 'enum') or (AName = 'yield'); // yield: reserved in strict code
end;

// `yield` is an Identifier in non-strict, non-generator code.
function IsYieldIdentifier(const S: TGpJsParseState): Boolean; inline;
begin
  Result := (not S.StrictMode) and (S.GeneratorDepth = 0);
end;

function MakeNode(const Kind: TGpJsNodeKind): TGpJsNode; inline;
begin
  Result := Default(TGpJsNode);
  Result.Kind := Kind;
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

class function TGpJsNode.MakeLiteralBigInt(const AText: string; const AStart, AEnd, ALine, AColumn: Integer): TGpJsNode;
begin
  Result := MakeNode(gpJsNodeLiteralBigInt);
  Result.StringValue := AText;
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
  begin
    S.LastLine := Current(S).Line;
    Inc(S.Index);
  end;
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

function CurrentIsPunctuator(const S: TGpJsParseState; const AText: string): Boolean; inline;
begin
  Result := (Current(S).Kind = gpJsTokenPunctuator) and (Current(S).Text = AText);
end;

function IsAwaitIdentifier(const S: TGpJsParseState): Boolean; inline;
begin
  Result := (S.AsyncDepth = 0) and not S.GoalModule;
end;

function MatchPunctuator(var S: TGpJsParseState; const AOperator: string): Boolean; inline;
begin
  Result := CurrentIsPunctuator(S, AOperator);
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
procedure AddChild(var ANode: TGpJsNode; const AChild: TGpJsNode); forward;
function ParseExpression(var S: TGpJsParseState): TGpJsNode; forward;
function ParseStatement(var S: TGpJsParseState): TGpJsNode; forward;
function ParseBlock(var S: TGpJsParseState): TGpJsNode; forward;
function ParseArrowFunction(var S: TGpJsParseState): TGpJsNode; forward;
function NewStmt(const AKind: TGpJsNodeKind; const T: TGpJsToken): TGpJsNode; forward;
function ParseFunctionExpr(var S: TGpJsParseState; const AAsync: Boolean): TGpJsNode; forward;
function ParseObjectLiteral(var S: TGpJsParseState): TGpJsNode; forward;
function ParseArrayLiteral(var S: TGpJsParseState): TGpJsNode; forward;
function ParseTemplateLiteral(var S: TGpJsParseState): TGpJsNode; forward;
function ParsePattern(var S: TGpJsParseState; const AIsAssignment: Boolean = False): TGpJsNode; forward;
function IsPatternShorthand(const S: TGpJsParseState; const AToken: TGpJsToken): Boolean; forward;
function IsStrictBindingNameForbidden(const AName: string): Boolean; forward;
function ParseClass(var S: TGpJsParseState; const AIsDecl: Boolean): TGpJsNode; forward;
function MethodPrefixAt(const S: TGpJsParseState;
  out AIsAsync, AIsGenerator: Boolean): Boolean; forward;
function ParseImportDecl(var S: TGpJsParseState): TGpJsNode; forward;
function ParseExportDecl(var S: TGpJsParseState): TGpJsNode; forward;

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
        if S.StrictMode and T.HasOctal then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Octal literals are not allowed in strict mode');
          Exit(MakeNode(gpJsNodeInvalid));
        end;
        Result := TGpJsNode.MakeLiteralNumber(T.Number, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenBigInt:
      begin
        Advance(S);
        Result := TGpJsNode.MakeLiteralBigInt(T.Text, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenString:
      begin
        Advance(S);
        if S.StrictMode and T.HasOctal then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Octal escapes are not allowed in strict mode');
          Exit(MakeNode(gpJsNodeInvalid));
        end;
        Result := TGpJsNode.MakeLiteralString(T.StringValue, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenIdentifier:
      begin
        if S.ClassInitializer and (T.Text = 'arguments') then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'arguments is not allowed in a class initializer');
          Exit(MakeNode(gpJsNodeInvalid));
        end;
        if (T.HasEscape and ((T.Text = 'new') or (T.Text = 'import'))) or
          (S.StrictMode and IsStrictReservedWord(T.Text)) or
          ((T.Text = 'yield') and (S.GeneratorDepth > 0)) or
          ((T.Text = 'await') and not IsAwaitIdentifier(S)) then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode reserved word: ' + T.Text);
          Exit(MakeNode(gpJsNodeInvalid));
        end;
        Advance(S);
        Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
      end;
    gpJsTokenKeyword:
      begin
        if T.Text = 'import' then
        begin
          Advance(S);
          if MatchPunctuator(S, '.') then
          begin
            if not S.GoalModule or (Current(S).Text <> 'meta') or Current(S).HasEscape then
              Fail(S, gpJsErrorUnexpectedToken, 'Expected import.meta in module code');
            Advance(S);
            Result := NewStmt(gpJsNodeImportMeta, T);
          end
          else
          begin
            Result := NewStmt(gpJsNodeDynamicImport, T);
            if T.HasEscape or not ExpectPunctuator(S, '(') then
            begin
              Fail(S, gpJsErrorUnexpectedToken, 'Expected import(specifier)');
              Exit;
            end;
            var SavedNoIn := S.NoIn;
            S.NoIn := 0;
            try
              AddChild(Result, ParseAssignment(S));
              if MatchPunctuator(S, ',') and not CurrentIsPunctuator(S, ')') then
              begin
                AddChild(Result, ParseAssignment(S));
                MatchPunctuator(S, ',');
              end;
            finally
              S.NoIn := SavedNoIn;
            end;
            ExpectPunctuator(S, ')');
          end;
        end
        else if T.Text = 'null' then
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
        else if T.Text = 'this' then
        begin
          Advance(S);
          Result := NewStmt(gpJsNodeThis, T);
        end
        else if T.Text = 'function' then
        begin
          Result := ParseFunctionExpr(S, False);
        end
        else if T.Text = 'async' then
        begin
          if (S.Index + 1 < Length(S.Tokens)) and
            (S.Tokens[S.Index + 1].Kind = gpJsTokenKeyword) and
            (S.Tokens[S.Index + 1].Text = 'function') then
          begin
            Advance(S); // async
            Result := ParseFunctionExpr(S, True);
          end
          else
          begin
            Advance(S);
            Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
          end;
        end
        else if T.Text = 'class' then
        begin
          Result := ParseClass(S, False);
        end
        else if T.Text = 'super' then
        begin
          if S.SuperDepth = 0 then
          begin
            Fail(S, gpJsErrorUnexpectedToken, 'super outside a method');
            Result := MakeNode(gpJsNodeInvalid);
            Exit;
          end;
          Advance(S);
          if not (CurrentIsPunctuator(S, '.') or CurrentIsPunctuator(S, '[') or
            ((S.SuperDepth = 2) and CurrentIsPunctuator(S, '('))) then
          begin
            Fail(S, gpJsErrorUnexpectedToken, 'Invalid super reference');
            Exit(MakeNode(gpJsNodeInvalid));
          end;
          Result := NewStmt(gpJsNodeSuper, T);
        end
        else if (T.Text = 'await') and IsAwaitIdentifier(S) then
        begin
          Advance(S);
          Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
        end
        else if (T.Text = 'let') and not S.StrictMode then
        begin
          Advance(S);
          Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
        end
        else if T.Text = 'yield' then
        begin
          if IsYieldIdentifier(S) then
          begin
            Advance(S);
            Result := TGpJsNode.MakeIdentifier(T.Text, T.Start, T.EndPos, T.Line, T.Column);
          end
          else
          begin
            Fail(S, gpJsErrorUnexpectedToken, 'yield outside a generator function');
            Result := MakeNode(gpJsNodeInvalid);
          end;
        end
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Unexpected keyword: ' + T.Text);
          Result := MakeNode(gpJsNodeInvalid);
        end;
      end;
    gpJsTokenTemplateNoSub, gpJsTokenTemplateHead:
      begin
        Result := ParseTemplateLiteral(S);
      end;
    gpJsTokenRegExp:
      begin
        Advance(S);
        Result := NewStmt(gpJsNodeRegExpLiteral, T);
        Result.Text := T.Text;
        Result.Operator := T.StringValue;
        var Pattern: TGpJsRegExp;
        if TGpJsRegExp.TryCreate(T.Text, T.StringValue, Pattern) then
          Pattern.Free
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Invalid regular expression literal');
          Result := MakeNode(gpJsNodeInvalid);
        end;
      end;
    gpJsTokenPunctuator:
      begin
        if T.Text = '{' then
        begin
          Result := ParseObjectLiteral(S);
        end
        else if T.Text = '[' then
        begin
          Result := ParseArrayLiteral(S);
        end
        else if T.Text = '(' then
        begin
          Advance(S);
          // Parenthesized Expression resets the [NoIn] context.
          var SavedNoIn := S.NoIn;
          S.NoIn := 0;
          Inner := ParseSequence(S);
          S.NoIn := SavedNoIn;
          if ExpectPunctuator(S, ')') then
          begin
            Result := Inner;
            Result.Parenthesized := True;
          end
          else
            Result := MakeNode(gpJsNodeInvalid);
        end
        else if T.Text = '#' then
        begin
          // 65.m: PrivateIdentifier (validity of the position and of
          // the declared name is checked by the post-parse walk).
          Advance(S);
          var NameTok := Current(S);
          if ((NameTok.Kind <> gpJsTokenIdentifier) and
              (NameTok.Kind <> gpJsTokenKeyword)) or
            (NameTok.Start - T.Start <> 1) then
          begin
            Fail(S, gpJsErrorUnexpectedToken, 'Expected private name after #');
            Result := MakeNode(gpJsNodeInvalid);
          end
          else
          begin
            Advance(S);
            Result := NewStmt(gpJsNodePrivateName, T);
            Result.Text := NameTok.Text;
            Result.EndPos := NameTok.EndPos;
          end;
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

procedure AppendChildInline(var ANode: TGpJsNode; const AChild: TGpJsNode);
begin
  SetLength(ANode.Children, Length(ANode.Children) + 1);
  ANode.Children[High(ANode.Children)] := AChild;
end;

// Parses a parenthesized argument list (the '(' has been consumed),
// appending argument/spread children to ACallNode.
procedure ParseArgumentList(var S: TGpJsParseState; var ACallNode: TGpJsNode);
var
  SpreadTok: TGpJsToken;
  SpreadNode: TGpJsNode;
begin
  if not ((Current(S).Kind = gpJsTokenPunctuator) and (Current(S).Text = ')')) then
  begin
    while not S.Failed do
    begin
      if MatchPunctuator(S, '...') then
      begin
        SpreadTok := S.Tokens[S.Index - 1];
        SpreadNode := MakeNode(gpJsNodeSpread);
        SpreadNode.Start := SpreadTok.Start;
        SpreadNode.EndPos := SpreadTok.EndPos;
        SpreadNode.Line := SpreadTok.Line;
        SpreadNode.Column := SpreadTok.Column;
        AppendChildInline(SpreadNode, ParseAssignment(S));
        AppendChildInline(ACallNode, SpreadNode);
      end
      else
        AppendChildInline(ACallNode, ParseAssignment(S));
      if S.Failed then
        Exit;
      if not MatchPunctuator(S, ',') then
        Break;
      // Trailing comma in a call argument list is legal.
      if (Current(S).Kind = gpJsTokenPunctuator) and
        (Current(S).Text = ')') then
        Break;
    end;
  end;
  ExpectPunctuator(S, ')');
end;

// Consumes .name / [expr] / ?.name / ?.[expr] / (args) / ?.(args)
// suffixes and postfix ++/-- (43.d), when AAllowCalls permits calls.
function IsOptionalChain(const ANode: TGpJsNode): Boolean;
begin
  Result := ((ANode.Kind = gpJsNodeMember) or (ANode.Kind = gpJsNodeCall)) and
    ((ANode.Operator = '?.') or
     ((Length(ANode.Children) > 0) and not ANode.Children[0].Parenthesized and
      IsOptionalChain(ANode.Children[0])));
end;

procedure ApplyMemberSuffixes(var S: TGpJsParseState; var ANode: TGpJsNode;
  const AAllowCalls: Boolean);
var
  T: TGpJsToken;
  Key, CallNode, UpdateNode: TGpJsNode;
  Optional: Boolean;
begin
  while not S.Failed do
  begin
    Optional := MatchPunctuator(S, '?.');
    if Optional and MatchPunctuator(S, '[') then
    begin
      Key := ParseSequence(S);
      if S.Failed then
        Exit;
      if not ExpectPunctuator(S, ']') then
        Exit;
      ANode := TGpJsNode.MakeMember(ANode, Key);
      ANode.Operator := '?.';
    end
    else if Optional and AAllowCalls and MatchPunctuator(S, '(') then
    begin
      CallNode := MakeNode(gpJsNodeCall);
      CallNode.Start := ANode.Start;
      CallNode.Line := ANode.Line;
      CallNode.Column := ANode.Column;
      CallNode.Operator := '?.';
      AppendChildInline(CallNode, ANode);
      ParseArgumentList(S, CallNode);
      if S.Failed then
        Exit;
      ANode := CallNode;
    end
    else if Optional or MatchPunctuator(S, '.') then
    begin
      T := Current(S);
      if (T.Kind = gpJsTokenPunctuator) and (T.Text = '#') then
      begin
        // 65.m: `obj.#name` / `obj?.#name`. A PrivateName key is
        // carried on the Member node; `super.#name` is a SyntaxError.
        if ANode.Kind = gpJsNodeSuper then
        begin
          Fail(S, gpJsErrorUnexpectedToken,
            'Private names are not allowed on super');
          Exit;
        end;
        Advance(S); // #
        var PrivTok := Current(S);
        if ((PrivTok.Kind <> gpJsTokenIdentifier) and
            (PrivTok.Kind <> gpJsTokenKeyword)) or
          (PrivTok.Start - T.Start <> 1) then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Expected private name after #');
          Exit;
        end;
        Advance(S);
        Key := NewStmt(gpJsNodePrivateName, T);
        Key.Text := PrivTok.Text;
        Key.EndPos := PrivTok.EndPos;
        ANode := TGpJsNode.MakeMember(ANode, Key);
        ANode.EndPos := PrivTok.EndPos;
        if Optional then
          ANode.Operator := '?.';
      end
      else if (T.Kind <> gpJsTokenIdentifier) and (T.Kind <> gpJsTokenKeyword) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected member name after .');
        Exit;
      end
      else
      begin
        Advance(S);
        Key := TGpJsNode.MakeLiteralString(T.Text, T.Start, T.EndPos, T.Line, T.Column);
        ANode := TGpJsNode.MakeMember(ANode, Key);
        ANode.EndPos := T.EndPos;
        if Optional then
          ANode.Operator := '?.';
      end;
    end
    else if MatchPunctuator(S, '[') then
    begin
      Key := ParseSequence(S);
      if S.Failed then
        Exit;
      if not ExpectPunctuator(S, ']') then
        Exit;
      ANode := TGpJsNode.MakeMember(ANode, Key);
      // EndPos from MakeMember (key end); close bracket not tracked.
    end
    else if AAllowCalls and MatchPunctuator(S, '(') then
    begin
      CallNode := MakeNode(gpJsNodeCall);
      CallNode.Start := ANode.Start;
      CallNode.Line := ANode.Line;
      CallNode.Column := ANode.Column;
      AppendChildInline(CallNode, ANode);
      ParseArgumentList(S, CallNode);
      if S.Failed then
        Exit;
      ANode := CallNode;
    end
    else if AAllowCalls and ((Current(S).Kind = gpJsTokenTemplateNoSub) or
      (Current(S).Kind = gpJsTokenTemplateHead)) then
    begin
      var TplNode := ParseTemplateLiteral(S);
      if S.Failed then
        Exit;
      var Tagged := MakeNode(gpJsNodeTaggedTemplate);
      Tagged.Start := ANode.Start;
      Tagged.Line := ANode.Line;
      Tagged.Column := ANode.Column;
      AppendChildInline(Tagged, ANode);
      AppendChildInline(Tagged, TplNode);
      ANode := Tagged;
    end
    else if (Current(S).Kind = gpJsTokenPunctuator) and
      ((Current(S).Text = '++') or (Current(S).Text = '--')) and
      (Current(S).Line = S.LastLine) then // restricted production: no LineTerminator before postfix
    begin
      T := Current(S);
      if ((ANode.Kind <> gpJsNodeIdentifier) and (ANode.Kind <> gpJsNodeMember)) or
        IsOptionalChain(ANode) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Invalid postfix update target');
        Exit;
      end;
      if S.StrictMode and (ANode.Kind = gpJsNodeIdentifier) and
        ((ANode.Text = 'eval') or (ANode.Text = 'arguments')) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode update of ' + ANode.Text);
        Exit;
      end;
      Advance(S);
      UpdateNode := MakeNode(gpJsNodeUpdate);
      UpdateNode.Start := ANode.Start;
      UpdateNode.EndPos := T.EndPos;
      UpdateNode.Line := ANode.Line;
      UpdateNode.Column := ANode.Column;
      UpdateNode.Text := 'postfix';
      UpdateNode.Operator := T.Text;
      AppendChildInline(UpdateNode, ANode);
      ANode := UpdateNode;
    end
    else
      Break;
  end;
end;

// 43.c: NewExpression := 'new' NewExpression | 'new' MemberExpression Args?
// The target is a primary plus ./[ suffixes (parenthesized primaries may
// themselves be calls); the argument list is optional (`new X`).
function ParseNewExpression(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Target: TGpJsNode;
  NewNode: TGpJsNode;
begin
  T := Current(S);
  Advance(S); // new
  if MatchPunctuator(S, '.') then
  begin
    Result := MakeNode(gpJsNodeNewTarget);
    Result.Start := T.Start;
    Result.Line := T.Line;
    Result.Column := T.Column;
    if not S.NewTargetAllowed or (Current(S).Text <> 'target') or
      (Current(S).Kind <> gpJsTokenIdentifier) or Current(S).HasEscape then
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid new.target')
    else
      Advance(S);
    Exit;
  end;
  if (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'new') then
    Target := ParseNewExpression(S)
  else
  begin
    if (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'import') and
      (S.Index + 1 < Length(S.Tokens)) and
      (S.Tokens[S.Index + 1].Text = '(') then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'ImportCall cannot be a constructor target');
      Exit(MakeNode(gpJsNodeInvalid));
    end;
    Target := ParsePrimary(S);
    if S.Failed then
      Exit(Target);
    ApplyMemberSuffixes(S, Target, False);
    if S.Failed then
      Exit(Target);
  end;
  NewNode := MakeNode(gpJsNodeNew);
  NewNode.Start := T.Start;
  NewNode.Line := T.Line;
  NewNode.Column := T.Column;
  AppendChildInline(NewNode, Target);
  if MatchPunctuator(S, '(') then
  begin
    if not ((Current(S).Kind = gpJsTokenPunctuator) and (Current(S).Text = ')')) then
    begin
      while not S.Failed do
      begin
        if MatchPunctuator(S, '...') then
        begin
          var SpreadNode := MakeNode(gpJsNodeSpread);
          AppendChildInline(SpreadNode, ParseAssignment(S));
          AppendChildInline(NewNode, SpreadNode);
        end
        else
          AppendChildInline(NewNode, ParseAssignment(S));
        if S.Failed then
          Exit;
        if not MatchPunctuator(S, ',') then
          Break;
        // Trailing comma in a new argument list is legal.
        if (Current(S).Kind = gpJsTokenPunctuator) and
          (Current(S).Text = ')') then
          Break;
      end;
    end;
    if not ExpectPunctuator(S, ')') then
      Exit;
  end;
  Result := NewNode;
end;

function ParseMember(var S: TGpJsParseState): TGpJsNode;
begin
  if (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'new') then
  begin
    Result := ParseNewExpression(S);
    if S.Failed then
      Exit;
  end
  else
  begin
    Result := ParsePrimary(S);
    if S.Failed then
      Exit;
  end;
  ApplyMemberSuffixes(S, Result, True);
end;

function IsDeletedPrivateOperand(const ANode: TGpJsNode): Boolean;
begin
  Result := (ANode.Kind = gpJsNodeMember) and (Length(ANode.Children) > 1) and
    (ANode.Children[1].Kind = gpJsNodePrivateName);
end;

function ParseUnary(var S: TGpJsParseState): TGpJsNode;
var
  Op: TGpJsToken;
  Argument: TGpJsNode;
  UpdateNode: TGpJsNode;
begin
  Op := Current(S);
  if (Op.Kind = gpJsTokenPunctuator) and ((Op.Text = '++') or (Op.Text = '--')) then
  begin
    Advance(S);
    Argument := ParseUnary(S);
    if S.Failed then
      Exit;
    if ((Argument.Kind <> gpJsNodeIdentifier) and (Argument.Kind <> gpJsNodeMember)) or
      IsOptionalChain(Argument) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid update target');
      Exit;
    end;
    if S.StrictMode and (Argument.Kind = gpJsNodeIdentifier) and
      ((Argument.Text = 'eval') or (Argument.Text = 'arguments')) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode update of ' + Argument.Text);
      Exit;
    end;
    UpdateNode := MakeNode(gpJsNodeUpdate);
    UpdateNode.Start := Op.Start;
    UpdateNode.EndPos := Argument.EndPos;
    UpdateNode.Line := Op.Line;
    UpdateNode.Column := Op.Column;
    UpdateNode.Text := 'prefix';
    UpdateNode.Operator := Op.Text;
    SetLength(UpdateNode.Children, 1);
    UpdateNode.Children[0] := Argument;
    Exit(UpdateNode);
  end;
  if (Op.Kind = gpJsTokenPunctuator) and
     ((Op.Text = '+') or (Op.Text = '-') or (Op.Text = '!') or (Op.Text = '~')) then
  begin
    Advance(S);
    Argument := ParseUnary(S);
    Result := TGpJsNode.MakeUnary(Op.Text, Argument, Op.Start, Argument.EndPos, Op.Line, Op.Column);
  end
  else if not IsAwaitIdentifier(S) and MatchKeyword(S, 'await') then
  begin
    if (S.AsyncDepth <= 0) and not (S.GoalModule and (S.FunctionDepth = 0)) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'await requires an async function or module body');
      Exit;
    end;
    Argument := ParseUnary(S);
    Result := NewStmt(gpJsNodeAwait, Op);
    SetLength(Result.Children, 1);
    Result.Children[0] := Argument;
  end
  else if MatchKeyword(S, 'typeof') or MatchKeyword(S, 'void') or MatchKeyword(S, 'delete') then
  begin
    Argument := ParseUnary(S);
    if (Op.Text = 'delete') and S.StrictMode and
      (Argument.Kind = gpJsNodeIdentifier) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Delete of an unqualified identifier is not allowed in strict mode');
      Exit;
    end;
    if (Op.Text = 'delete') and IsDeletedPrivateOperand(Argument) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Delete of a private name is not allowed');
      Exit;
    end;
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
    // 65.m: PrivateIdentifier is only valid as the left operand of
    // the relational `in` production (#x in obj).
    if Result.Kind = gpJsNodePrivateName then
    begin
      if (S.NoIn = 0) and MatchKeyword(S, 'in') then
      begin
        var PrivRight := ParseShift(S);
        if S.Failed then
          Exit;
        Result := TGpJsNode.MakeBinary('in', Result, PrivRight);
        Continue;
      end;
      Fail(S, gpJsErrorUnexpectedToken,
        'Private name may only be used as a member or with in');
      Exit;
    end;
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
    else if (S.NoIn = 0) and MatchKeyword(S, 'in') then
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

function IsArrowHead(const S: TGpJsParseState): Boolean;
var
  T: TGpJsToken;
  I, Depth: Integer;
begin
  Result := False;
  T := Current(S);
  // async arrow heads: async x => ... / async (params) => ...
  if (T.Kind = gpJsTokenKeyword) and (T.Text = 'async') and
    (S.Index + 1 < Length(S.Tokens)) then
  begin
    if (S.Tokens[S.Index + 1].Kind = gpJsTokenIdentifier) and
      (S.Index + 2 < Length(S.Tokens)) and
      (S.Tokens[S.Index + 2].Kind = gpJsTokenPunctuator) and
      (S.Tokens[S.Index + 2].Text = '=>') and
      (S.Tokens[S.Index + 1].Line = T.Line) and
      (S.Tokens[S.Index + 2].Line = S.Tokens[S.Index + 1].Line) then
      Exit(True);
    if (S.Tokens[S.Index + 1].Kind = gpJsTokenPunctuator) and
      (S.Tokens[S.Index + 1].Text = '(') and
      (S.Tokens[S.Index + 1].Line = T.Line) then
    begin
      Depth := 0;
      for I := S.Index + 1 to High(S.Tokens) do
      begin
        if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = '(') then
          Inc(Depth)
        else if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = ')') then
        begin
          Dec(Depth);
          if Depth = 0 then
          begin
            Exit((I + 1 <= High(S.Tokens)) and
              (S.Tokens[I + 1].Kind = gpJsTokenPunctuator) and
              (S.Tokens[I + 1].Text = '=>') and (S.Tokens[I + 1].Line = S.Tokens[I].Line));
          end;
        end;
      end;
    end;
    Exit(False);
  end;
  if (T.Kind = gpJsTokenIdentifier) and (S.Index + 1 < Length(S.Tokens)) and
    (S.Tokens[S.Index + 1].Kind = gpJsTokenPunctuator) and (S.Tokens[S.Index + 1].Text = '=>') and
    (S.Tokens[S.Index + 1].Line = T.Line) then
    Exit(True);
  if (T.Kind = gpJsTokenPunctuator) and (T.Text = '(') then
  begin
    Depth := 0;
    for I := S.Index to High(S.Tokens) do
    begin
      if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = '(') then
        Inc(Depth)
      else if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = ')') then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          Result := (I + 1 <= High(S.Tokens)) and
            (S.Tokens[I + 1].Kind = gpJsTokenPunctuator) and (S.Tokens[I + 1].Text = '=>') and
            (S.Tokens[I + 1].Line = S.Tokens[I].Line);
          Exit;
        end;
      end;
    end;
  end;
end;

function ParseAssignment(var S: TGpJsParseState): TGpJsNode;
var
  Target, Value: TGpJsNode;
  AssignOp: string;
  I: Integer;
  CompoundOps: TArray<string>;
begin
  if (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'yield') and
    (not IsYieldIdentifier(S)) then
  begin
    var YieldTok := Current(S);
    Advance(S);
    if S.GeneratorDepth = 0 then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'yield outside a generator function');
      Exit(MakeNode(gpJsNodeInvalid));
    end;
    Result := NewStmt(gpJsNodeYield, YieldTok);
    // [no LineTerminator here] before the operand: `yield\n1` yields
    // undefined and leaves 1 as the next statement.
    if Current(S).Line <> YieldTok.Line then
      Exit;
    if MatchPunctuator(S, '*') then
      Result.Operator := '*';
    if (Result.Operator = '*') or ((Current(S).Kind <> gpJsTokenEof) and
      not ((Current(S).Kind = gpJsTokenPunctuator) and
        (Length(Current(S).Text) = 1) and
        CharInSet(Current(S).Text[1], [')', ']', '}', ',', ':', ';']))) then
    begin
      SetLength(Result.Children, 1);
      Result.Children[0] := ParseAssignment(S);
      if S.Failed then
        Exit(MakeNode(gpJsNodeInvalid));
    end;
    Exit;
  end;
  if IsArrowHead(S) then
  begin
    Result := ParseArrowFunction(S);
    Exit;
  end;
  // 43.f destructuring assignment: speculatively parse a pattern; only
  // commit when it is followed by '=' (object/array literals backtrack).
  if ((Current(S).Kind = gpJsTokenPunctuator) and
    ((Current(S).Text = '{') or (Current(S).Text = '['))) then
  begin
    var SavedIndex := S.Index;
    var SavedFailed := S.Failed;
    var SavedError := S.Error;
    var SavedLastLine := S.LastLine;
    var SavedStrict := S.StrictMode;
    var SavedNoIn := S.NoIn;
    var SavedAsync := S.AsyncDepth;
    var PatternNode := ParsePattern(S, True);
    if (not S.Failed) and MatchPunctuator(S, '=') then
    begin
      Value := ParseAssignment(S);
      if S.Failed then
        Exit(MakeNode(gpJsNodeInvalid));
      Result := TGpJsNode.MakeAssign(PatternNode, Value);
      Exit;
    end;
    S.Index := SavedIndex;
    S.Failed := SavedFailed;
    S.Error := SavedError;
    S.LastLine := SavedLastLine;
    S.StrictMode := SavedStrict;
    S.NoIn := SavedNoIn;
    S.AsyncDepth := SavedAsync;
  end;
  Target := ParseConditional(S);
  if S.Failed then
    Exit(Target);
  // 43.d compound and logical assignment operators (right-associative;
  // the operator text is kept on the Assign node, '' means plain '=').
  CompoundOps := TArray<string>.Create(
    '+=', '-=', '*=', '/=', '%=', '**=', '<<=', '>>=', '>>>=', '&=', '|=', '^=',
    '&&=', '||=', '??=');
  AssignOp := '';
  for I := 0 to High(CompoundOps) do
    if MatchPunctuator(S, CompoundOps[I]) then
    begin
      AssignOp := CompoundOps[I];
      Break;
    end;
  if AssignOp = '' then
  begin
    if not MatchPunctuator(S, '=') then
    begin
      Result := Target;
      Exit;
    end;
  end;
  if ((Target.Kind <> gpJsNodeIdentifier) and (Target.Kind <> gpJsNodeMember)) or
    IsOptionalChain(Target) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Invalid assignment target');
    Exit(MakeNode(gpJsNodeInvalid));
  end;
  if S.StrictMode and (Target.Kind = gpJsNodeIdentifier) and
    ((Target.Text = 'eval') or (Target.Text = 'arguments')) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode assignment to ' + Target.Text);
    Exit(MakeNode(gpJsNodeInvalid));
  end;
  Value := ParseAssignment(S); // right-associative
  if S.Failed then
    Exit(MakeNode(gpJsNodeInvalid));
  Result := TGpJsNode.MakeAssign(Target, Value);
  Result.Operator := AssignOp;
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

// ---------- 43.a statements ----------

function CurrentIsKeyword(const S: TGpJsParseState; const AWord: string): Boolean; inline;
begin
  Result := (Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = AWord);
end;

function NewStmt(const AKind: TGpJsNodeKind; const T: TGpJsToken): TGpJsNode;
begin
  Result := MakeNode(AKind);
  Result.Start := T.Start;
  Result.EndPos := T.EndPos;
  Result.Line := T.Line;
  Result.Column := T.Column;
end;

procedure AddChild(var ANode: TGpJsNode; const AChild: TGpJsNode);
begin
  SetLength(ANode.Children, Length(ANode.Children) + 1);
  ANode.Children[High(ANode.Children)] := AChild;
end;

// 43.e ASI: a semicolon may be omitted before '}'/EOF, or when the
// offending token is separated from the previous token by a line
// terminator (Current.Line > LastLine of the consumed token).
procedure ExpectSemicolon(var S: TGpJsParseState);
begin
  if MatchPunctuator(S, ';') then
    Exit;
  if (Current(S).Kind = gpJsTokenEof) or CurrentIsPunctuator(S, '}') then
    Exit;
  if Current(S).Line > S.LastLine then
    Exit; // inserted semicolon
  Fail(S, gpJsErrorUnexpectedToken, 'Expected ;');
end;

function ParseVarDecl(var S: TGpJsParseState): TGpJsNode;
var
  T, NameTok: TGpJsToken;
  Decl: TGpJsNode;
begin
  T := Current(S);
  Advance(S); // var | let | const
  Result := NewStmt(gpJsNodeVarDecl, T);
  Result.Text := T.Text;
  repeat
    // 43.f destructuring declarator: Text '' with Children [pattern, init]
    if CurrentIsPunctuator(S, '{') or CurrentIsPunctuator(S, '[') then
    begin
      NameTok := Current(S);
      Decl := NewStmt(gpJsNodeVarDeclarator, NameTok);
      Decl.Text := '';
      AddChild(Decl, ParsePattern(S));
      if S.Failed then
        Exit;
      // Initializer required in plain declarations but absent in
      // for-in/of heads; ExecVarDecl turns the missing init into an
      // error in declaration contexts (for heads bind per iteration).
      if MatchPunctuator(S, '=') then
        AddChild(Decl, ParseAssignment(S));
      if S.Failed then
        Exit;
      AddChild(Result, Decl);
      Continue;
    end;
    NameTok := Current(S);
    if (NameTok.Kind <> gpJsTokenIdentifier) and
      (not ((NameTok.Kind = gpJsTokenKeyword) and
        (((NameTok.Text = 'yield') and IsYieldIdentifier(S)) or
        ((NameTok.Text = 'await') and IsAwaitIdentifier(S)) or (NameTok.Text = 'async')))) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected binding name');
      Exit;
    end;
    if (S.StrictMode and ((NameTok.Text = 'eval') or (NameTok.Text = 'arguments') or
      IsStrictReservedWord(NameTok.Text))) or
      ((NameTok.Text = 'await') and ((S.AsyncDepth > 0) or S.GoalModule)) or
      ((NameTok.Text = 'yield') and (S.GeneratorDepth > 0)) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + NameTok.Text);
      Exit;
    end;
    Advance(S);
    Decl := NewStmt(gpJsNodeVarDeclarator, NameTok);
    Decl.Text := NameTok.Text;
    if MatchPunctuator(S, '=') then
    begin
      AddChild(Decl, ParseAssignment(S));
      if S.Failed then
        Exit;
    end;
    AddChild(Result, Decl);
  until not MatchPunctuator(S, ',');
end;

// Block static-semantics early errors (sec-block-static-semantics-early-errors):
//   * It is a Syntax Error if the LexicallyDeclaredNames of a block contain a
//     duplicate entry (e.g. `{ let f; let f; }`, `{ const f; let f; }`).
//   * It is a Syntax Error if a lexically declared name also occurs in the
//     VarDeclaredNames of the same block, where VarDeclaredNames recurses into
//     nested blocks (e.g. `{ { var f; } class f {}; }`, `{ var f; let f; }`).
// let/const/class and block-level function declarations are lexical; `var` is
// not. Destructuring bindings (no single name) are not tracked here.
procedure CheckBlockDeclaredNames(var S: TGpJsParseState; const Block: TGpJsNode;
  const AFunctionBody: Boolean = False);
  function Collect(const Block: TGpJsNode; const AFunctionsAreVar: Boolean;
    out ASubtreeVars: TArray<string>): TArray<string>;
  // Result = direct lexical names in Block's StatementList.
  // ASubtreeVars = all `var` names declared in Block's subtree (nested blocks included).
  var
    Lex, Vars: TArray<string>;
    procedure AddLexical(const AName: string);
    var I: Integer;
    begin
      for I := 0 to High(Lex) do
        if Lex[I] = AName then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Duplicate lexical declaration: ' + AName);
          Exit;
        end;
      SetLength(Lex, Length(Lex) + 1);
      Lex[High(Lex)] := AName;
    end;
    procedure AddVar(const AName: string);
    var I: Integer;
    begin
      for I := 0 to High(Vars) do
        if Vars[I] = AName then
          Exit;
      SetLength(Vars, Length(Vars) + 1);
      Vars[High(Vars)] := AName;
    end;
    function HasVar(const AName: string): Boolean;
    var I: Integer;
    begin
      Result := False;
      for I := 0 to High(Vars) do
        if Vars[I] = AName then
          Exit(True);
    end;
  var
    I: Integer;
    Child: TGpJsNode;
    D: TGpJsNode;
    Sub: TArray<string>;
    V: string;
  begin
    Result := nil;
    ASubtreeVars := nil;
    if S.Failed then
      Exit;
    for I := 0 to High(Block.Children) do
    begin
      Child := Block.Children[I];
      case Child.Kind of
        gpJsNodeVarDecl:
          for D in Child.Children do
            if D.Text <> '' then // simple identifier binding; destructuring has no name
              if Child.Text = 'var' then
                AddVar(D.Text)
              else // let / const
                AddLexical(D.Text);
        gpJsNodeClassDecl:
          AddLexical(Child.Text);
        gpJsNodeFunctionDecl:
          if AFunctionsAreVar then
            AddVar(Child.Text)
          else
            AddLexical(Child.Text);
        gpJsNodeBlock:
          begin
            Collect(Child, False, Sub);
            if S.Failed then
              Exit;
            for V in Sub do
              if not HasVar(V) then
                AddVar(V);
          end;
      end;
    end;
    // A direct lexical name may not be a `var` name in this block's subtree.
    for I := 0 to High(Lex) do
      if HasVar(Lex[I]) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Lexical declaration conflicts with var: ' + Lex[I]);
        Exit;
      end;
    Result := Lex;
    ASubtreeVars := Vars;
  end;
var
  Dummy: TArray<string>;
begin
  if S.Failed then
    Exit;
  Collect(Block, AFunctionBody or ((Block.Kind = gpJsNodeProgram) and not S.GoalModule), Dummy);
end;

function ParseBlock(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
begin
  T := Current(S);
  Result := NewStmt(gpJsNodeBlock, T);
  if not ExpectPunctuator(S, '{') then
    Exit;
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected }');
      Exit;
    end;
    AddChild(Result, ParseStatement(S));
  end;
  if not S.Failed then
    CheckBlockDeclaredNames(S, Result);
  if not S.Failed then
    ExpectPunctuator(S, '}');
end;

function ParseIf(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
begin
  T := Current(S);
  Advance(S); // if
  Result := NewStmt(gpJsNodeIf, T);
  if not ExpectPunctuator(S, '(') then
    Exit;
  AddChild(Result, ParseSequence(S));
  if S.Failed then
    Exit;
  if not ExpectPunctuator(S, ')') then
    Exit;
  AddChild(Result, ParseStatement(S));
  if (not S.Failed) and MatchKeyword(S, 'else') then
    AddChild(Result, ParseStatement(S));
end;

function ParseWhile(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
begin
  T := Current(S);
  Advance(S); // while
  Result := NewStmt(gpJsNodeWhile, T);
  if not ExpectPunctuator(S, '(') then
    Exit;
  AddChild(Result, ParseSequence(S));
  if S.Failed then
    Exit;
  if not ExpectPunctuator(S, ')') then
    Exit;
  AddChild(Result, ParseStatement(S));
end;

function ParseWith(var S: TGpJsParseState): TGpJsNode;
begin
  Result := NewStmt(gpJsNodeWith, Current(S));
  if S.StrictMode or Current(S).HasEscape then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Invalid with statement');
    Exit;
  end;
  Advance(S);
  if not ExpectPunctuator(S, '(') then
    Exit;
  AddChild(Result, ParseSequence(S));
  if S.Failed or not ExpectPunctuator(S, ')') then
    Exit;
  var Body: TGpJsNode;
  if CurrentIsKeyword(S, 'let') and (S.Index + 1 < Length(S.Tokens)) and
    (S.Tokens[S.Index + 1].Text <> '[') then
  begin
    Body := ParseSequence(S);
    if not S.Failed then
      ExpectSemicolon(S);
  end
  else
    Body := ParseStatement(S);
  if S.Failed then
    Exit;
  AddChild(Result, Body);
  while Body.Kind = gpJsNodeLabeled do
    Body := Body.Children[0];
  if (Body.Kind in [gpJsNodeClassDecl, gpJsNodeFunctionDecl]) or
    ((Body.Kind = gpJsNodeVarDecl) and (Body.Text <> 'var')) then
    Fail(S, gpJsErrorUnexpectedToken, 'Declaration is not a with statement body');
end;

function ParseDoWhile(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
begin
  T := Current(S);
  Advance(S); // do
  Result := NewStmt(gpJsNodeDoWhile, T);
  AddChild(Result, ParseStatement(S));
  if S.Failed then
    Exit;
  if not MatchKeyword(S, 'while') then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected while after do body');
    Exit;
  end;
  if not ExpectPunctuator(S, '(') then
    Exit;
  AddChild(Result, ParseSequence(S));
  if S.Failed then
    Exit;
  if not ExpectPunctuator(S, ')') then
    Exit;
  // The terminating semicolon is optional (65.h: ASI rule — a `)`
  // followed by a token that cannot continue the statement inserts
  // one on the same line, e.g. `do ... while (0) x = 42;`).
  MatchPunctuator(S, ';');
end;

function ParseFor(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  InitNode, CondNode, UpdateNode, ObjNode, BodyNode: TGpJsNode;
  IsForInOf: Boolean;
  ForKind: TGpJsNodeKind;
  I: Integer;

  function AtOf: Boolean;
  begin
    Result := (Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'of');
    if Result and Current(S).HasEscape then
      Fail(S, gpJsErrorUnexpectedToken, 'of cannot contain an escape');
  end;

begin
  T := Current(S);
  Advance(S); // for
  Result := MakeNode(gpJsNodeInvalid);
  var IsAsync := MatchKeyword(S, 'await');
  if IsAsync and (S.AsyncDepth = 0) and not (S.GoalModule and (S.FunctionDepth = 0)) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'for await requires an async function or module body');
    Exit;
  end;
  if not ExpectPunctuator(S, '(') then
    Exit;
  InitNode := MakeNode(gpJsNodeInvalid);
  IsForInOf := False;
  ForKind := gpJsNodeFor;
  if MatchPunctuator(S, ';') then
  begin
    // empty init; classic for below
  end
  else if CurrentIsKeyword(S, 'var') or CurrentIsKeyword(S, 'let') or CurrentIsKeyword(S, 'const') then
  begin
    Inc(S.NoIn);
    InitNode := ParseVarDecl(S);
    Dec(S.NoIn);
    if S.Failed then
      Exit;
    if MatchKeyword(S, 'in') then
    begin
      IsForInOf := True;
      ForKind := gpJsNodeForIn;
    end
    else if AtOf then
    begin
      Advance(S);
      IsForInOf := True;
      ForKind := gpJsNodeForOf;
      for I := 0 to High(InitNode.Children) do
        if ((InitNode.Children[I].Text = '') and (Length(InitNode.Children[I].Children) >= 2)) or
          ((InitNode.Children[I].Text <> '') and (Length(InitNode.Children[I].Children) > 0)) then
          Fail(S, gpJsErrorUnexpectedToken, 'For-of declarations cannot have an initializer');
      if S.Failed then
        Exit;
    end
    else if not MatchPunctuator(S, ';') then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected ; in for head');
      Exit;
    end;
  end
  else
  begin
    var Saved := S;
    if CurrentIsPunctuator(S, '[') or CurrentIsPunctuator(S, '{') then
      InitNode := ParsePattern(S, True);
    if S.Failed or not (InitNode.Kind in [gpJsNodeObjectPattern, gpJsNodeArrayPattern]) or
      not (AtOf or CurrentIsKeyword(S, 'in')) then
    begin
      S := Saved;
      Inc(S.NoIn);
      InitNode := ParseSequence(S);
      Dec(S.NoIn);
    end;
    if S.Failed then
      Exit;
    if MatchKeyword(S, 'in') then
    begin
      IsForInOf := True;
      ForKind := gpJsNodeForIn;
    end
    else if AtOf then
    begin
      Advance(S);
      IsForInOf := True;
      ForKind := gpJsNodeForOf;
    end
    else if not MatchPunctuator(S, ';') then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected ; in for head');
      Exit;
    end;
    if IsForInOf and (not (InitNode.Kind in [gpJsNodeIdentifier, gpJsNodeMember,
      gpJsNodeArrayPattern, gpJsNodeObjectPattern]) or IsOptionalChain(InitNode)) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid for-in/of target');
      Exit;
    end;
  end;
  if IsAsync and (ForKind <> gpJsNodeForOf) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected of in for await');
    Exit;
  end;
  if IsForInOf then
  begin
    // For-in head restrictions (sec-for-in-of-statements-runtime-semantics):
    //   * a for-in declaration may not have multiple lexical bindings
    //   * a for-in declaration may not have an initializer
    if (InitNode.Kind = gpJsNodeVarDecl) and
       ((ForKind = gpJsNodeForOf) or (InitNode.Text = 'let') or (InitNode.Text = 'const')) then
    begin
      if Length(InitNode.Children) > 1 then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'For-in declaration cannot have multiple bindings');
        Exit;
      end;
      if Length(InitNode.Children) = 1 then
      begin
        var Decl := InitNode.Children[0];
        // Simple binding (Text <> ''): Children[0] is the initializer.
        // Destructuring binding (Text = ''): Children = [pattern, init?],
        // so only Children[1] would be an initializer.
        var HasInit := ((Decl.Text <> '') and (Length(Decl.Children) > 0)) or
          ((Decl.Text = '') and (Length(Decl.Children) >= 2));
        if HasInit then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'For-in declaration cannot have an initializer');
          Exit;
        end;
      end;
    end;
    ObjNode := ParseSequence(S);
    if S.Failed then
      Exit;
    if not ExpectPunctuator(S, ')') then
      Exit;
    if IsAsync and not S.StrictMode and CurrentIsKeyword(S, 'let') and
      (S.Index + 1 < Length(S.Tokens)) and (S.Tokens[S.Index + 1].Line > Current(S).Line) and
      ((S.Tokens[S.Index + 1].Text = '{') or (S.Tokens[S.Index + 1].Kind = gpJsTokenIdentifier)) then
    begin
      BodyNode := ParsePrimary(S);
    end
    else
      BodyNode := ParseStatement(S);
    if S.Failed then
      Exit;
    if IsAsync and ((BodyNode.Kind in [gpJsNodeClassDecl, gpJsNodeFunctionDecl]) or
      ((BodyNode.Kind = gpJsNodeVarDecl) and (BodyNode.Text <> 'var'))) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid declaration in for-await-of body');
      Exit;
    end;
    Result := NewStmt(ForKind, T);
    if IsAsync then
      Result.Operator := 'await';
    AddChild(Result, InitNode);
    AddChild(Result, ObjNode);
    AddChild(Result, BodyNode);
    Exit;
  end;
  // classic for: init already consumed its ';'
  if MatchPunctuator(S, ';') then
    CondNode := MakeNode(gpJsNodeInvalid)
  else
  begin
    CondNode := ParseSequence(S);
    if S.Failed then
      Exit;
    if not MatchPunctuator(S, ';') then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected ; in for head');
      Exit;
    end;
  end;
  if MatchPunctuator(S, ')') then
    UpdateNode := MakeNode(gpJsNodeInvalid)
  else
  begin
    UpdateNode := ParseSequence(S);
    if S.Failed then
      Exit;
    if not ExpectPunctuator(S, ')') then
      Exit;
  end;
  BodyNode := ParseStatement(S);
  if S.Failed then
    Exit;
  Result := NewStmt(gpJsNodeFor, T);
  AddChild(Result, InitNode);
  AddChild(Result, CondNode);
  AddChild(Result, UpdateNode);
  AddChild(Result, BodyNode);
end;

function ParseSwitch(var S: TGpJsParseState): TGpJsNode;
var
  T, CaseTok: TGpJsToken;
  CaseNode: TGpJsNode;
begin
  T := Current(S);
  Advance(S); // switch
  Result := NewStmt(gpJsNodeSwitch, T);
  if not ExpectPunctuator(S, '(') then
    Exit;
  AddChild(Result, ParseSequence(S));
  if S.Failed then
    Exit;
  if not ExpectPunctuator(S, ')') then
    Exit;
  if not ExpectPunctuator(S, '{') then
    Exit;
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected } in switch');
      Exit;
    end;
    CaseTok := Current(S);
    CaseNode := NewStmt(gpJsNodeCase, CaseTok);
    if MatchKeyword(S, 'case') then
      AddChild(CaseNode, ParseAssignment(S))
    else if MatchKeyword(S, 'default') then
      AddChild(CaseNode, MakeNode(gpJsNodeInvalid))
    else
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected case or default in switch');
      Exit;
    end;
    if S.Failed then
      Exit;
    if not ExpectPunctuator(S, ':') then
      Exit;
    while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) and
      (not CurrentIsKeyword(S, 'case')) and (not CurrentIsKeyword(S, 'default')) do
    begin
      if Current(S).Kind = gpJsTokenEof then
      begin
        Fail(S, gpJsErrorUnexpectedEof, 'Expected } in switch');
        Exit;
      end;
      AddChild(CaseNode, ParseStatement(S));
    end;
    AddChild(Result, CaseNode);
  end;
  if not S.Failed then
    ExpectPunctuator(S, '}');
end;

function ParseTry(var S: TGpJsParseState): TGpJsNode;
var
  T, CatchTok: TGpJsToken;
  CatchNode, Pattern: TGpJsNode;
  HasHandler: Boolean;
begin
  T := Current(S);
  Advance(S); // try
  Result := NewStmt(gpJsNodeTry, T);
  AddChild(Result, ParseBlock(S));
  if S.Failed then
    Exit;
  HasHandler := False;
  if CurrentIsKeyword(S, 'catch') then
  begin
    CatchTok := Current(S);
    Advance(S);
    HasHandler := True;
    CatchNode := NewStmt(gpJsNodeCatch, CatchTok);
    Pattern := MakeNode(gpJsNodeInvalid);
    if MatchPunctuator(S, '(') then
    begin
      if IsPatternShorthand(S, Current(S)) then
      begin
        CatchNode.Text := Current(S).Text;
        if S.StrictMode and IsStrictBindingNameForbidden(CatchNode.Text) then
          Fail(S, gpJsErrorUnexpectedToken, 'Invalid strict-mode catch binding');
        Advance(S);
      end
      else if CurrentIsPunctuator(S, '{') or CurrentIsPunctuator(S, '[') then
        Pattern := ParsePattern(S)
      else
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected catch binding name');
        Exit;
      end;
      if not ExpectPunctuator(S, ')') then
        Exit;
    end;
    AddChild(CatchNode, ParseBlock(S));
    if Pattern.Kind <> gpJsNodeInvalid then
      AddChild(CatchNode, Pattern);
    if S.Failed then
      Exit;
    AddChild(Result, CatchNode);
  end;
  if MatchKeyword(S, 'finally') then
  begin
    HasHandler := True;
    AddChild(Result, ParseBlock(S));
    if S.Failed then
      Exit;
  end;
  if not HasHandler then
    Fail(S, gpJsErrorUnexpectedToken, 'try requires catch or finally');
end;

// ---------- 43.b functions ----------

function IsStrictBindingNameForbidden(const AName: string): Boolean;
begin
  Result := (AName = 'eval') or (AName = 'arguments') or IsStrictReservedWord(AName);
end;

procedure CollectBindingNames(const ABinding: TGpJsNode; var ANames: TArray<string>);
begin
  case ABinding.Kind of
    gpJsNodeIdentifier, gpJsNodeParam, gpJsNodeVarDeclarator, gpJsNodeClassDecl,
    gpJsNodeFunctionDecl, gpJsNodeImportBinding:
      if ABinding.Text <> '' then
        ANames := ANames + [ABinding.Text]
      else if Length(ABinding.Children) > 0 then
        CollectBindingNames(ABinding.Children[0], ANames);
    gpJsNodeArrayPattern, gpJsNodeObjectPattern, gpJsNodeVarDecl:
      for var Child in ABinding.Children do
        CollectBindingNames(Child, ANames);
    gpJsNodeWithDefault, gpJsNodeSpread:
      CollectBindingNames(ABinding.Children[0], ANames);
    gpJsNodePatternProperty:
      CollectBindingNames(ABinding.Children[Ord(ABinding.Text <> 'rest')], ANames);
  end;
end;

function GpJsBoundNames(const ADeclaration: TGpJsNode): TArray<string>;
begin
  Result := nil;
  CollectBindingNames(ADeclaration, Result);
end;

function HasParameterSuspension(const ANode: TGpJsNode): Boolean;
begin
  if ANode.Kind in [gpJsNodeAwait, gpJsNodeYield] then
    Exit(True);
  if ANode.Kind = gpJsNodeFunction then
    Exit(False);
  for var Child in ANode.Children do
    if HasParameterSuspension(Child) then
      Exit(True);
  Result := False;
end;

function ParseFormalParameters(var S: TGpJsParseState;
  const ADupIsError: Boolean): TArray<TGpJsNode>;
var
  Param: TGpJsNode;
  T: TGpJsToken;
  IsRest, NonSimple: Boolean;
  SeenNames: TArray<string>;

  procedure CheckParamName(const AName: string);
  var
    J: Integer;
  begin
    if S.StrictMode and IsStrictBindingNameForbidden(AName) then
      Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + AName);
    if ((AName = 'await') and ((S.AsyncDepth > 0) or S.GoalModule)) or
      ((AName = 'yield') and (S.GeneratorDepth > 0)) then
      Fail(S, gpJsErrorUnexpectedToken, 'Reserved parameter name: ' + AName);
    if ADupIsError or NonSimple then
    begin
      for J := 0 to High(SeenNames) do
        if SeenNames[J] = AName then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Duplicate parameter name');
          Exit;
        end;
      SetLength(SeenNames, Length(SeenNames) + 1);
      SeenNames[High(SeenNames)] := AName;
    end;
  end;

begin
  Result := nil;
  SeenNames := nil;
  NonSimple := False;
  if not ExpectPunctuator(S, '(') then
    Exit;
  if MatchPunctuator(S, ')') then
    Exit;
  while not S.Failed do
  begin
    T := Current(S);
    Param := NewStmt(gpJsNodeParam, T);
    IsRest := MatchPunctuator(S, '...');
    if CurrentIsPunctuator(S, '[') or CurrentIsPunctuator(S, '{') then
    begin
      AddChild(Param, ParsePattern(S));
      NonSimple := True;
    end
    else if Current(S).Kind = gpJsTokenIdentifier then
    begin
      Param.Text := Current(S).Text;
      Advance(S);
    end
    else
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected parameter name');
      Exit;
    end;
    if IsRest then
    begin
      Param.Operator := 'rest';
      NonSimple := True;
    end
    else if MatchPunctuator(S, '=') then
    begin
      Param.Operator := 'default';
      NonSimple := True;
      AddChild(Param, ParseAssignment(S));
      if S.Failed then
        Exit;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Param;
    if IsRest then
      Break;
    if not MatchPunctuator(S, ',') then
      Break;
    // Trailing comma in a formal parameter list is legal.
    if CurrentIsPunctuator(S, ')') then
      Break;
  end;
  if S.Failed or not ExpectPunctuator(S, ')') then
    Exit;
  var Names: TArray<string> := nil;
  for Param in Result do
  begin
    if HasParameterSuspension(Param) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'await or yield in formal parameters');
      Exit;
    end;
    CollectBindingNames(Param, Names);
  end;
  for var Name in Names do
    CheckParamName(Name);
end;

// A leading string literal is a directive statement only when it stands
// alone: a following expression-continuing token (binary/assignment
// operator, '.', '[', '(', tagged template, 'in'/'instanceof') makes it
// an expression statement instead. Postfix '++'/'--' continue the
// expression only on the same line (restricted production). Otherwise
// a directive ends at ';', '}'/EOF, or a line break (ASI).
function IsLeadingDirective(var S: TGpJsParseState): Boolean;
var
  Cur, Nxt: TGpJsToken;
begin
  Result := False;
  if Current(S).Kind <> gpJsTokenString then
    Exit;
  if S.Index + 1 > High(S.Tokens) then
    Exit(True);
  Cur := Current(S);
  Nxt := S.Tokens[S.Index + 1];
  if Nxt.Kind = gpJsTokenEof then
    Exit(True);
  if (Nxt.Kind = gpJsTokenTemplateNoSub) or (Nxt.Kind = gpJsTokenTemplateHead) then
    Exit(False);
  if (Nxt.Kind = gpJsTokenKeyword) and ((Nxt.Text = 'in') or (Nxt.Text = 'instanceof')) then
    Exit(False);
  if Nxt.Kind = gpJsTokenPunctuator then
  begin
    if (Nxt.Text = ';') or (Nxt.Text = '}') then
      Exit(True);
    if (Nxt.Text = '++') or (Nxt.Text = '--') then
      Exit(Nxt.Line > Cur.Line);
    if (Nxt.Text = '+') or (Nxt.Text = '-') or (Nxt.Text = '*') or
      (Nxt.Text = '/') or (Nxt.Text = '%') or (Nxt.Text = '**') or
      (Nxt.Text = '<<') or (Nxt.Text = '>>') or (Nxt.Text = '>>>') or
      (Nxt.Text = '<') or (Nxt.Text = '>') or (Nxt.Text = '<=') or
      (Nxt.Text = '>=') or (Nxt.Text = '==') or (Nxt.Text = '===') or
      (Nxt.Text = '!=') or (Nxt.Text = '!==') or (Nxt.Text = '&') or
      (Nxt.Text = '|') or (Nxt.Text = '^') or (Nxt.Text = '&&') or
      (Nxt.Text = '||') or (Nxt.Text = '??') or (Nxt.Text = '.') or
      (Nxt.Text = '?.') or (Nxt.Text = '[') or (Nxt.Text = '(') or
      (Nxt.Text = '?') or (Nxt.Text = ',') or (Nxt.Text = '=') or
      (Nxt.Text = '+=') or (Nxt.Text = '-=') or (Nxt.Text = '*=') or
      (Nxt.Text = '/=') or (Nxt.Text = '%=') or (Nxt.Text = '**=') or
      (Nxt.Text = '<<=') or (Nxt.Text = '>>=') or (Nxt.Text = '>>>=') or
      (Nxt.Text = '&=') or (Nxt.Text = '|=') or (Nxt.Text = '^=') or
      (Nxt.Text = '&&=') or (Nxt.Text = '||=') or (Nxt.Text = '??=') then
      Exit(False);
  end;
  Result := Nxt.Line > Cur.Line;
end;

// Function body block with directive prologue ('use strict' detection);
// strict mode is restored after the body (nested functions inherit it).
function ParseFunctionBody(var S: TGpJsParseState;
  const AParams: TArray<TGpJsNode>): TGpJsNode;
var
  T: TGpJsToken;
  SavedStrict: Boolean;
begin
  T := Current(S);
  Result := NewStmt(gpJsNodeBlock, T);
  if not ExpectPunctuator(S, '{') then
    Exit;
  SavedStrict := S.StrictMode;
  while IsLeadingDirective(S) do
  begin
    if (Current(S).StringValue = 'use strict') and (not Current(S).HasEscape) then
    begin
      for var Param in AParams do
        if (Param.Operator <> '') or (Param.Text = '') then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'use strict requires a simple parameter list');
          S.StrictMode := SavedStrict;
          Exit;
        end;
      S.StrictMode := True;
    end;
    Advance(S);
    ExpectSemicolon(S);
    if S.Failed then
    begin
      S.StrictMode := SavedStrict;
      Exit;
    end;
  end;
  Result.StrictMode := S.StrictMode; // effective strictness of this body
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected }');
      S.StrictMode := SavedStrict;
      Exit;
    end;
    AddChild(Result, ParseStatement(S));
  end;
  if not S.Failed then
    CheckBlockDeclaredNames(S, Result, True);
  if not S.Failed and (Length(AParams) > 0) then
  begin
    var ParamNames, LexicalNames: TArray<string>;
    for var Param in AParams do
      CollectBindingNames(Param, ParamNames);
    if S.StrictMode and not SavedStrict then
      for var I := 0 to High(ParamNames) do
      begin
        if IsStrictBindingNameForbidden(ParamNames[I]) then
          Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + ParamNames[I]);
        for var J := 0 to I - 1 do
          if ParamNames[I] = ParamNames[J] then
            Fail(S, gpJsErrorUnexpectedToken, 'Duplicate parameter name');
      end;
    for var Stmt in Result.Children do
      if Stmt.Kind = gpJsNodeClassDecl then
        CollectBindingNames(Stmt, LexicalNames)
      else if (Stmt.Kind = gpJsNodeVarDecl) and (Stmt.Text <> 'var') then
        for var Decl in Stmt.Children do
          CollectBindingNames(Decl, LexicalNames);
    for var Name in LexicalNames do
      for var ParamName in ParamNames do
        if Name = ParamName then
          Fail(S, gpJsErrorUnexpectedToken, 'Lexical declaration conflicts with parameter: ' + Name);
  end;
  if not S.Failed then
    ExpectPunctuator(S, '}');
  S.StrictMode := SavedStrict;
end;

procedure ParseFunctionParamsAndBody(var S: TGpJsParseState; var ANode: TGpJsNode;
  const AIsAsync: Boolean = False; const AIsGenerator: Boolean = False;
  const AIsMethod: Boolean = False; const AIsDerivedCtor: Boolean = False);
var
  Params: TArray<TGpJsNode>;
  P: TGpJsNode;
  SavedAsyncDepth, SavedGenDepth, SavedSuperDepth: Integer;
  SavedNewTarget, SavedClassInitializer: Boolean;
begin
  SavedNewTarget := S.NewTargetAllowed;
  SavedClassInitializer := S.ClassInitializer;
  SavedSuperDepth := S.SuperDepth;
  SavedAsyncDepth := S.AsyncDepth;
  SavedGenDepth := S.GeneratorDepth;
  S.AsyncDepth := Ord(AIsAsync);
  S.GeneratorDepth := Ord(AIsGenerator);
  S.NewTargetAllowed := True;
  S.ClassInitializer := False;
  if AIsDerivedCtor then
    S.SuperDepth := 2
  else if AIsMethod then
    S.SuperDepth := 1
  else
    S.SuperDepth := 0;
  Params := ParseFormalParameters(S, S.StrictMode or AIsMethod);
  if not S.Failed then
  begin
    Inc(S.FunctionDepth);
    AddChild(ANode, ParseFunctionBody(S, Params));
    Dec(S.FunctionDepth);
  end;
  S.NewTargetAllowed := SavedNewTarget;
  S.ClassInitializer := SavedClassInitializer;
  S.GeneratorDepth := SavedGenDepth;
  S.SuperDepth := SavedSuperDepth;
  S.AsyncDepth := SavedAsyncDepth;
  if S.Failed then
    Exit;
  if not AIsMethod and ANode.Children[0].StrictMode and IsStrictBindingNameForbidden(ANode.Text) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + ANode.Text);
    Exit;
  end;
  for P in Params do
    AddChild(ANode, P);
end;

procedure AppendOpFlag(var ANode: TGpJsNode; const AFlag: string);
begin
  if ANode.Operator <> '' then
    ANode.Operator := ANode.Operator + ' ';
  ANode.Operator := ANode.Operator + AFlag;
end;

function ParseFunctionExpr(var S: TGpJsParseState; const AAsync: Boolean): TGpJsNode;
var
  T: TGpJsToken;
  IsGen: Boolean;
begin
  T := Current(S);
  Advance(S); // function
  Result := NewStmt(gpJsNodeFunction, T);
  if AAsync then
    AppendOpFlag(Result, 'async');
  IsGen := MatchPunctuator(S, '*');
  if IsGen then
    AppendOpFlag(Result, 'gen');
  if (Current(S).Kind = gpJsTokenIdentifier) or
    ((Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'await') and
     IsAwaitIdentifier(S) and not AAsync) then
  begin
    if S.StrictMode and IsStrictBindingNameForbidden(Current(S).Text) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + Current(S).Text);
      Exit;
    end;
    Result.Text := Current(S).Text;
    Advance(S);
  end;
  ParseFunctionParamsAndBody(S, Result, AAsync, IsGen);
end;

function ParseFunctionDecl(var S: TGpJsParseState; const AAsync: Boolean = False): TGpJsNode;
var
  T: TGpJsToken;
  IsGen: Boolean;
begin
  T := Current(S);
  Advance(S); // function
  Result := NewStmt(gpJsNodeFunctionDecl, T);
  if AAsync then
    AppendOpFlag(Result, 'async');
  IsGen := MatchPunctuator(S, '*');
  if IsGen then
    AppendOpFlag(Result, 'gen');
  if (Current(S).Kind <> gpJsTokenIdentifier) and
    not ((Current(S).Kind = gpJsTokenKeyword) and (Current(S).Text = 'await') and
       IsAwaitIdentifier(S) and not AAsync) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Function declaration requires a name');
    Exit;
  end;
  if S.StrictMode and IsStrictBindingNameForbidden(Current(S).Text) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + Current(S).Text);
    Exit;
  end;
  Result.Text := Current(S).Text;
  Advance(S);
  ParseFunctionParamsAndBody(S, Result, AAsync, IsGen);
end;

function ParseArrowFunction(var S: TGpJsParseState): TGpJsNode;
var
  T, ParamTok: TGpJsToken;
  Params: TArray<TGpJsNode>;
  Param: TGpJsNode;
  Body: TGpJsNode;
  Ret: TGpJsNode;
  IsAsyncArrow: Boolean;
begin
  T := Current(S);
  IsAsyncArrow := False;
  if CurrentIsKeyword(S, 'async') then
  begin
    IsAsyncArrow := True;
    Advance(S);
  end;
  Result := NewStmt(gpJsNodeFunction, T);
  if IsAsyncArrow then
    Result.Operator := 'async-arrow'
  else
    Result.Operator := 'arrow';
  ParamTok := Current(S);
  if ParamTok.Kind = gpJsTokenIdentifier then
  begin
    if (ParamTok.Text = 'eval') or (ParamTok.Text = 'arguments') or
      IsStrictReservedWord(ParamTok.Text) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Strict-mode binding name: ' + ParamTok.Text);
      Exit;
    end;
    Param := NewStmt(gpJsNodeParam, ParamTok);
    Param.Text := ParamTok.Text;
    Advance(S);
    SetLength(Params, 1);
    Params[0] := Param;
  end
  else
  begin
    if IsAsyncArrow then
      Inc(S.AsyncDepth);
    Params := ParseFormalParameters(S, True);
    if IsAsyncArrow then
      Dec(S.AsyncDepth);
    if S.Failed then
      Exit;
  end;
  if not ExpectPunctuator(S, '=>') then
    Exit;
  if IsAsyncArrow then
    Inc(S.AsyncDepth);
  Inc(S.FunctionDepth);
  var SavedGenDepth := S.GeneratorDepth;
  S.GeneratorDepth := 0; // yield is not allowed in arrow bodies
  if CurrentIsPunctuator(S, '{') then
  begin
    Body := ParseFunctionBody(S, Params);
  end
  else
  begin
    // Concise body: synthetic block containing a single return.
    Body := NewStmt(gpJsNodeBlock, T);
    Body.StrictMode := S.StrictMode; // concise body inherits enclosing strictness
    Ret := NewStmt(gpJsNodeReturn, T);
    AddChild(Ret, ParseAssignment(S));
    if S.Failed then
    begin
      S.GeneratorDepth := SavedGenDepth;
      Dec(S.FunctionDepth);
      if IsAsyncArrow then
        Dec(S.AsyncDepth);
      Exit;
    end;
    AddChild(Body, Ret);
  end;
  S.GeneratorDepth := SavedGenDepth;
  Dec(S.FunctionDepth);
  if IsAsyncArrow then
    Dec(S.AsyncDepth);
  if S.Failed then
    Exit;
  AddChild(Result, Body);
  for Param in Params do
    AddChild(Result, Param);
end;

// ---------- 43.c object/array literals ----------

function AccessorKindAt(const S: TGpJsParseState): string;
var
  T, T2: TGpJsToken;
  Idx, I, Depth: Integer;
begin
  Result := '';
  T := Current(S);
  if T.HasEscape then
    Exit;
  if not (((T.Kind = gpJsTokenIdentifier) or (T.Kind = gpJsTokenKeyword)) and
    ((T.Text = 'get') or (T.Text = 'set'))) then
    Exit;
  Idx := S.Index + 1;
  if Idx > High(S.Tokens) then
    Exit;
  T2 := S.Tokens[Idx];
  if (T2.Kind = gpJsTokenPunctuator) and (T2.Text = '[') then
  begin
    Depth := 0;
    for I := Idx to High(S.Tokens) do
    begin
      if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = '[') then
        Inc(Depth)
      else if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = ']') then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          if (I + 1 <= High(S.Tokens)) and (S.Tokens[I + 1].Kind = gpJsTokenPunctuator) and
            (S.Tokens[I + 1].Text = '(') then
            Result := T.Text;
          Exit;
        end;
      end;
    end;
    Exit;
  end;
  if (T2.Kind = gpJsTokenIdentifier) or (T2.Kind = gpJsTokenKeyword) or
    (T2.Kind = gpJsTokenString) or (T2.Kind = gpJsTokenNumber) then
  begin
    if (Idx + 1 <= High(S.Tokens)) and (S.Tokens[Idx + 1].Kind = gpJsTokenPunctuator) and
      (S.Tokens[Idx + 1].Text = '(') then
      Result := T.Text;
  end
  // 65.m: private accessor: get #name() / set #name()
  else if (T2.Kind = gpJsTokenPunctuator) and (T2.Text = '#') and
    (Idx + 2 <= High(S.Tokens)) then
  begin
    var T3 := S.Tokens[Idx + 1];
    if (((T3.Kind = gpJsTokenIdentifier) or (T3.Kind = gpJsTokenKeyword)) and
        (T3.Start - T2.Start = 1)) and (Idx + 2 <= High(S.Tokens)) and
      (S.Tokens[Idx + 2].Kind = gpJsTokenPunctuator) and
      (S.Tokens[Idx + 2].Text = '(') then
      Result := T.Text;
  end;
end;

procedure ParsePropertyKey(var S: TGpJsParseState; out AKeyNode: TGpJsNode;
  out AKeyTok: TGpJsToken; out AIsComputed: Boolean);
var
  Expr: TGpJsNode;
begin
  AKeyNode := MakeNode(gpJsNodeInvalid);
  AKeyTok := Current(S);
  AIsComputed := False;
  if MatchPunctuator(S, '[') then
  begin
    AIsComputed := True;
    Expr := ParseAssignment(S);
    if S.Failed then
      Exit;
    if not ExpectPunctuator(S, ']') then
      Exit;
    AKeyNode := NewStmt(gpJsNodeComputedKey, AKeyTok);
    AddChild(AKeyNode, Expr);
    Exit;
  end;
  case AKeyTok.Kind of
    gpJsTokenIdentifier, gpJsTokenKeyword:
      begin
        Advance(S);
        AKeyNode := TGpJsNode.MakeLiteralString(AKeyTok.Text,
          AKeyTok.Start, AKeyTok.EndPos, AKeyTok.Line, AKeyTok.Column);
      end;
    gpJsTokenString:
      begin
        Advance(S);
        AKeyNode := TGpJsNode.MakeLiteralString(AKeyTok.StringValue,
          AKeyTok.Start, AKeyTok.EndPos, AKeyTok.Line, AKeyTok.Column);
      end;
    gpJsTokenNumber:
      begin
        Advance(S);
        AKeyNode := TGpJsNode.MakeLiteralNumber(AKeyTok.Number,
          AKeyTok.Start, AKeyTok.EndPos, AKeyTok.Line, AKeyTok.Column);
      end;
    gpJsTokenBigInt:
      begin
        Advance(S);
        AKeyNode := TGpJsNode.MakeLiteralBigInt(AKeyTok.Text,
          AKeyTok.Start, AKeyTok.EndPos, AKeyTok.Line, AKeyTok.Column);
      end;
  else
    Fail(S, gpJsErrorUnexpectedToken, 'Expected property name');
  end;
end;

function ParseObjectLiteral(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Entry, KeyNode, FuncNode, SpreadNode: TGpJsNode;
  KeyTok: TGpJsToken;
  IsComputed: Boolean;
  AccKind: string;
  ParamCount: Integer;
  IsAsyncO, IsGenO, HasPrototypeSetter: Boolean;
begin
  T := Current(S);
  Advance(S); // {
  Result := NewStmt(gpJsNodeObjectLiteral, T);
  HasPrototypeSetter := False;
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected } in object literal');
      Exit;
    end;
    if MatchPunctuator(S, '...') then
    begin
      SpreadNode := NewStmt(gpJsNodeSpread, S.Tokens[S.Index - 1]);
      AddChild(SpreadNode, ParseAssignment(S));
      if S.Failed then
        Exit;
      AddChild(Result, SpreadNode);
    end
    else
    begin
      AccKind := AccessorKindAt(S);
      IsAsyncO := False;
      IsGenO := False;
      if (AccKind = '') and MethodPrefixAt(S, IsAsyncO, IsGenO) then
      begin
        if IsAsyncO then
          Advance(S); // async
        if IsGenO then
          Advance(S); // *
      end;
      Entry := NewStmt(gpJsNodeObjectProperty, Current(S));
      if AccKind <> '' then
      begin
        Advance(S); // get | set
        Entry.Text := AccKind;
        ParsePropertyKey(S, KeyNode, KeyTok, IsComputed);
        if S.Failed then
          Exit;
        FuncNode := NewStmt(gpJsNodeFunction, KeyTok);
        FuncNode.Operator := AccKind;
        ParseFunctionParamsAndBody(S, FuncNode, False, False, True);
        if S.Failed then
          Exit;
        ParamCount := Length(FuncNode.Children) - 1;
        if (AccKind = 'get') and (ParamCount <> 0) then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Getter must have no parameters');
          Exit;
        end;
        if (AccKind = 'set') and ((ParamCount <> 1) or
          (FuncNode.Children[1].Operator <> '')) then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Setter must have one plain parameter');
          Exit;
        end;
        AddChild(Entry, KeyNode);
        AddChild(Entry, FuncNode);
      end
      else
      begin
        ParsePropertyKey(S, KeyNode, KeyTok, IsComputed);
        if S.Failed then
          Exit;
        if CurrentIsPunctuator(S, '(') then
        begin
          Entry.Text := 'method';
          FuncNode := NewStmt(gpJsNodeFunction, KeyTok);
          FuncNode.Operator := 'method';
          if IsAsyncO then
            AppendOpFlag(FuncNode, 'async');
          if IsGenO then
            AppendOpFlag(FuncNode, 'gen');
          ParseFunctionParamsAndBody(S, FuncNode, IsAsyncO, IsGenO, True);
          if S.Failed then
            Exit;
          AddChild(Entry, KeyNode);
          AddChild(Entry, FuncNode);
        end
        else if MatchPunctuator(S, ':') then
        begin
          if not IsComputed and (KeyNode.StringValue = '__proto__') then
          begin
            if HasPrototypeSetter then
            begin
              Fail(S, gpJsErrorUnexpectedToken, 'Duplicate object literal prototype setter');
              Exit;
            end;
            HasPrototypeSetter := True;
            Entry.Text := 'prototype';
          end;
          AddChild(Entry, KeyNode);
          AddChild(Entry, ParseAssignment(S));
          if S.Failed then
            Exit;
        end
        else if (not IsComputed) and (KeyTok.Kind = gpJsTokenIdentifier) and
          (CurrentIsPunctuator(S, ',') or CurrentIsPunctuator(S, '}')) then
        begin
          Entry.Text := '';
          AddChild(Entry, KeyNode);
          AddChild(Entry, TGpJsNode.MakeIdentifier(KeyTok.Text,
            KeyTok.Start, KeyTok.EndPos, KeyTok.Line, KeyTok.Column));
        end
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Expected : in object literal');
          Exit;
        end;
      end;
      AddChild(Result, Entry);
    end;
    if not MatchPunctuator(S, ',') then
    begin
      if not CurrentIsPunctuator(S, '}') then
        Fail(S, gpJsErrorUnexpectedToken, 'Expected , or } in object literal');
      Break;
    end;
    // trailing comma: loop condition re-checks '}'
  end;
  if not S.Failed then
    ExpectPunctuator(S, '}');
end;

function ParseArrayLiteral(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  SpreadNode: TGpJsNode;
  Done: Boolean;
begin
  T := Current(S);
  Advance(S); // [
  Result := NewStmt(gpJsNodeArrayLiteral, T);
  Done := False;
  while (not S.Failed) and (not Done) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected ] in array literal');
      Exit;
    end;
    if CurrentIsPunctuator(S, ']') then
      Done := True
    else if CurrentIsPunctuator(S, ',') then
    begin
      Advance(S); // hole
      AddChild(Result, MakeNode(gpJsNodeInvalid));
    end
    else
    begin
      if MatchPunctuator(S, '...') then
      begin
        SpreadNode := NewStmt(gpJsNodeSpread, S.Tokens[S.Index - 1]);
        AddChild(SpreadNode, ParseAssignment(S));
        AddChild(Result, SpreadNode);
      end
      else
        AddChild(Result, ParseAssignment(S));
      if S.Failed then
        Exit;
      if MatchPunctuator(S, ',') then
      begin
        if CurrentIsPunctuator(S, ']') then
          Done := True; // trailing comma adds no hole
      end
      else if CurrentIsPunctuator(S, ']') then
        Done := True
      else
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected , or ] in array literal');
        Exit;
      end;
    end;
  end;
  if not S.Failed then
    ExpectPunctuator(S, ']');
end;

procedure AppendTemplatePart(var ANode: TGpJsNode; const Tok: TGpJsToken);
var
  Raw: string;
begin
  if (Tok.Kind = gpJsTokenTemplateHead) or (Tok.Kind = gpJsTokenTemplateMiddle) then
    Raw := Copy(Tok.Text, 2, Max(0, Length(Tok.Text) - 3))
  else
    Raw := Copy(Tok.Text, 2, Max(0, Length(Tok.Text) - 2));
  SetLength(ANode.StringParts, Length(ANode.StringParts) + 1);
  ANode.StringParts[High(ANode.StringParts)] := Tok.StringValue;
  SetLength(ANode.RawParts, Length(ANode.RawParts) + 1);
  ANode.RawParts[High(ANode.RawParts)] := Raw;
end;

function ParseTemplateLiteral(var S: TGpJsParseState): TGpJsNode;
var
  Tok: TGpJsToken;
begin
  Tok := Current(S);
  Result := NewStmt(gpJsNodeTemplateLiteral, Tok);
  if Tok.Kind = gpJsTokenTemplateNoSub then
  begin
    Advance(S);
    AppendTemplatePart(Result, Tok);
    Exit;
  end;
  if Tok.Kind <> gpJsTokenTemplateHead then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected template literal');
    Exit;
  end;
  Advance(S);
  AppendTemplatePart(Result, Tok);
  while True do
  begin
    AddChild(Result, ParseSequence(S));
    if S.Failed then
      Exit;
    Tok := Current(S);
    if Tok.Kind = gpJsTokenTemplateMiddle then
    begin
      Advance(S);
      AppendTemplatePart(Result, Tok);
      Continue;
    end;
    if Tok.Kind = gpJsTokenTemplateTail then
    begin
      Advance(S);
      AppendTemplatePart(Result, Tok);
      Exit;
    end;
    Fail(S, gpJsErrorUnexpectedToken, 'Expected template continuation');
    Exit;
  end;
end;

// ---------- 43.f patterns / classes / modules ----------

procedure CheckPatternIdentifier(var S: TGpJsParseState; const ANode: TGpJsNode);
begin
  if S.StrictMode and (ANode.Kind = gpJsNodeIdentifier) and
    ((ANode.Text = 'eval') or (ANode.Text = 'arguments')) then
    Fail(S, gpJsErrorUnexpectedToken, 'Invalid strict-mode destructuring target');
end;

function ParsePatternTarget(var S: TGpJsParseState; const AIsAssignment: Boolean): TGpJsNode;
begin
  if CurrentIsPunctuator(S, '{') or CurrentIsPunctuator(S, '[') then
  begin
    if not AIsAssignment then
      Exit(ParsePattern(S));
    var Saved := S;
    Result := ParsePattern(S, True);
    if not S.Failed and not (CurrentIsPunctuator(S, '.') or CurrentIsPunctuator(S, '[') or
      CurrentIsPunctuator(S, '(')) then
      Exit;
    S := Saved;
  end;
  Result := ParseMember(S);
  if S.Failed then
    Exit;
  if ((Result.Kind <> gpJsNodeIdentifier) and
    (not AIsAssignment or (Result.Kind <> gpJsNodeMember))) or
    IsOptionalChain(Result) then
    Fail(S, gpJsErrorUnexpectedToken, 'Invalid destructuring target')
  else
    CheckPatternIdentifier(S, Result);
end;

function IsPatternShorthand(const S: TGpJsParseState; const AToken: TGpJsToken): Boolean;
begin
  if not (AToken.Kind in [gpJsTokenIdentifier, gpJsTokenKeyword]) then
    Exit(False);
  if AToken.Text = 'yield' then
    Exit(IsYieldIdentifier(S));
  if AToken.Text = 'await' then
    Exit(IsAwaitIdentifier(S));
  if (AToken.Text = 'let') or (AToken.Text = 'static') then
    Exit(not S.StrictMode);
  if AToken.Text = 'async' then
    Exit(True);
  Result := (AToken.Kind = gpJsTokenIdentifier) and not GpJsIsKeyword(AToken.Text) and
    (not S.StrictMode or not IsStrictReservedWord(AToken.Text));
end;

function ParsePattern(var S: TGpJsParseState; const AIsAssignment: Boolean): TGpJsNode;
var
  T: TGpJsToken;
  Entry, KeyNode, TargetNode, WrapNode: TGpJsNode;
  KeyTok: TGpJsToken;
  IsComputed: Boolean;
  Done, RestSeen: Boolean;
begin
  Result := MakeNode(gpJsNodeInvalid);
  T := Current(S);
  if CurrentIsPunctuator(S, '{') then
  begin
    Advance(S);
    Result := NewStmt(gpJsNodeObjectPattern, T);
    while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
    begin
      if Current(S).Kind = gpJsTokenEof then
      begin
        Fail(S, gpJsErrorUnexpectedEof, 'Expected } in object pattern');
        Exit;
      end;
      Entry := NewStmt(gpJsNodePatternProperty, Current(S));
      if MatchPunctuator(S, '...') then
      begin
        Entry.Text := 'rest';
        TargetNode := ParsePatternTarget(S, AIsAssignment);
        if S.Failed then
          Exit;
        if ((TargetNode.Kind <> gpJsNodeIdentifier) and
          (not AIsAssignment or (TargetNode.Kind <> gpJsNodeMember))) or
          not CurrentIsPunctuator(S, '}') then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Invalid object rest target');
          Exit;
        end;
        AddChild(Entry, TargetNode);
      end
      else
      begin
        ParsePropertyKey(S, KeyNode, KeyTok, IsComputed);
        if S.Failed then
          Exit;
        if MatchPunctuator(S, ':') then
          TargetNode := ParsePatternTarget(S, AIsAssignment)
        else
        begin
           if IsComputed or not IsPatternShorthand(S, KeyTok) then
          begin
            Fail(S, gpJsErrorUnexpectedToken, 'Expected : in object pattern');
            Exit;
          end;
          TargetNode := TGpJsNode.MakeIdentifier(KeyTok.Text,
            KeyTok.Start, KeyTok.EndPos, KeyTok.Line, KeyTok.Column);
          CheckPatternIdentifier(S, TargetNode);
        end;
        if S.Failed then
          Exit;
        AddChild(Entry, KeyNode);
        AddChild(Entry, TargetNode);
        if MatchPunctuator(S, '=') then
          AddChild(Entry, ParseAssignment(S));
      end;
      AddChild(Result, Entry);
      if S.Failed then
        Exit;
      if not MatchPunctuator(S, ',') then
      begin
        if not CurrentIsPunctuator(S, '}') then
          Fail(S, gpJsErrorUnexpectedToken, 'Expected , or } in object pattern');
        Break;
      end;
    end;
    if not S.Failed then
      ExpectPunctuator(S, '}');
    Exit;
  end;
  if CurrentIsPunctuator(S, '[') then
  begin
    Advance(S);
    Result := NewStmt(gpJsNodeArrayPattern, T);
    RestSeen := False;
    Done := False;
    while (not S.Failed) and (not Done) do
    begin
      if Current(S).Kind = gpJsTokenEof then
      begin
        Fail(S, gpJsErrorUnexpectedEof, 'Expected ] in array pattern');
        Exit;
      end;
      if CurrentIsPunctuator(S, ']') then
        Done := True
      else if CurrentIsPunctuator(S, ',') then
      begin
        Advance(S);
        AddChild(Result, MakeNode(gpJsNodeInvalid));
      end
      else
      begin
        if RestSeen then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Rest element must be last in array pattern');
          Exit;
        end;
        if MatchPunctuator(S, '...') then
        begin
          var SpreadNode := NewStmt(gpJsNodeSpread, S.Tokens[S.Index - 1]);
           AddChild(SpreadNode, ParsePatternTarget(S, AIsAssignment));
           if not S.Failed and not CurrentIsPunctuator(S, ']') then
             Fail(S, gpJsErrorUnexpectedToken, 'Rest element must be last in array pattern');
          AddChild(Result, SpreadNode);
          RestSeen := True;
        end
        else
        begin
           TargetNode := ParsePatternTarget(S, AIsAssignment);
          if S.Failed then
            Exit;
          if MatchPunctuator(S, '=') then
          begin
            WrapNode := NewStmt(gpJsNodeWithDefault, S.Tokens[S.Index - 1]);
            AddChild(WrapNode, TargetNode);
            AddChild(WrapNode, ParseAssignment(S));
            TargetNode := WrapNode;
          end;
          if S.Failed then
            Exit;
          AddChild(Result, TargetNode);
        end;
        if MatchPunctuator(S, ',') then
        begin
          if CurrentIsPunctuator(S, ']') then
            Done := True;
        end
        else if CurrentIsPunctuator(S, ']') then
          Done := True
        else
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Expected , or ] in array pattern');
          Exit;
        end;
      end;
    end;
    if not S.Failed then
      ExpectPunctuator(S, ']');
    Exit;
  end;
  Fail(S, gpJsErrorUnexpectedToken, 'Expected destructuring pattern');
end;

// 65.m: scan one ClassElementName starting at token AIdx (private,
// computed, or literal name); returns the index just past it, or -1.
function ScanElementNameEnd(const S: TGpJsParseState; const AIdx: Integer): Integer;
var
  Tok: TGpJsToken;
  I, Depth: Integer;
begin
  Result := -1;
  if (AIdx < 0) or (AIdx > High(S.Tokens)) then
    Exit;
  Tok := S.Tokens[AIdx];
  if (Tok.Kind = gpJsTokenPunctuator) and (Tok.Text = '#') then
  begin
    if (AIdx + 1 <= High(S.Tokens)) and
      ((S.Tokens[AIdx + 1].Kind = gpJsTokenIdentifier) or
       (S.Tokens[AIdx + 1].Kind = gpJsTokenKeyword)) and
      (S.Tokens[AIdx + 1].Start - Tok.Start = 1) then
      Result := AIdx + 2;
    Exit;
  end;
  if (Tok.Kind = gpJsTokenPunctuator) and (Tok.Text = '[') then
  begin
    Depth := 0;
    for I := AIdx to High(S.Tokens) do
    begin
      if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = '[') then
        Inc(Depth)
      else if (S.Tokens[I].Kind = gpJsTokenPunctuator) and (S.Tokens[I].Text = ']') then
      begin
        Dec(Depth);
        if Depth = 0 then
          Exit(I + 1);
      end;
    end;
    Exit;
  end;
  if (Tok.Kind = gpJsTokenIdentifier) or (Tok.Kind = gpJsTokenKeyword) or
    (Tok.Kind = gpJsTokenString) or (Tok.Kind = gpJsTokenNumber) or
    (Tok.Kind = gpJsTokenBigInt) then
    Result := AIdx + 1;
end;

// 65.m: async/generator method prefix lookahead at the current
// token. True when the tokens form `async name(`, `async *name(`,
// or `*name(` (the name may be private or computed). A method
// merely named `async` does not match.
function MethodPrefixAt(const S: TGpJsParseState;
  out AIsAsync, AIsGenerator: Boolean): Boolean;
var
  T: TGpJsToken;
  EndIdx: Integer;
begin
  AIsAsync := False;
  AIsGenerator := False;
  Result := False;
  T := Current(S);
  if (T.Kind = gpJsTokenKeyword) and (T.Text = 'async') then
  begin
    if S.Index + 1 > High(S.Tokens) then
      Exit;
    var NextTok := S.Tokens[S.Index + 1];
    if NextTok.Line <> T.Line then
      Exit; // [no LineTerminator here] after async
    if (NextTok.Kind = gpJsTokenPunctuator) and (NextTok.Text = '*') then
    begin
      EndIdx := ScanElementNameEnd(S, S.Index + 2);
      if (EndIdx < 0) or (EndIdx > High(S.Tokens)) then
        Exit;
      if (S.Tokens[S.Index + 2].Line <> NextTok.Line) then
        Exit;
      if (S.Tokens[EndIdx].Kind <> gpJsTokenPunctuator) or
        (S.Tokens[EndIdx].Text <> '(') then
        Exit;
      AIsAsync := True;
      AIsGenerator := True;
      Result := True;
      Exit;
    end;
    EndIdx := ScanElementNameEnd(S, S.Index + 1);
    if (EndIdx < 0) or (EndIdx > High(S.Tokens)) then
      Exit;
    if (S.Tokens[EndIdx].Kind <> gpJsTokenPunctuator) or
      (S.Tokens[EndIdx].Text <> '(') then
      Exit;
    AIsAsync := True;
    Result := True;
    Exit;
  end;
  if (T.Kind = gpJsTokenPunctuator) and (T.Text = '*') then
  begin
    EndIdx := ScanElementNameEnd(S, S.Index + 1);
    if (EndIdx < 0) or (EndIdx > High(S.Tokens)) then
      Exit;
    if (S.Tokens[EndIdx].Kind <> gpJsTokenPunctuator) or
      (S.Tokens[EndIdx].Text <> '(') then
      Exit;
    AIsGenerator := True;
    Result := True;
  end;
end;

function IsIterationStatement(const AKind: TGpJsNodeKind): Boolean;
begin
  Result := AKind in [gpJsNodeWhile, gpJsNodeDoWhile, gpJsNodeFor,
    gpJsNodeForIn, gpJsNodeForOf];
end;

procedure CheckStatementJumps(var S: TGpJsParseState; const ABlock: TGpJsNode);
var
  Labels: TDictionary<string, Boolean>;

  procedure Walk(const ANode: TGpJsNode; const ACanBreak, ACanContinue: Boolean);
  begin
    if S.Failed or (ANode.Kind in [gpJsNodeFunction, gpJsNodeFunctionDecl,
      gpJsNodeClassExpr, gpJsNodeClassDecl]) then
      Exit;
    if ANode.Kind in [gpJsNodeBreak, gpJsNodeContinue] then
    begin
      var IsContinue := ANode.Kind = gpJsNodeContinue;
      var Valid: Boolean;
      if ANode.Text = '' then
        Valid := (IsContinue and ACanContinue) or (not IsContinue and ACanBreak)
      else
      begin
        var LabelIsLoop: Boolean;
        Valid := Labels.TryGetValue(ANode.Text, LabelIsLoop) and
          (not IsContinue or LabelIsLoop);
      end;
      if not Valid then
        Fail(S, gpJsErrorUnexpectedToken, 'Invalid break or continue');
      Exit;
    end;
    if ANode.Kind = gpJsNodeLabeled then
    begin
      var Body := ANode.Children[0];
      while Body.Kind = gpJsNodeLabeled do
        Body := Body.Children[0];
      if Labels.ContainsKey(ANode.Text) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Duplicate label: ' + ANode.Text);
        Exit;
      end;
      Labels.Add(ANode.Text, IsIterationStatement(Body.Kind));
    end;
    var IsLoop := IsIterationStatement(ANode.Kind);
    for var Child in ANode.Children do
      Walk(Child, ACanBreak or IsLoop or (ANode.Kind = gpJsNodeSwitch), ACanContinue or IsLoop);
    if ANode.Kind = gpJsNodeLabeled then
      Labels.Remove(ANode.Text);
  end;

begin
  Labels := TDictionary<string, Boolean>.Create;
  try
    Walk(ABlock, False, False);
  finally
    Labels.Free;
  end;
end;

function ParseClass(var S: TGpJsParseState; const AIsDecl: Boolean): TGpJsNode;
var
  T, KeyTok: TGpJsToken;
  SuperNode, Member, KeyNode, FuncNode, InitNode: TGpJsNode;
  IsComputed, IsStatic, CtorFound, IsCtor: Boolean;
  IsPrivate, IsAsyncM, IsGenM: Boolean;
  AccKind: string;
  ParamCount: Integer;
  SavedStrict: Boolean;
  SavedAsyncDepth, SavedGenDepth, SavedFuncDepth, SavedSuperDepth: Integer;
  SavedNewTarget, SavedClassInitializer: Boolean;
begin
  T := Current(S);
  Advance(S); // class
  if AIsDecl then
    Result := NewStmt(gpJsNodeClassDecl, T)
  else
    Result := NewStmt(gpJsNodeClassExpr, T);
  if (Current(S).Kind = gpJsTokenIdentifier) or
    (CurrentIsKeyword(S, 'await') and IsAwaitIdentifier(S)) then
  begin
    if IsStrictReservedWord(Current(S).Text) or
      (Current(S).Text = 'arguments') or (Current(S).Text = 'eval') then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid class binding name');
      Exit;
    end;
    Result.Text := Current(S).Text;
    Advance(S);
  end
  else if AIsDecl then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Class declaration requires a name');
    Exit;
  end;
  SavedStrict := S.StrictMode;
  S.StrictMode := True;
  SuperNode := MakeNode(gpJsNodeInvalid);
  if MatchKeyword(S, 'extends') then
  begin
    SuperNode := ParseMember(S);
    if S.Failed then
      Exit;
  end;
  AddChild(Result, SuperNode);
  if not ExpectPunctuator(S, '{') then
    Exit;
  CtorFound := False;
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    if Current(S).Kind = gpJsTokenEof then
    begin
      Fail(S, gpJsErrorUnexpectedEof, 'Expected } in class body');
      Exit;
    end;
    if MatchPunctuator(S, ';') then
      Continue;
    Member := NewStmt(gpJsNodeClassMember, Current(S));
    IsStatic := False;
    IsPrivate := False;
    IsAsyncM := False;
    IsGenM := False;
    if CurrentIsKeyword(S, 'static') then
    begin
      var NextTok := Current(S);
      if S.Index + 1 < Length(S.Tokens) then
        NextTok := S.Tokens[S.Index + 1];
      if (NextTok.Kind = gpJsTokenPunctuator) and (NextTok.Text = '{') then
      begin
        Advance(S); // static
        Member.Text := 'staticblock';
        // A static block is its own function-like context: no
        // return/await/yield of an enclosing function leaks in.
        SavedAsyncDepth := S.AsyncDepth;
        SavedGenDepth := S.GeneratorDepth;
        SavedFuncDepth := S.FunctionDepth;
        SavedSuperDepth := S.SuperDepth;
        SavedNewTarget := S.NewTargetAllowed;
        SavedClassInitializer := S.ClassInitializer;
        S.AsyncDepth := -1;
        S.GeneratorDepth := 0;
        S.FunctionDepth := 0;
        S.SuperDepth := 1; // super refers to the superclass (static context)
        S.NewTargetAllowed := True;
        S.ClassInitializer := True;
        var StaticBlock := ParseBlock(S);
         CheckStatementJumps(S, StaticBlock);
        AddChild(Member, StaticBlock);
        S.AsyncDepth := SavedAsyncDepth;
        S.GeneratorDepth := SavedGenDepth;
        S.FunctionDepth := SavedFuncDepth;
        S.SuperDepth := SavedSuperDepth;
        S.NewTargetAllowed := SavedNewTarget;
        S.ClassInitializer := SavedClassInitializer;
        AddChild(Result, Member);
        if S.Failed then
          Exit;
        Continue;
      end;
      // `static` is the element name itself when '(' / '=' / ';' /
      // '}' follows (a method or field named "static").
      if not ((NextTok.Kind = gpJsTokenPunctuator) and
          ((NextTok.Text = '(') or (NextTok.Text = '=') or
           (NextTok.Text = ';') or (NextTok.Text = '}'))) and
        (NextTok.Kind <> gpJsTokenEof) then
      begin
        Advance(S);
        IsStatic := True;
      end;
    end;
    AccKind := AccessorKindAt(S);
    if AccKind <> '' then
      Advance(S) // get | set
    else if MethodPrefixAt(S, IsAsyncM, IsGenM) then
    begin
      if IsAsyncM then
        Advance(S); // async
      if IsGenM then
        Advance(S); // *
    end;
    // Element name: a PrivateName (#name) or a PropertyName.
    if CurrentIsPunctuator(S, '#') then
    begin
      var HashTok := Current(S);
      Advance(S); // #
      var PrivTok := Current(S);
      if ((PrivTok.Kind <> gpJsTokenIdentifier) and
          (PrivTok.Kind <> gpJsTokenKeyword)) or
        (PrivTok.Start - HashTok.Start <> 1) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected private name after #');
        Exit;
      end;
      Advance(S);
      IsPrivate := True;
      KeyTok := PrivTok;
      IsComputed := False;
      KeyNode := NewStmt(gpJsNodePrivateName, HashTok);
      KeyNode.Text := PrivTok.Text;
      KeyNode.EndPos := PrivTok.EndPos;
      if PrivTok.Text = 'constructor' then
      begin
        Fail(S, gpJsErrorUnexpectedToken,
          'Private name #constructor is not allowed');
        Exit;
      end;
    end
    else
    begin
      ParsePropertyKey(S, KeyNode, KeyTok, IsComputed);
      if S.Failed then
        Exit;
    end;
    if not IsPrivate and not IsComputed then
    begin
      if IsStatic and (KeyNode.StringValue = 'prototype') then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Static element cannot be named prototype');
        Exit;
      end;
      if (KeyNode.StringValue = 'constructor') and
        (((AccKind <> '') and not IsStatic) or not CurrentIsPunctuator(S, '(')) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Invalid element named constructor');
        Exit;
      end;
    end;
    if AccKind <> '' then
    begin
      if not CurrentIsPunctuator(S, '(') then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Accessor requires a method body');
        Exit;
      end;
      FuncNode := NewStmt(gpJsNodeFunction, KeyTok);
      FuncNode.Operator := AccKind;
      ParseFunctionParamsAndBody(S, FuncNode, False, False, True);
      if S.Failed then
        Exit;
      ParamCount := Length(FuncNode.Children) - 1;
      if (AccKind = 'get') and (ParamCount <> 0) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Getter must have no parameters');
        Exit;
      end;
      if (AccKind = 'set') and ((ParamCount <> 1) or (FuncNode.Children[1].Operator <> '')) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Setter must have one plain parameter');
        Exit;
      end;
      Member.Text := AccKind;
      if IsPrivate then
        Member.Text := 'p' + Member.Text;
      if IsStatic then
        Member.Text := 'static' + Member.Text;
      AddChild(Member, KeyNode);
      AddChild(Member, FuncNode);
    end
    else if CurrentIsPunctuator(S, '(') then
    begin
      FuncNode := NewStmt(gpJsNodeFunction, KeyTok);
      FuncNode.Operator := 'method';
      if IsAsyncM then
        AppendOpFlag(FuncNode, 'async');
      if IsGenM then
        AppendOpFlag(FuncNode, 'gen');
      IsCtor := not IsStatic and not IsPrivate and not IsComputed and
        (KeyNode.StringValue = 'constructor');
      ParseFunctionParamsAndBody(S, FuncNode, IsAsyncM, IsGenM, True,
        IsCtor and (SuperNode.Kind <> gpJsNodeInvalid));
      if S.Failed then
        Exit;
      if IsCtor then
      begin
        if IsAsyncM or IsGenM then
        begin
          Fail(S, gpJsErrorUnexpectedToken,
            'Constructor cannot be async or a generator');
          Exit;
        end;
        if CtorFound then
        begin
          Fail(S, gpJsErrorUnexpectedToken, 'Duplicate constructor');
          Exit;
        end;
        Member.Text := 'constructor';
        CtorFound := True;
      end
      else
      begin
        Member.Text := 'method';
        if IsPrivate then
          Member.Text := 'p' + Member.Text;
        if IsStatic then
          Member.Text := 'static' + Member.Text;
      end;
      AddChild(Member, KeyNode);
      AddChild(Member, FuncNode);
    end
    else
    begin
      Member.Text := 'field';
      if IsPrivate then
        Member.Text := 'p' + Member.Text;
      if IsStatic then
        Member.Text := 'static' + Member.Text;
      InitNode := MakeNode(gpJsNodeInvalid);
      if MatchPunctuator(S, '=') then
      begin
        SavedAsyncDepth := S.AsyncDepth;
        SavedGenDepth := S.GeneratorDepth;
        SavedSuperDepth := S.SuperDepth;
        SavedNewTarget := S.NewTargetAllowed;
        SavedClassInitializer := S.ClassInitializer;
        S.AsyncDepth := 0;
        S.GeneratorDepth := 0;
        S.SuperDepth := 1;
        S.NewTargetAllowed := True;
        S.ClassInitializer := True;
        InitNode := ParseAssignment(S);
        S.AsyncDepth := SavedAsyncDepth;
        S.GeneratorDepth := SavedGenDepth;
        S.SuperDepth := SavedSuperDepth;
        S.NewTargetAllowed := SavedNewTarget;
        S.ClassInitializer := SavedClassInitializer;
        if S.Failed then
          Exit;
      end;
      ExpectSemicolon(S);
      if S.Failed then
        Exit;
      AddChild(Member, KeyNode);
      AddChild(Member, InitNode);
    end;
    AddChild(Result, Member);
  end;
  if not S.Failed then
    ExpectPunctuator(S, '}');
  S.StrictMode := SavedStrict;
  if S.Failed then
    Exit;
  // 65.m: duplicate private names are a SyntaxError, except one
  // getter/setter pair sharing a name at the same placement.
  for var PI := 1 to High(Result.Children) do
  begin
    var PM := Result.Children[PI];
    if (PM.Text = 'staticblock') or (Length(PM.Children) = 0) then
      Continue;
    var PK := PM.Children[0];
    if PK.Kind <> gpJsNodePrivateName then
      Continue;
    var PCount := 0;
    var PHasGet := False;
    var PHasSet := False;
    for var PJ := 1 to High(Result.Children) do
    begin
      var QM := Result.Children[PJ];
      if (QM.Text = 'staticblock') or (Length(QM.Children) = 0) then
        Continue;
      var QK := QM.Children[0];
      if (QK.Kind <> gpJsNodePrivateName) or (QK.Text <> PK.Text) then
        Continue;
      if (Copy(QM.Text, 1, 6) = 'static') <> (Copy(PM.Text, 1, 6) = 'static') then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Duplicate private name #' + PK.Text);
        Exit;
      end;
      Inc(PCount);
      if (QM.Text = 'get') or (QM.Text = 'pget') or
        (QM.Text = 'staticget') or (QM.Text = 'staticpget') then
        PHasGet := True
      else if (QM.Text = 'set') or (QM.Text = 'pset') or
        (QM.Text = 'staticset') or (QM.Text = 'staticpset') then
        PHasSet := True;
    end;
    if (PCount > 1) and not ((PCount = 2) and PHasGet and PHasSet) then
    begin
      Fail(S, gpJsErrorUnexpectedToken,
        'Duplicate private name #' + PK.Text);
      Exit;
    end;
  end;
  if not CtorFound then
  begin
    // Synthesized default constructor member.
    FuncNode := NewStmt(gpJsNodeFunction, T);
    var BodyNode := NewStmt(gpJsNodeBlock, T);
    BodyNode.StrictMode := True; // synthesized constructor is class-strict
    if SuperNode.Kind <> gpJsNodeInvalid then
    begin
      var CallNode := MakeNode(gpJsNodeCall);
      CallNode.Operator := 'default-super';
      CallNode.Start := T.Start;
      CallNode.Line := T.Line;
      CallNode.Column := T.Column;
      AppendChildInline(CallNode, NewStmt(gpJsNodeSuper, T));
      AddChild(BodyNode, CallNode);
      AddChild(FuncNode, BodyNode);
    end
    else
      AddChild(FuncNode, BodyNode);
    Member := NewStmt(gpJsNodeClassMember, T);
    Member.Text := 'constructor';
    AddChild(Member, TGpJsNode.MakeLiteralString('constructor', T.Start, T.EndPos, T.Line, T.Column));
    AddChild(Member, FuncNode);
    AddChild(Result, Member);
  end;
end;

function ExpectFromSpecifier(var S: TGpJsParseState; out ASpecifier: string): Boolean;
begin
  Result := False;
  ASpecifier := '';
  if not ((Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'from')) then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected from in module declaration');
    Exit;
  end;
  Advance(S);
  if Current(S).Kind <> gpJsTokenString then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected module specifier string');
    Exit;
  end;
  ASpecifier := Current(S).StringValue;
  Advance(S);
  Result := True;
end;

procedure ParseImportAttributes(var S: TGpJsParseState; var ARequest: TGpJsNode);
begin
  if not MatchKeyword(S, 'with') then
    Exit;
  if not ExpectPunctuator(S, '{') then
    Exit;
  while not S.Failed and not CurrentIsPunctuator(S, '}') do
  begin
    var Key := Current(S);
    var Name := Key.Text;
    if Key.Kind = gpJsTokenString then
      Name := Key.StringValue
    else if not (Key.Kind in [gpJsTokenIdentifier, gpJsTokenKeyword]) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected import attribute key');
      Exit;
    end;
    for var I := 0 to Length(ARequest.StringParts) div 2 - 1 do
      if ARequest.StringParts[2 * I] = Name then
        Fail(S, gpJsErrorUnexpectedToken, 'Duplicate import attribute: ' + Name);
    Advance(S);
    if not ExpectPunctuator(S, ':') then
      Exit;
    if Current(S).Kind <> gpJsTokenString then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected string-valued import attribute');
      Exit;
    end;
    ARequest.StringParts := ARequest.StringParts + [Name, Current(S).StringValue];
    Advance(S);
    if not MatchPunctuator(S, ',') then
      Break;
  end;
  ExpectPunctuator(S, '}');
end;

procedure CheckModuleExportName(var S: TGpJsParseState; const AToken: TGpJsToken);
begin
  if AToken.Kind <> gpJsTokenString then
    Exit;
  var Index := 1;
  while Index <= Length(AToken.StringValue) do
  begin
    var C := AToken.StringValue[Index];
    Inc(Index);
    if not C.IsSurrogate then
      Continue;
    if C.IsHighSurrogate and (Index <= Length(AToken.StringValue)) and
      AToken.StringValue[Index].IsLowSurrogate then
      Inc(Index)
    else
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Module export name contains an unpaired surrogate');
      Exit;
    end;
  end;
end;

function ParseModuleBindingList(var S: TGpJsParseState;
  const AIsImport: Boolean): TArray<TGpJsNode>;
var
  Tok: TGpJsToken;
  Binding: TGpJsNode;
  ImportedName, LocalName: string;
begin
  Result := nil;
  // '{' already consumed by caller
  while (not S.Failed) and (not CurrentIsPunctuator(S, '}')) do
  begin
    Tok := Current(S);
    CheckModuleExportName(S, Tok);
    if Tok.Kind in [gpJsTokenIdentifier, gpJsTokenKeyword] then
      ImportedName := Tok.Text
    else if Tok.Kind = gpJsTokenString then
      ImportedName := Tok.StringValue
    else
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected binding name in module declaration');
      Exit;
    end;
    Advance(S);
    LocalName := ImportedName;
    if (Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'as') then
    begin
      Advance(S);
      CheckModuleExportName(S, Current(S));
      if (Current(S).Kind = gpJsTokenIdentifier) or
        (not AIsImport and (Current(S).Kind = gpJsTokenKeyword)) then
        LocalName := Current(S).Text
      else if (not AIsImport) and (Current(S).Kind = gpJsTokenString) then
        LocalName := Current(S).StringValue
      else
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected name after as');
        Exit;
      end;
      Advance(S);
    end
    else if AIsImport and (Tok.Kind <> gpJsTokenIdentifier) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'String-named bindings require as');
      Exit;
    end;
    if AIsImport then
    begin
      if IsStrictBindingNameForbidden(LocalName) then
        Fail(S, gpJsErrorUnexpectedToken, 'Invalid import binding: ' + LocalName);
      Binding := NewStmt(gpJsNodeImportBinding, Tok)
    end
    else
      Binding := NewStmt(gpJsNodeExportBinding, Tok);
    if not AIsImport and (Tok.Kind = gpJsTokenString) then
      Binding.Operator := 'string-local';
    Binding.Text := LocalName;
    Binding.StringValue := ImportedName;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Binding;
    if not MatchPunctuator(S, ',') then
      Break;
  end;
  ExpectPunctuator(S, '}');
end;

function ParseImportDecl(var S: TGpJsParseState): TGpJsNode;
var
  T, Tok: TGpJsToken;
  Binding: TGpJsNode;
  Bindings: TArray<TGpJsNode>;
  Specifier: string;
  B: TGpJsNode;
begin
  T := Current(S);
  Advance(S); // import
  Result := NewStmt(gpJsNodeImport, T);
  if Current(S).Kind = gpJsTokenString then
  begin
    Result.Text := Current(S).StringValue;
    Advance(S);
    ParseImportAttributes(S, Result);
    ExpectSemicolon(S);
    Exit;
  end;
  Bindings := nil;
  if Current(S).Kind = gpJsTokenIdentifier then
  begin
    Binding := NewStmt(gpJsNodeImportBinding, Current(S));
    Binding.Text := Current(S).Text;
    if IsStrictBindingNameForbidden(Binding.Text) then
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid import binding: ' + Binding.Text);
    Binding.Operator := 'default';
    Binding.StringValue := 'default';
    Advance(S);
    SetLength(Bindings, Length(Bindings) + 1);
    Bindings[High(Bindings)] := Binding;
    if not MatchPunctuator(S, ',') then
    begin
      if ExpectFromSpecifier(S, Specifier) then
      begin
        Result.Text := Specifier;
        AddChild(Result, Binding);
        ParseImportAttributes(S, Result);
        ExpectSemicolon(S);
      end;
      Exit;
    end;
  end;
  if CurrentIsPunctuator(S, '*') then
  begin
    Tok := Current(S);
    Advance(S);
    if not ((Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'as')) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected as after * in import');
      Exit;
    end;
    Advance(S);
    if Current(S).Kind <> gpJsTokenIdentifier then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Expected namespace binding name');
      Exit;
    end;
    Binding := NewStmt(gpJsNodeImportBinding, Tok);
    Binding.Text := Current(S).Text;
    if IsStrictBindingNameForbidden(Binding.Text) then
      Fail(S, gpJsErrorUnexpectedToken, 'Invalid import binding: ' + Binding.Text);
    Binding.Operator := 'namespace';
    Binding.StringValue := '*';
    Advance(S);
    SetLength(Bindings, Length(Bindings) + 1);
    Bindings[High(Bindings)] := Binding;
  end
  else if CurrentIsPunctuator(S, '{') then
  begin
    Advance(S);
    var NamedBindings := ParseModuleBindingList(S, True);
    if S.Failed then
      Exit;
    for B in NamedBindings do
    begin
      SetLength(Bindings, Length(Bindings) + 1);
      Bindings[High(Bindings)] := B;
    end;
  end;
  if not (Current(S).Text = 'from') or
    ((Length(Bindings) = 0) and (S.Tokens[S.Index - 1].Text <> '}')) or
    (S.Tokens[S.Index - 1].Text = ',') then
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected import bindings followed by from');
    Exit;
  end;
  if not ExpectFromSpecifier(S, Specifier) then
    Exit;
  Result.Text := Specifier;
  for B in Bindings do
    AddChild(Result, B);
  ParseImportAttributes(S, Result);
  ExpectSemicolon(S);
end;

function ParseExportDecl(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Decl: TGpJsNode;
  Bindings: TArray<TGpJsNode>;
  Specifier: string;
  B: TGpJsNode;
begin
  T := Current(S);
  Advance(S); // export
  Result := NewStmt(gpJsNodeExport, T);
  if MatchKeyword(S, 'default') then
  begin
    Result.Text := 'default';
    if CurrentIsKeyword(S, 'function') then
    begin
      Decl := ParseFunctionExpr(S, False);
      Decl.Kind := gpJsNodeFunctionDecl;
      if Decl.Text = '' then
        Decl.Text := '#default';
      AddChild(Result, Decl);
    end
    else if CurrentIsKeyword(S, 'async') and (S.Index + 1 < Length(S.Tokens)) and
      (S.Tokens[S.Index + 1].Kind = gpJsTokenKeyword) and
      (S.Tokens[S.Index + 1].Text = 'function') then
    begin
      Advance(S);
      Decl := ParseFunctionExpr(S, True);
      Decl.Kind := gpJsNodeFunctionDecl;
      if Decl.Text = '' then
        Decl.Text := '#default';
      AddChild(Result, Decl);
    end
    else if CurrentIsKeyword(S, 'class') then
    begin
      Decl := ParseClass(S, False);
      Decl.Kind := gpJsNodeClassDecl;
      if Decl.Text = '' then
        Decl.Text := '#default';
      AddChild(Result, Decl);
    end
    else
    begin
      AddChild(Result, ParseAssignment(S));
      if not S.Failed then
        ExpectSemicolon(S);
    end;
    Exit;
  end;
  if CurrentIsPunctuator(S, '*') then
  begin
    Advance(S);
    Result.Text := 'all';
    if (Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'as') then
    begin
      Advance(S);
      if not (Current(S).Kind in [gpJsTokenIdentifier, gpJsTokenKeyword, gpJsTokenString]) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected namespace export name');
        Exit;
      end;
      Result.StringValue := Current(S).Text;
      if Current(S).Kind = gpJsTokenString then
        Result.StringValue := Current(S).StringValue;
      CheckModuleExportName(S, Current(S));
      Result.Operator := 'namespace';
      Advance(S);
    end;
    if not ExpectFromSpecifier(S, Specifier) then
      Exit;
    AddChild(Result, TGpJsNode.MakeLiteralString(Specifier, T.Start, T.EndPos, T.Line, T.Column));
    ParseImportAttributes(S, Result);
    ExpectSemicolon(S);
    Exit;
  end;
  if CurrentIsPunctuator(S, '{') then
  begin
    Advance(S);
    Bindings := ParseModuleBindingList(S, False);
    if S.Failed then
      Exit;
    for B in Bindings do
      AddChild(Result, B);
    if (Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Text = 'from') then
    begin
      Advance(S);
      if Current(S).Kind <> gpJsTokenString then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Expected module specifier string');
        Exit;
      end;
      Result.Text := 'from';
      AddChild(Result, TGpJsNode.MakeLiteralString(Current(S).StringValue,
        Current(S).Start, Current(S).EndPos, Current(S).Line, Current(S).Column));
      Advance(S);
      ParseImportAttributes(S, Result);
    end
    else
      Result.Text := 'list';
    ExpectSemicolon(S);
    Exit;
  end;
  // export <declaration>
  Result.Text := 'decl';
  if CurrentIsKeyword(S, 'async') and (S.Index + 1 < Length(S.Tokens)) and
    (S.Tokens[S.Index + 1].Kind = gpJsTokenKeyword) and
    (S.Tokens[S.Index + 1].Text = 'function') then
  begin
    Advance(S);
    Decl := ParseFunctionDecl(S, True);
  end
  else if CurrentIsKeyword(S, 'var') or CurrentIsKeyword(S, 'let') or CurrentIsKeyword(S, 'const') then
  begin
    Decl := ParseVarDecl(S);
    if not S.Failed then
      ExpectSemicolon(S);
  end
  else if CurrentIsKeyword(S, 'function') then
    Decl := ParseFunctionDecl(S, False)
  else if CurrentIsKeyword(S, 'class') then
    Decl := ParseClass(S, True)
  else
  begin
    Fail(S, gpJsErrorUnexpectedToken, 'Expected export declaration');
    Exit;
  end;
  if not S.Failed then
    AddChild(Result, Decl);
end;

function ParseStatementInner(var S: TGpJsParseState): TGpJsNode;
var
  T: TGpJsToken;
  Node, Body: TGpJsNode;
begin
  Result := MakeNode(gpJsNodeInvalid);
  T := Current(S);
  if T.Kind = gpJsTokenEof then
  begin
    Fail(S, gpJsErrorUnexpectedEof, 'Unexpected end of input');
    Exit;
  end;
  if CurrentIsPunctuator(S, '{') then
    Exit(ParseBlock(S));
  if CurrentIsPunctuator(S, ';') then
  begin
    Advance(S);
    Exit(NewStmt(gpJsNodeEmpty, T));
  end;
  if T.Kind = gpJsTokenKeyword then
  begin
    if (T.Text = 'var') or (T.Text = 'let') or (T.Text = 'const') then
    begin
      Result := ParseVarDecl(S);
      if not S.Failed then
        ExpectSemicolon(S);
      Exit;
    end;
    if T.Text = 'if' then
      Exit(ParseIf(S));
    if T.Text = 'while' then
      Exit(ParseWhile(S));
    if T.Text = 'with' then
      Exit(ParseWith(S));
    if T.Text = 'do' then
      Exit(ParseDoWhile(S));
    if T.Text = 'for' then
      Exit(ParseFor(S));
    if T.Text = 'switch' then
      Exit(ParseSwitch(S));
    if T.Text = 'try' then
      Exit(ParseTry(S));
    if T.Text = 'return' then
    begin
      if S.FunctionDepth = 0 then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'return outside a function');
        Exit;
      end;
      Advance(S);
      Node := NewStmt(gpJsNodeReturn, T);
      // Restricted production: no LineTerminator between return and value.
      if (Current(S).Line = T.Line) and (not CurrentIsPunctuator(S, ';')) and
        (not CurrentIsPunctuator(S, '}')) and (Current(S).Kind <> gpJsTokenEof) then
        AddChild(Node, ParseSequence(S));
      if not S.Failed then
        ExpectSemicolon(S);
      Exit(Node);
    end;
    if T.Text = 'throw' then
    begin
      Advance(S);
      Node := NewStmt(gpJsNodeThrow, T);
      if Current(S).Line > T.Line then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'Line terminator not allowed after throw');
        Exit;
      end;
      AddChild(Node, ParseSequence(S));
      if not S.Failed then
        ExpectSemicolon(S);
      Exit(Node);
    end;
    if (T.Text = 'break') or (T.Text = 'continue') then
    begin
      Advance(S);
      if T.Text = 'break' then
        Node := NewStmt(gpJsNodeBreak, T)
      else
        Node := NewStmt(gpJsNodeContinue, T);
      // Restricted production: label must be on the same line.
      if (Current(S).Kind = gpJsTokenIdentifier) and (Current(S).Line = T.Line) then
      begin
        Node.Text := Current(S).Text;
        Advance(S);
      end;
      ExpectSemicolon(S);
      Exit(Node);
    end;
    if T.Text = 'function' then
      Exit(ParseFunctionDecl(S));
    if T.Text = 'class' then
      Exit(ParseClass(S, True));
    if (T.Text = 'async') and (S.Index + 1 < Length(S.Tokens)) and
      (S.Tokens[S.Index + 1].Kind = gpJsTokenKeyword) and
      (S.Tokens[S.Index + 1].Text = 'function') then
    begin
      Advance(S); // async
      Exit(ParseFunctionDecl(S, True));
    end;
    if (T.Text = 'import') and not ((S.Index + 1 < Length(S.Tokens)) and
      (S.Tokens[S.Index + 1].Kind = gpJsTokenPunctuator) and
      ((S.Tokens[S.Index + 1].Text = '(') or (S.Tokens[S.Index + 1].Text = '.'))) then
    begin
      if (not S.GoalModule) or (S.StmtDepth <> 1) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'import declaration not allowed in a script');
        Exit;
      end;
      Exit(ParseImportDecl(S));
    end;
    if T.Text = 'export' then
    begin
      if (not S.GoalModule) or (S.StmtDepth <> 1) then
      begin
        Fail(S, gpJsErrorUnexpectedToken, 'export declaration not allowed in a script');
        Exit;
      end;
      Exit(ParseExportDecl(S));
    end;
    // other keywords (true/false/null/typeof/...) start an expression statement
  end;
  // LabeledStatement: Identifier ':' Statement
  if (T.Kind = gpJsTokenIdentifier) and (S.Index + 1 < Length(S.Tokens)) and
    (S.Tokens[S.Index + 1].Kind = gpJsTokenPunctuator) and (S.Tokens[S.Index + 1].Text = ':') then
  begin
    if ((T.Text = 'yield') and (S.GeneratorDepth > 0)) or
      ((T.Text = 'await') and ((S.AsyncDepth > 0) or S.GoalModule)) then
    begin
      Fail(S, gpJsErrorUnexpectedToken, 'Reserved word as label: ' + T.Text);
      Exit;
    end;
    Advance(S);
    Advance(S);
    Body := ParseStatement(S);
    if S.Failed then
      Exit;
    Node := NewStmt(gpJsNodeLabeled, T);
    Node.Text := T.Text;
    AddChild(Node, Body);
    Exit(Node);
  end;
  Result := ParseSequence(S);
  if not S.Failed then
    ExpectSemicolon(S);
end;

function ParseStatement(var S: TGpJsParseState): TGpJsNode;
begin
  Inc(S.StmtDepth);
  Result := ParseStatementInner(S);
  Dec(S.StmtDepth);
end;

// 65.m: static-semantics walk over a parsed AST. Every
// PrivateName reference must resolve to a name declared by an
// enclosing class (the heritage expression is checked against
// the outer classes only), and may appear only as a Member key
// or as the left operand of `in`.
function ValidatePrivateNames(const Node: TGpJsNode;
  out AError: TGpJsError; const AHasPrivateName: TGpJsHasPrivateName = nil): Boolean;
var
  Scopes: TList<TDictionary<string, Boolean>>;

  function Declared(const AName: string): Boolean;
  var
    Scope: TDictionary<string, Boolean>;
  begin
    Result := False;
    for Scope in Scopes do
      if Scope.ContainsKey(AName) then
        Exit(True);
    if Assigned(AHasPrivateName) then
      Result := AHasPrivateName(AName);
  end;

  function FailAt(const ANode: TGpJsNode; const AMsg: string): Boolean;
  begin
    AError := TGpJsError.Create(gpJsErrorUnexpectedToken, AMsg,
      ANode.Start, ANode.EndPos, ANode.Line, ANode.Column);
    Result := False;
  end;

  function Walk(const N: TGpJsNode): Boolean;
  var
    I: Integer;
    Decl: TDictionary<string, Boolean>;
    M, K: TGpJsNode;
    Ok: Boolean;
  begin
    Result := True;
    if (N.Kind = gpJsNodeClassDecl) or (N.Kind = gpJsNodeClassExpr) then
    begin
      if (Length(N.Children) > 0) and not Walk(N.Children[0]) then
        Exit(False);
      Decl := TDictionary<string, Boolean>.Create;
      try
        for I := 1 to High(N.Children) do
        begin
          M := N.Children[I];
          if (M.Text <> 'staticblock') and (Length(M.Children) > 0) then
          begin
            K := M.Children[0];
            if K.Kind = gpJsNodePrivateName then
              Decl.AddOrSetValue(K.Text, True);
          end;
        end;
        Scopes.Add(Decl);
        Ok := True;
        for I := 1 to High(N.Children) do
          if not Walk(N.Children[I]) then
          begin
            Ok := False;
            Break;
          end;
        Scopes.Delete(Scopes.Count - 1);
        Result := Ok;
      finally
        Decl.Free;
      end;
      Exit;
    end;
    if N.Kind = gpJsNodeClassMember then
    begin
      // Children[0] is the element name: a PrivateName there is
      // the declaration itself, not a reference.
      for I := 0 to High(N.Children) do
      begin
        if (I = 0) and (N.Children[I].Kind = gpJsNodePrivateName) then
          Continue;
        if not Walk(N.Children[I]) then
          Exit(False);
      end;
      Exit;
    end;
    if N.Kind = gpJsNodeMember then
    begin
      if Length(N.Children) < 1 then
        Exit;
      if not Walk(N.Children[0]) then
        Exit(False);
      if Length(N.Children) > 1 then
      begin
        if N.Children[1].Kind = gpJsNodePrivateName then
        begin
          if N.Children[0].Kind = gpJsNodeSuper then
            Exit(FailAt(N.Children[1],
              'Private names are not allowed on super'));
          if not Declared(N.Children[1].Text) then
            Exit(FailAt(N.Children[1],
              'Private name #' + N.Children[1].Text +
              ' is not declared in this class'));
          Exit;
        end;
        if not Walk(N.Children[1]) then
          Exit(False);
      end;
      Exit;
    end;
    if (N.Kind = gpJsNodeBinary) and (N.Operator = 'in') and
      (Length(N.Children) > 0) and
      (N.Children[0].Kind = gpJsNodePrivateName) then
    begin
      if not Declared(N.Children[0].Text) then
        Exit(FailAt(N.Children[0],
          'Private name #' + N.Children[0].Text +
          ' is not declared in this class'));
      if (Length(N.Children) > 1) and not Walk(N.Children[1]) then
        Exit(False);
      Exit;
    end;
    if N.Kind = gpJsNodePrivateName then
      Exit(FailAt(N,
        'Private name #' + N.Text +
        ' may only be used as a member or with in'));
    for I := 0 to High(N.Children) do
      if not Walk(N.Children[I]) then
        Exit(False);
  end;

begin
  AError := Default(TGpJsError);
  Scopes := TList<TDictionary<string, Boolean>>.Create;
  try
    Result := Walk(Node);
  finally
    Scopes.Free;
  end;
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
  S := Default(TGpJsParseState);
  S.Tokens := Lexed.Value;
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
  var PrivErr: TGpJsError;
  if not ValidatePrivateNames(Ast, PrivErr) then
  begin
    Result := TGpJsParseResult.Err(PrivErr);
    Exit;
  end;
  Result := TGpJsParseResult.Ok(Ast);
end;

procedure ValidateModuleDeclarations(var S: TGpJsParseState; const AProgram: TGpJsNode);
var
  Lexical, Variables, ExportNames: TDictionary<string, Boolean>;
  LocalExports: TList<string>;

  procedure AddUnique(const ASet: TDictionary<string, Boolean>; const AName: string);
  begin
    if ASet.ContainsKey(AName) then
      Fail(S, gpJsErrorUnexpectedToken, 'Duplicate module name: ' + AName)
    else
      ASet.Add(AName, True);
  end;

  procedure CollectVars(const ANode: TGpJsNode);
  begin
    case ANode.Kind of
      gpJsNodeVarDecl:
        if ANode.Text = 'var' then
          for var Name in GpJsBoundNames(ANode) do
            Variables.AddOrSetValue(Name, True);
      gpJsNodeFunction, gpJsNodeFunctionDecl, gpJsNodeClassExpr, gpJsNodeClassDecl:
        Exit;
    else
      for var Child in ANode.Children do
        CollectVars(Child);
    end;
  end;

  procedure AddDeclaration(const ANode: TGpJsNode);
  begin
    if ((ANode.Kind = gpJsNodeVarDecl) and (ANode.Text <> 'var')) or
      (ANode.Kind in [gpJsNodeFunctionDecl, gpJsNodeClassDecl]) then
      for var Name in GpJsBoundNames(ANode) do
        AddUnique(Lexical, Name)
    else
      CollectVars(ANode);
  end;

begin
  Lexical := TDictionary<string, Boolean>.Create;
  Variables := TDictionary<string, Boolean>.Create;
  ExportNames := TDictionary<string, Boolean>.Create;
  LocalExports := TList<string>.Create;
  try
    for var Stmt in AProgram.Children do
      case Stmt.Kind of
        gpJsNodeImport:
          for var Binding in Stmt.Children do
            AddUnique(Lexical, Binding.Text);
        gpJsNodeExport:
          if Stmt.Text = 'decl' then
          begin
            AddDeclaration(Stmt.Children[0]);
            for var Name in GpJsBoundNames(Stmt.Children[0]) do
              AddUnique(ExportNames, Name);
          end
          else if Stmt.Text = 'default' then
          begin
            AddUnique(ExportNames, 'default');
            AddDeclaration(Stmt.Children[0]);
          end
          else if Stmt.Text = 'all' then
          begin
            if Stmt.Operator = 'namespace' then
              AddUnique(ExportNames, Stmt.StringValue);
          end
          else
            for var Binding in Stmt.Children do
              if Binding.Kind = gpJsNodeExportBinding then
              begin
                AddUnique(ExportNames, Binding.Text);
                if Stmt.Text = 'list' then
                begin
                  if Binding.Operator = 'string-local' then
                    Fail(S, gpJsErrorUnexpectedToken, 'Local export requires a binding identifier');
                  LocalExports.Add(Binding.StringValue);
                end;
              end;
      else
        AddDeclaration(Stmt);
      end;
    for var Name in Lexical.Keys do
      if Variables.ContainsKey(Name) then
        Fail(S, gpJsErrorUnexpectedToken, 'Module lexical declaration conflicts with var: ' + Name);
    for var Name in LocalExports do
      if not Lexical.ContainsKey(Name) and not Variables.ContainsKey(Name) then
        Fail(S, gpJsErrorUnexpectedToken, 'Export has no local binding: ' + Name);
  finally
    LocalExports.Free;
    ExportNames.Free;
    Variables.Free;
    Lexical.Free;
  end;
end;

function ParseProgramGoal(const Source: string;
  const AIsModule, AInheritStrict: Boolean;
  const AAllowNewTarget: Boolean = False;
  const AHasPrivateName: TGpJsHasPrivateName = nil;
  const ASuperDepth: Integer = 0;
  const AClassInitializer: Boolean = False): TGpJsParseResult;
var
  Lexed: TGpJsLexResult;
  S: TGpJsParseState;
  Prog: TGpJsNode;
begin
  Lexed := TGpJsLexer.Tokenize(Source);
  if Lexed.IsError then
  begin
    Result := TGpJsParseResult.Err(Lexed.Error);
    Exit;
  end;
  S := Default(TGpJsParseState);
  S.GoalModule := AIsModule;
  S.NewTargetAllowed := AAllowNewTarget;
  S.SuperDepth := ASuperDepth;
  S.ClassInitializer := AClassInitializer;
  S.StrictMode := AIsModule or AInheritStrict; // module / inherited-strict code is strict
  S.Tokens := Lexed.Value;
  if Length(S.Tokens) > 0 then
    Prog := NewStmt(gpJsNodeProgram, S.Tokens[0])
  else
    Prog := MakeNode(gpJsNodeProgram);
  // Directive prologue: leading bare string-literal statements; a
  // 'use strict' directive enables strict mode for the whole program.
  // String literals in the prologue are still parsed as ExpressionStatement
  // nodes so their value contributes to the completion value (e.g. eval('"g"')).
  while IsLeadingDirective(S) do
  begin
    if (Current(S).StringValue = 'use strict') and (not Current(S).HasEscape) then
      S.StrictMode := True;
    AddChild(Prog, ParseStatement(S));
    if S.Failed then
      Break;
  end;
  Prog.StrictMode := S.StrictMode; // effective strictness of the program
  if AIsModule then
    Prog.Operator := 'module';
  while (not S.Failed) and (Current(S).Kind <> gpJsTokenEof) do
    AddChild(Prog, ParseStatement(S));
  if not S.Failed then
    CheckBlockDeclaredNames(S, Prog);
  if AIsModule and not S.Failed then
    CheckStatementJumps(S, Prog);
  if AIsModule and not S.Failed then
    ValidateModuleDeclarations(S, Prog);
  if S.Failed then
  begin
    Result := TGpJsParseResult.Err(S.Error);
    Exit;
  end;
  var PrivErr2: TGpJsError;
  if not ValidatePrivateNames(Prog, PrivErr2, AHasPrivateName) then
  begin
    Result := TGpJsParseResult.Err(PrivErr2);
    Exit;
  end;
  Result := TGpJsParseResult.Ok(Prog);
end;

class function TGpJsParser.ParseProgram(const Source: string): TGpJsParseResult;
begin
  Result := ParseProgramGoal(Source, False, False);
end;

class function TGpJsParser.ParseModule(const Source: string): TGpJsParseResult;
begin
  Result := ParseProgramGoal(Source, True, False);
end;

class function TGpJsParser.ParseProgramStrict(const Source: string): TGpJsParseResult;
begin
  Result := ParseProgramGoal(Source, False, True);
end;

class function TGpJsParser.ParseEval(const Source: string; const AStrict,
  AAllowNewTarget: Boolean; const AHasPrivateName: TGpJsHasPrivateName;
  const ASuperDepth: Integer; const AClassInitializer: Boolean): TGpJsParseResult;
begin
  Result := ParseProgramGoal(Source, False, AStrict, AAllowNewTarget, AHasPrivateName,
    ASuperDepth, AClassInitializer);
end;

end.
