{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit StubsSelfTest;

{ Seeded fixture for tools/check-stubs.ps1 -SelfTest (PLAN step 64.a).
  Nothing builds it; it is compiled by hand to stay valid Pascal.
  check-stubs.ps1 must flag exactly the stubs marked "Flagged:" below -
  the fake stubs inside the const string and the three comments must not
  be flagged, and the real bodies must not be flagged. }

interface

uses
  System.SysUtils;

type
  TSel = class(TObject)
  strict private
    FX: Integer;
  public
    // Flagged: EMPTY
    procedure EmptyStub;
    // Flagged: COMMENT-ONLY (line comment inside the body)
    function CommentStub: string;
    // Flagged: COMMENT-ONLY (paren comment inside the body)
    function BlockCommentStub: string;
    // Flagged: CONST-RETURN (trailing comment must not hide the constant)
    function ConstStringStub: string;
    // Flagged: CONST-RETURN
    function ConstIntStub: Integer;
    // Flagged: EXIT-ONLY
    function ExitStub: Boolean;
    // Flagged: EMPTY (default-parameter string must not confuse the scan)
    procedure ParamStub(const AValue: string = 'x');
    // Flagged: EMPTY (multi-line signature, comment inside the parameter list)
    procedure MultiLineStub(
      const AValue: Integer; // comment
      const AText: string);
    // Flagged: EMPTY (var section between signature and begin)
    procedure WithVarStub;
    // Not flagged: real body with case/try nesting, strings and comments
    // containing begin/end keywords.
    procedure RealBody;
    // Not flagged: single inherited call
    constructor Create;
    // Flagged: EMPTY (resync check - the real bodies above must not swallow it)
    procedure AfterRealStub;
    // Flagged: EMPTY (nested routine definitions in the declaration part
    // must not swallow the enclosing body)
    procedure NestedOuterStub;
    // Not flagged: real enclosing routine; the nested InnerStubFunc
    // (CONST-RETURN) and InnerInnerStub (EMPTY) are flagged, the nested
    // real routine (Innermost, inside InnerInnerStub) is not. The real
    // routine nested in NestedOuterStub (InnerRealHelper) is not either.
    procedure NestedOuterReal;
    // Not flagged: local record type in the declaration part
    function LocalTypeReal: Integer;
    // Flagged: EMPTY (a local record type must not desync the scan)
    function LocalTypeStub: Integer;
  end;

const
  FakeInString = 'procedure TSel.FakeInString; begin end;';

implementation

{ procedure TSel.FakeInBraceComment; begin end; }
// procedure TSel.FakeInLineComment; begin end;
(* procedure TSel.FakeInParenComment; begin end; *)

procedure TSel.EmptyStub;
begin
end;

function TSel.CommentStub;
begin
  // staged: nothing to return yet
end;

function TSel.BlockCommentStub;
begin
  (* staged: nothing to return yet *)
end;

function TSel.ConstStringStub;
begin
  Result := ''; // staged placeholder
end;

function TSel.ConstIntStub;
begin
  Result := 0;
end;

function TSel.ExitStub;
begin
  Exit;
end;

procedure TSel.ParamStub(const AValue: string = 'x');
begin
end;

procedure TSel.MultiLineStub(
  const AValue: Integer; // comment
  const AText: string);
begin
end;

procedure TSel.WithVarStub;
var
  L: Integer;
begin
end;

procedure TSel.RealBody;
begin
  FX := 0;
  case FX of
    0: FX := 1;
  else
    FX := 2;
  end;
  try
    if FX < 10 then
      FX := FX + 1
    else
      FX := FX - 1;
  finally
    FX := FX + 0; // still zero net change: the body is about the nesting
  end;
  Assert(FX >= 0, 'begin end are just text here');
end;

constructor TSel.Create;
begin
  inherited Create;
end;

procedure TSel.AfterRealStub;
begin
end;

procedure TSel.NestedOuterStub;
  procedure InnerRealHelper;
  begin
    FX := FX + 1;
  end;
begin
end;

procedure TSel.NestedOuterReal;
  function InnerStubFunc: Integer;
  begin
    Result := 0;
  end;
  procedure InnerInnerStub;
    procedure Innermost;
    begin
      FX := FX + 1;
    end;
  begin
  end;
begin
  InnerInnerStub;
  FX := InnerStubFunc;
end;

function TSel.LocalTypeReal: Integer;
type
  TLocalRec = record
    FNum: Integer;
  end;
var
  LRec: TLocalRec;
begin
  LRec.FNum := 1;
  Result := LRec.FNum;
end;

function TSel.LocalTypeStub: Integer;
type
  TLocalRec2 = record
    FNum: Integer;
  end;
var
  LRec: TLocalRec2;
begin
end;

end.
