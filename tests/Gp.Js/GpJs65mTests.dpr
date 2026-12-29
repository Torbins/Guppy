{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65mTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.m: class elements — public/private fields and methods,
  static blocks, initialization order, private-name validation
  and brand checks. }

uses
  System.SysUtils,
  System.IOUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Modules in '..\..\src\Gp.Js\Gp.Js.Modules.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Conformance in '..\WebPlatform\Gp.Conformance.pas',
  Gp.Conformance.Test262 in '..\WebPlatform\Gp.Conformance.Test262.pas';

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;

function ExecOk(const Source: string): TGpJsValue;
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecBool(const Source: string; const Expected: Boolean;
  const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueBoolean) or (Res.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecNum(const Source: string; const Expected: Double;
  const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (Res.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckParseOk(const Source: string; const Name: string);
begin
  if not TGpJsParser.ParseProgram(Source).IsOk then
  begin
    Writeln('FAIL parse-ok ', Name);
    Halt(1);
  end;
end;

procedure CheckParseErr(const Source: string; const Name: string);
begin
  if TGpJsParser.ParseProgram(Source).IsOk then
  begin
    Writeln('FAIL parse-err ', Name);
    Halt(1);
  end;
end;

procedure CheckRunner;
var
  Root, CasePath, Detail, Description: string;
  Runner: TGpTest262Runner;

  procedure CheckCase(const Source: string; Expected: TGpConfStatus;
    const ExpectedDetail: string = '');
  begin
    TFile.WriteAllText(CasePath, Source, TEncoding.UTF8);
    var Actual := Runner.RunFile(CasePath, Description, Detail);
    if (Actual <> Expected) or
      ((ExpectedDetail <> '') and not Detail.Contains(ExpectedDetail)) then
      raise Exception.CreateFmt('Runner result %d: %s (%s)',
        [Ord(Actual), Detail, Source]);
  end;

begin
  Root := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName);
  TDirectory.CreateDirectory(Root);
  try
    CasePath := TPath.Combine(Root, 'case.js');
    Runner := TGpTest262Runner.Create(Root);
    try
      Runner.TimeoutMs := 2000;

      // Private fields/methods/accessors under the test262 gates.
      CheckCase('var C = class {' +
        ' #x = 41; #m() { return this.#x + 1; }' +
        ' get v() { return this.#m(); } };' +
        'assert.sameValue(new C().v, 42);' +
        'assert.sameValue(C.prototype.hasOwnProperty(''#m''), false);',
        gpConfPass);
      CheckCase('class C { get #x() { return 1; } set #x(v) {}' +
        ' get y() { return this.#x; } set y(v) { this.#x = v; } }' +
        'var c = new C(), d = Object.getOwnPropertyDescriptor(C.prototype, "y");' +
        'assert.sameValue(c.__lookupGetter__("#x"), undefined);' +
        'assert.sameValue(c.__lookupSetter__("#x"), undefined);' +
        'assert.sameValue(c.__lookupGetter__("y"), d.get);' +
        'assert.sameValue(c.__lookupSetter__("y"), d.set);' +
        'Object.defineProperty(c, "y", { value: 3 });' +
        'assert.sameValue(c.__lookupGetter__("y"), undefined);', gpConfPass);
      CheckCase('/*---' + #10 + 'features:' + #10 +
        '  - class-fields-private' + #10 + '  - class-fields-private-in' + #10 +
        '---*/' + #10 +
        'class C { #x = 1; m() { return #x in this; } }' +
        'assert.sameValue(new C().m(), true);' +
        'assert.sameValue(new C().m.call({}), false);',
        gpConfPass);
      CheckCase('/*---' + #10 + 'features:' + #10 +
        '  - nonextensible-applies-to-private' + #10 + '---*/' + #10 + 'throw 1;',
        gpConfSkip, 'nonextensible-applies-to-private');
      // Initialization order: methods before fields, fields in order.
      CheckCase('var log = [];' +
        'class C {' +
        ' a = (log.push(''a''), this.#m());' +
        ' #p = (log.push(''p''), this.#m());' +
        ' #m() { log.push(''m''); return 7; }' +
        ' b = (log.push(''b''), this.#p);' +
        '}' +
        'var c = new C();' +
        'compareArray(log, [''a'', ''m'', ''p'', ''m'', ''b'']);' +
        'assert.sameValue(c.b, 7);',
        gpConfPass);
      // Static blocks run in textual order among static fields,
      // after every static method is defined.
      CheckCase('var log = [];' +
        'class C {' +
        ' static { log.push(this.#sm()); }' +
        ' static x = (log.push(''x''), 1);' +
        ' static #sm() { return ''sm''; }' +
        '}' +
        'compareArray(log, [''sm'', ''x'']);' +
        'assert.sameValue(C.x, 1);',
        gpConfPass);
      // Duplicate private names and undeclared references are
      // parse-time SyntaxErrors.
      CheckCase('class C { #x = 1; #x = 2; }', gpConfFail);
      CheckCase('/*---' + #10 + 'negative:' + #10 + '  phase: parse' + #10 +
        '  type: SyntaxError' + #10 + '---*/' + #10 +
        'class C { #x = 1; #x = 2; }', gpConfPass);
      CheckCase('/*---' + #10 + 'negative:' + #10 + '  phase: parse' + #10 +
        '  type: SyntaxError' + #10 + '---*/' + #10 +
        'class C { m() { return this.#y; } }', gpConfPass);
      CheckCase('/*---' + #10 + 'negative:' + #10 + '  phase: parse' + #10 +
        '  type: SyntaxError' + #10 + '---*/' + #10 +
        'class C { #x = 1; m() { return delete this.#x; } }', gpConfPass);
      CheckCase('/*---' + #10 + 'negative:' + #10 + '  phase: parse' + #10 +
        '  type: SyntaxError' + #10 + '---*/' + #10 +
        'class C { #constructor() {} }', gpConfPass);
      // Runtime TypeErrors: brand check and bad superclass.
      CheckCase('class C { #x = 1; get(o) { return o.#x; } }' +
        'assert.throws(TypeError, function() { new C().get({}); });',
        gpConfPass);
      CheckCase('assert.throws(TypeError, function() {' +
        '  eval(''class C extends ({}) {}''); });', gpConfPass);
      CheckCase('class C extends Symbol {}' +
        'assert.throws(TypeError, function() { new C(); });', gpConfPass);
      CheckCase('var C = class {' +
        '  [($262.gc(), ''x'')] = this.#m();' +
        '  #m() { return 9; } static { $262.gc(); }' +
        '}; assert.sameValue(new C().x, 9);', gpConfPass);
      // Generator private methods.
      CheckCase('class C { *#g() { yield 4; yield 5; }' +
        ' get() { return this.#g(); } }' +
        'var it = new C().get();' +
        'assert.sameValue(it.next().value, 4);' +
        'assert.sameValue(it.next().value, 5);', gpConfPass);
    finally
      Runner.Free;
    end;
  finally
    TDirectory.Delete(Root, True);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- private fields: defaults, isolation, invisibility ----
  CheckExecBool(
    '(function() { class C { #x = 41; get() { return this.#x; }' +
    ' set(v) { this.#x = v; } }' +
    ' var a = new C(); var b = new C(); a.set(1);' +
    ' return a.get() === 1 && b.get() === 41; })()',
    True, 'private field isolation');
  CheckExecBool(
    '(function() { class C { #x; get() { return this.#x; } }' +
    ' return new C().get() === undefined; })()',
    True, 'private field without initializer is undefined');
  CheckExecBool(
    '(function() { class C { #x = 1; } var c = new C();' +
    ' return !c.hasOwnProperty(''#x'') && !(''#x'' in c) &&' +
    ' Object.keys(c).length === 0; })()',
    True, 'private field is not an own property');

  // ---- private methods / accessors ----
  CheckExecBool(
    '(function() { class C { #m() { return 42; } get() { return this.#m(); }' +
    ' ref() { return this.#m; } }' +
    ' var a = new C(); var b = new C();' +
    ' return a.get() === 42 && a.ref() === b.ref() &&' +
    ' a.ref().name === ''#m''; })()',
    True, 'private method shared, named #m');
  CheckExecBool(
    '(function() { class C { #v = 2;' +
    ' get #acc() { return this.#v; } set #acc(x) { this.#v = x * 3; }' +
    ' getAcc() { return this.#acc; } }' +
    ' return new C().getAcc() === 2; })()',
    True, 'private accessor pair parses and runs');
  CheckExecNum(
    'class CA { #v = 2; get #acc() { return this.#v; }' +
    ' set #acc(x) { this.#v = x * 3; } read() { return this.#acc; }' +
    ' write(x) { this.#acc = x; } }' +
    'var ca = new CA(); ca.write(14); ca.read()',
    42, 'private accessor get/set');
  CheckExecBool(
    '(function() { class C { get #g() { return 1; } read() { return this.#g; }' +
    ' write() { this.#g = 2; } }' +
    ' var c = new C(); var threw = false;' +
    ' try { c.write(); } catch (e) { threw = e instanceof TypeError; }' +
    ' return c.read() === 1 && threw; })()',
    True, 'getter-only private accessor: read ok, write TypeError');
  CheckExecBool(
    '(function() { class C { set #s(x) {} read() { return this.#s; } }' +
    ' try { new C().read(); } catch (e) { return e instanceof TypeError; }' +
    ' return false; })()',
    True, 'reading a setter-only private accessor throws');
  CheckExecBool(
    '(function() { class C { #v = 1; get #a() { return 0; }' +
    ' set #a(x) {} m() { return this.#m; } #m() { return 0; } }' +
    ' return true; })()',
    True, 'duplicate-name sanity (fields and accessors coexist)');

  // ---- compound assignment, update, destructuring ----
  CheckExecBool(
    '(function() { class C { #x = 10;' +
    ' go() { this.#x += 5; this.#x++; ++this.#x; this.#x *= 2;' +
    ' var t; [t] = [this.#x]; return t; } }' +
    ' return new C().go() === 34; })()',
    True, 'compound/update/destructuring on private field');
  CheckExecBool(
    '(function() { class C { #x = 10; go() { this.#x ||= 99;' +
    ' this.#x &&= 7; return this.#x; } }' +
    ' return new C().go() === 7; })()',
    True, 'logical assignment on private field');

  // ---- static private elements ----
  CheckExecNum(
    'class CS { static #s = 3; static #sm() { return CS.#s + 1; }' +
    ' static get() { return this.#sm(); } } CS.get()',
    4, 'static private field + method via this');
  CheckExecNum(
    'class CS2 { static #s = 0; static setS(v) { CS2.#s = v; }' +
    ' static getS() { return CS2.#s; } } CS2.setS(9); CS2.getS()',
    9, 'static private via class name');
  CheckExecBool(
    '(function() { class C { static #s = 1; static has(o) { return #s in o; } }' +
    ' return C.has(C) && !C.has({}) && !C.has(new C()); })()',
    True, 'static brand check targets the constructor');

  // ---- brand checks: in, cross-class, cross-evaluation ----
  CheckExecBool(
    '(function() { class C { #x = 1; has(o) { return #x in o; } }' +
    ' class D { #x = 2; }' +
    ' return new C().has(new C()) && !new C().has(new D()) &&' +
    ' !new C().has({}); })()',
    True, '#x in brand check (same-name other class fails)');
  CheckExecBool(
    '(function() { function make() { return class {' +
    '  #x = 5; get(o) { return o.#x; } }; }' +
    ' var A = make(); var B = make(); var a = new A(); var threw = false;' +
    ' try { new B().get(a); } catch (e) { threw = e instanceof TypeError; }' +
    ' return threw && new A().get(a) === 5; })()',
    True, 'fresh private identities per class evaluation');
  CheckExecBool(
    '(function() { class B { #x = ''base''; who() { return this.#x; } }' +
    ' class D extends B { #x = ''derived''; whoD() { return this.#x; } }' +
    ' var d = new D(); return d.who() === ''base'' && d.whoD() === ''derived''; })()',
    True, 'subclass private shadows base private (both branded)');
  CheckExecBool(
    '(function() { class C { #x = 1; get(o) { return o?.#x; } }' +
    ' var c = new C(); var threw = false;' +
    ' try { c.get({}); } catch (e) { threw = e instanceof TypeError; }' +
    ' return c.get(null) === undefined && c.get(undefined) === undefined &&' +
    ' c.get(c) === 1 && threw; })()',
    True, 'optional private access');
  CheckExecBool(
    '(function() { class C { #x = 1; has(o) { return #x in o; } }' +
    ' var c = new C(); var r1 = false; var r2 = false;' +
    ' try { c.has(1); } catch (e) { r1 = e instanceof TypeError; }' +
    ' try { c.has(null); } catch (e) { r2 = e instanceof TypeError; }' +
    ' return r1 && r2; })()',
    True, '#x in non-object throws TypeError');

  // ---- initialization order ----
  CheckExecBool(
    '(function() { var log = [];' +
    ' class B { #bp = (log.push(''bp''), 1);' +
    '   bf = (log.push(''bf''), this.#readB());' +
    '   #readB() { return 2; } }' +
    ' class D extends B {' +
    '   #dp = (log.push(''dp''), 3);' +
    '   df = (log.push(''df''), this.#dp);' +
    '   constructor() { super(); log.push(''ctor''); } }' +
    ' var d = new D();' +
    ' return log.join('','') === ''bp,bf,dp,df,ctor'' && d.df === 3; })()',
    True, 'base elements at super(), derived fields after, ctor body last');
  CheckExecBool(
    '(function() { class C { a = this.#later(); #later() { return 8; } }' +
    ' return new C().a === 8; })()',
    True, 'field initializer can call a later private method');
  CheckExecBool(
    '(function() { class C { a = this.#b; #b = 2; }' +
    ' var threw = false;' +
    ' try { new C(); } catch (e) { threw = e instanceof TypeError; }' +
    ' return threw; })()',
    True, 'earlier field initializer cannot read a later private field');
  CheckExecBool(
    '(function() { class C { #x = this.#x; }' +
    ' try { new C(); } catch (e) { return e instanceof TypeError; }' +
    ' return false; })()',
    True, 'private field is absent during its own initializer');
  CheckExecBool(
    '(function() { class C { static #x = (#x in this); static hit = this.#x;' +
    ' static obj = new C(); #i = this.#m(); #m() { return 6; }' +
    ' get() { return this.#i; } } return !C.hit && C.obj.get() === 6; })()',
    True, 'static initialization sees instance metadata but not its own field brand');
  CheckExecBool(
    '(function() { var v = 1; var C = class { static n = this.name;' +
    ' static #f = () => v; static { var v = 2; this.v = v; }' +
    ' static get() { return this.#f.name; } };' +
    ' return C.n === "C" && C.get() === "#f" && C.v === 2 && v === 1; })()',
    True, 'static blocks have their own var scope and initializers infer names');
  CheckExecBool(
    '(function() { var C = function() {}; var caught = 0;' +
    ' try { (class C extends C {}); } catch (e) { if (e instanceof ReferenceError) caught++; }' +
    ' try { (class C { [C]() {} }); } catch (e) { if (e instanceof ReferenceError) caught++; }' +
    ' return caught === 2; })()',
    True, 'class name is uninitialized in heritage and computed keys');
  CheckExecBool(
    '(function() { let x = 2; class B { get base() { return this.arg; }' +
    ' static n = 4; } class C extends B { arg = x; y = eval("super.base");' +
    ' static n = super.n + 1; constructor(x) { super(); } }' +
    ' return new C(9).y === 2 && C.n === 5; })()',
    True, 'field initializers use class scope and the appropriate super receiver');
  CheckExecBool(
    '(function() { var log = [];' +
    ' class C { x = (log.push(''x''), 1);' +
    '   static { log.push(''block1''); }' +
    '   static y = (log.push(''y''), 2);' +
    '   static { log.push(''block2''); } }' +
    ' return log.join('','') === ''block1,y,block2'' && C.y === 2; })()',
    True, 'static blocks and fields run in textual order');
  CheckExecBool(
    '(function() { class C { static x = this.m();' +
    '  static m() { return 6; } } return C.x === 6; })()',
    True, 'static field initializer sees later static methods');

  // ---- private access from closures, extracted methods, proxies ----
  CheckExecBool(
    '(function() { class C { #x = 4; make() { return () => this.#x; } }' +
    ' var f = new C().make(); return f() === 4; })()',
    True, 'arrow closure captures private environment');
  CheckExecBool(
    '(function() { class C { #x = 4; #m() { return this.#x; }' +
    ' grab() { return this.#m; } }' +
    ' var c = new C(); var m = c.grab();' +
    ' var okCall = m.call(c) === 4; var threw = false;' +
    ' try { m(); } catch (e) { threw = e instanceof TypeError; }' +
    ' return okCall && threw; })()',
    True, 'extracted private method keeps brand, loses this');
  CheckExecBool(
    '(function() { class C { #x = 4; get(o) { return o.#x; } }' +
    ' var c = new C(); var threw = false;' +
    ' try { c.get(new Proxy(c, {})); } catch (e) { threw = e instanceof TypeError; }' +
    ' return threw; })()',
    True, 'private access on a proxy brand-fails');
  CheckExecBool(
    '(function() { class C { #x = 4; get() { return this.#x; } }' +
    ' var o = Object.create(C.prototype); var threw = false;' +
    ' try { o.get(); } catch (e) { threw = e instanceof TypeError; }' +
    ' return threw; })()',
    True, 'unbranded prototype-chain object brand-fails');

  // ---- async / generator private methods ----
  CheckExecBool(
    '(function() { class C { *#g() { yield 1; yield 2; }' +
    ' make() { return this.#g(); } }' +
    ' var it = new C().make();' +
    ' return it.next().value === 1 && it.next().value === 2; })()',
    True, 'generator private method');
  CheckExecBool(
    '(function() { class C { async #m() { return 5; } go() { return this.#m(); } }' +
    ' return new C().go() instanceof Promise; })()',
    True, 'async private method returns a promise');

  // ---- element names that are keywords ----
  CheckExecBool(
    '(function() { class C { static() { return ''sm''; }' +
    ' async() { return ''am''; } get = 7; }' +
    ' var c = new C(); return c.static() === ''sm'' && c.async() === ''am'' &&' +
    ' c.get === 7; })()',
    True, 'methods/fields named static/async/get');
  CheckExecBool(
    '(function() { var o = { async m() { return 1; }, *g() { yield 2; } };' +
    ' return o.m() instanceof Promise && o.g().next().value === 2; })()',
    True, 'object-literal async/generator methods');

  // ---- parse-time validation ----
  CheckParseErr('class C { m() { return this.#y; } }', 'undeclared private');
  CheckParseErr('class C { #x = 1; #x = 2; }', 'duplicate private field');
  CheckParseErr('class C { #x() {} #x = 1; }', 'duplicate method/field');
  CheckParseErr('class C { #x; static #x; }', 'duplicate static/instance private name');
  CheckParseErr('class C { get #x() {} static set #x(v) {} }',
    'mismatched static/instance private accessor pair');
  CheckParseErr('class C { #x() {} get #x() { return 1; } }', 'method+accessor dup');
  CheckParseErr('class C { get #x() { return 1; } get #x() { return 2; } }',
    'duplicate getter');
  CheckParseErr('class C { #constructor() {} }', '#constructor method');
  CheckParseErr('class C { #constructor = 1; }', '#constructor field');
  CheckParseErr('class C { constructor() {} constructor() {} }',
    'duplicate constructor');
  CheckParseErr('class C { #x = 1; m() { return delete this.#x; } }',
    'delete private');
  CheckParseOk('class C { #x() {} m() { return delete this.#x(); } }',
    'deleting a private call result does not delete the method');
  CheckParseErr('class C { #x; m(o) { o?.#x = 1; } }',
    'optional private chain is not an assignment target');
  CheckParseErr('class C { x = arguments; }', 'arguments forbidden in a field initializer');
  CheckParseErr('class C { static { super(); } }', 'super call forbidden in a static block');
  CheckParseErr('outer: while (true) { class C { static { break outer; } } }',
    'static block cannot jump to an outer label');
  CheckParseOk('class C { static { local: while (true) { break local; } } }',
    'static block may jump to its own label');
  CheckParseErr('class B { m() { return 1; } }' +
    'class C extends B { m() { return super.#x; } }', 'super private');
  CheckParseErr('class C { #x = 1; m() { return #x; } }', 'bare private name');
  CheckParseErr('class C { #x = 1; m() { return foo(#x); } }',
    'private name as argument');
  CheckParseErr('class C { # x = 1; }', 'space after #');
  CheckParseErr('x = { #m() {} };', 'private method in object literal');
  CheckParseErr('class C { async constructor() {} }', 'async constructor');
  CheckParseErr('class C { async m(x = 1) { "use strict"; } }',
    'explicit use strict requires simple parameters, even in an already-strict method');
  CheckParseOk('class C { get #x() { return 1; } set #x(v) {} }',
    'getter/setter pair shares a private name');
  CheckParseOk('class C { #x = 1; m() { return this.#x; } }',
    'declared private reference');
  CheckExecBool(
    '(function() { class C { #x = 1; m() { return eval(''this.#x''); }' +
    ' bad() { return (0, eval)(''this.#x''); } } var c = new C();' +
    ' try { c.bad(); } catch (e) { return e instanceof SyntaxError && c.m() === 1; }' +
    ' return false; })()',
    True, 'only direct eval inherits the private environment');

  Env := nil;
  Realm.Free;
  CheckRunner;
  Writeln('GpJs65mTests PASS');
end.
