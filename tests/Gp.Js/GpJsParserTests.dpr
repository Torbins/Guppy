{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsParserTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckOk(const R: TGpJsParseResult; const Name: string);
begin
  if not R.IsOk then
  begin
    Writeln('FAIL ', Name, ': ', R.Error.Message);
    Halt(1);
  end;
end;

procedure CheckErr(const R: TGpJsParseResult; const Code: TGpJsErrorCode; const Name: string);
begin
  if not R.IsError then
  begin
    Writeln('FAIL ', Name, ': expected error');
    Halt(1);
  end;
  if R.Error.Code <> Code then
  begin
    Writeln('FAIL ', Name, ': wrong error code');
    Halt(1);
  end;
end;

var
  R: TGpJsParseResult;
  A: TGpJsAst;
begin
  ReportMemoryLeaksOnShutdown := True;
  R := TGpJsParser.ParseExpression('1 + 2 * 3');
  CheckOk(R, 'precedence additive multiplicative');
  A := R.Value;
  Check(A.Kind = gpJsNodeBinary, 'additive kind');
  Check(A.Operator = '+', 'additive operator');
  Check(Length(A.Children) = 2, 'additive children');
  Check(A.Children[0].Kind = gpJsNodeLiteralNumber, 'left number kind');
  Check(A.Children[0].Number = 1, 'left number');
  Check(A.Children[1].Kind = gpJsNodeBinary, 'right multiplicative kind');
  Check(A.Children[1].Operator = '*', 'multiplicative operator');
  Check(A.Children[1].Children[0].Number = 2, 'multiplicative left');
  Check(A.Children[1].Children[1].Number = 3, 'multiplicative right');

  R := TGpJsParser.ParseExpression('2 * (3 + 4)');
  CheckOk(R, 'parentheses');
  A := R.Value;
  Check(A.Operator = '*', 'parentheses outer operator');
  Check(A.Children[1].Operator = '+', 'parentheses inner operator');
  Check(Length(A.Children[1].Children) = 2, 'parentheses inner children');

  R := TGpJsParser.ParseExpression('2 ** 3 ** 2');
  CheckOk(R, 'exponent right associative');
  A := R.Value;
  Check(A.Operator = '**', 'exponent outer');
  Check(A.Children[0].Number = 2, 'exponent left');
  Check(A.Children[1].Operator = '**', 'exponent right nested');

  R := TGpJsParser.ParseExpression('a ? b : c');
  CheckOk(R, 'conditional');
  A := R.Value;
  Check(A.Kind = gpJsNodeConditional, 'conditional kind');
  Check(Length(A.Children) = 3, 'conditional children');
  Check(A.Children[0].Text = 'a', 'conditional condition');
  Check(A.Children[1].Text = 'b', 'conditional then');
  Check(A.Children[2].Text = 'c', 'conditional else');

  R := TGpJsParser.ParseExpression('a ?? b');
  CheckOk(R, 'nullish');
  Check(R.Value.Operator = '??', 'nullish operator');

  R := TGpJsParser.ParseExpression('a || b && c');
  CheckOk(R, 'logical precedence');
  A := R.Value;
  Check(A.Operator = '||', 'logical or outer');
  Check(A.Children[1].Operator = '&&', 'logical and inner');

  R := TGpJsParser.ParseExpression('a === b !== c');
  CheckOk(R, 'equality chain');
  A := R.Value;
  Check(A.Operator = '!==', 'equality right outer');
  Check(A.Children[0].Operator = '===', 'equality left inner');

  R := TGpJsParser.ParseExpression('!a');
  CheckOk(R, 'unary not');
  Check(R.Value.Kind = gpJsNodeUnary, 'unary kind');
  Check(R.Value.Operator = '!', 'unary not operator');

  R := TGpJsParser.ParseExpression('typeof a');
  CheckOk(R, 'typeof');
  Check(R.Value.Operator = 'typeof', 'typeof operator');

  R := TGpJsParser.ParseExpression('a, b, c');
  CheckOk(R, 'sequence');
  A := R.Value;
  Check(A.Kind = gpJsNodeSequence, 'sequence kind');
  Check(Length(A.Children) = 3, 'sequence children');
  Check(A.Children[2].Text = 'c', 'sequence last');

  R := TGpJsParser.ParseExpression('null');
  CheckOk(R, 'null');
  Check(R.Value.Kind = gpJsNodeLiteralNull, 'null kind');

  R := TGpJsParser.ParseExpression('true');
  CheckOk(R, 'true');
  Check(R.Value.Kind = gpJsNodeLiteralBoolean, 'boolean kind');
  Check(R.Value.BooleanValue, 'true value');

  R := TGpJsParser.ParseExpression('false');
  CheckOk(R, 'false');
  Check(not R.Value.BooleanValue, 'false value');

  R := TGpJsParser.ParseExpression('undefined');
  CheckOk(R, 'undefined identifier');
  Check(R.Value.Kind = gpJsNodeIdentifier, 'undefined kind');
  Check(R.Value.Text = 'undefined', 'undefined name');

  R := TGpJsParser.ParseExpression('''hello''');
  CheckOk(R, 'string literal');
  Check(R.Value.Kind = gpJsNodeLiteralString, 'string kind');
  Check(R.Value.StringValue = 'hello', 'string value');

  CheckErr(TGpJsParser.ParseExpression('1 +'), gpJsErrorUnexpectedEof, 'unexpected eof');
  CheckErr(TGpJsParser.ParseExpression('1 2'), gpJsErrorUnexpectedToken, 'trailing token');
  CheckErr(TGpJsParser.ParseExpression('(1'), gpJsErrorUnexpectedToken, 'unclosed paren');
  CheckErr(TGpJsParser.ParseExpression('a ? b'), gpJsErrorUnexpectedToken, 'missing conditional colon');
  CheckErr(TGpJsParser.ParseExpression('@'), gpJsErrorInvalidCharacter, 'lexer error propagated');
  CheckErr(TGpJsParser.ParseExpression('const'), gpJsErrorUnexpectedToken, 'keyword not expression');
  R := TGpJsParser.ParseExpression('let');
  CheckOk(R, 'sloppy let expression');
  Check(R.Value.Kind = gpJsNodeIdentifier, 'sloppy let identifier');

  Writeln('GpJsParserTests PASS');
end.
