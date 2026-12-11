# Pascal style + modern Delphi contract

GeckoPas is **Pascal**, not C++ translated token-for-token.

## Language baseline

- Modern Embarcadero Delphi; **Win64 first**; `dcc64`. Win32 optional later. **No FPC requirement.**
- `$PascalStyle$` readable; 2-space indent; `begin/end`; `try/finally`; `try/except`; no `with`; no `goto`; no `label`.
- `strict private`, `strict protected`, `sealed`, `abstract`, `final`, `virtual`, `override`, `reintroduce`, `class`, `class var`, `class function`, `class procedure`, `class constructor`, `class destructor`, `class operator`, `class helper`, `record helper`, `type helper`. `class destructor` runs once at unit finalization, not on instance `Free`.
- Prefer `record` + managed record + `class operator` for values; `interface` for shared identity; `class` for owned objects; no refcounted `TObject` hacks.
- `inline;`, `inline var`, `for var`, inline `const`, `readonly`, `var`, `const`, `out`, `[ref]`, `reference`, `nativeint/nativeuint`, `UInt64`, `Int64`, `UInt32`, `Int32`, `Byte`, `Word`, `Smallint`, `Shortint`, `Cardinal`, `Single`, `Double`, `Currency`, `Boolean`, `TGUID`, `PChar`, `PWideChar`, `PAnsiChar`, `PUTF8Char`, `PByte`, `TBytes`.
- Verify exact compiler support in `tests/CompilerFeatures`. Never assume memory.

## Strings with defined encodings

- `string` = `UnicodeString` UTF-16 for DOM/CSS/JS/UI.
- `UTF8String` for UTF-8 boundaries (HTML input, URLs, JSON, IPC, storage).
- `RawByteString` + `TBytes` for uninterpreted bytes before sniffing.
- `AnsiString(CodePage)`, `type CP1252String = type AnsiString(1252);`, `ShortString`, `WideString`, `UCS4String` only with explicit conversion; **no silent `AnsiString(string)`**.
- `TEncoding`, `TEncoding.UTF8/UTF16LE/UTF16BE`, `Convert`, `GetByteCount`, `GetBytes`, `GetString`.
- `Gp.Utf8`, `Gp.Utf16`, `Gp.TextEncoding`, `Gp.Unicode`, `TGpTextEncoding`, `TGpStringSpan`, `TGpUtf8Span`, `TGpUtf16Span`.
- Explicit `Decode`, `Encode`, `TryDecode`, replacement policy, BOM, invalid-input policy. `Content-Type`, `<meta charset>`, URL encoding separate from string casts.
- `TStringHelper`, own `Gp.Types` helpers; `TArray` for arrays; `System.Generics.Collections.TArray` static helpers verified; `TArrayHelper` not available. Culture-invariant. No `Pos`/`Copy` byte confusion. No locale-dependent lowercasing for CSS/URLs; use explicit ASCII/Unicode modes.
- `{$HIGHCHARUNICODE}` / `{$ZEROBASEDSTRINGS}` policy verified; **avoid** `PChar` arithmetic unless documented.

## Strings examples

```pascal
var
  Utf8: UTF8String;
  Utf16: UnicodeString;
  Raw: RawByteString;
  Bytes: TBytes;
begin
  Utf8 := '...'; // UTF-8 source/boundary
  Utf16 := TGpTextEncoding.Utf8.Decode(Utf8);
  Raw := TGpTextEncoding.Utf16Le.Encode(Utf16);
  Bytes := TEncoding.UTF8.GetBytes(Utf16);
end;
```

## Operator overloading

Use `class operator` on records. `TGpLength`, `TGpSize`, `TGpPoint`, `TGpPointF`, `TGpRect`, `TGpRectF`, `TGpInsets`, `TGpMatrix`, `TGpColor`, `TGpRgba`, `TGpVector2`, `TGpVector3`, `TGpUrl`, `TGpCssValue`, `TGpJsValue`, `TGpResult`, `TGpSpan`.

Operators: `Implicit`, `Explicit`, `Equal`, `NotEqual`, `Less`, `LessThanOrEqual`, `Greater`, `GreaterThanOrEqual`, `Add`, `Subtract`, `Multiply`, `Divide`, `IntDivide`, `Modulus`, `Negative`, `Positive`, `In`, `Inc`, `Dec`, `BitAnd`, `BitOr`, `BitXor`, `BitNot`, `LeftShift`, `RightShift`, `Round`, `Trunc`.

Rules: value semantics; total; no side effects; no DOM mutation; no I/O; no throwing; `=` means value equality; document `NaN/Inf`; `TryParse`; `Clamp`; `Normalize`; no hiding `Free`. Keep hot code measurable.

## Managed records

Use `record` with managed fields. **Win64 Delphi 37 verified:** `class operator Initialize`, `Finalize`, `Assign`; `ManagedCopy := Managed;` works. `class operator Copy` is invalid on this compiler; do not require it. No `Move`, no `FillChar`, no raw `GetMem`, no `@` on managed records. Test copy, assignment, `TArray` growth, `for-in`, exceptions, default. No `Absolute`, no `Packed` managed records. Keep managed records out of `packed arrays`, no `SetLength` surprises.

## Weak references

`[weak]`, `[unsafe]`, `TGpWeak`, `TGpSubscription`, `TGpOwned`, `TGpShared`. Core compiler has `[weak]`; no `System.WeakReference` unit / `TWeakReference` requirement. Weak for parent/child, DOM `ownerDocument`, listeners, observers, timers, async continuations, JS↔Pascal. Strong owner + weak child. `TryGet`. No call on dead weak. No `[unsafe]` unless proof. No `FreeOnTerminate`. `TInterfacedObject` + `IInterface`, no resurrection. `[weak]`+`[unsafe]` not combined.

## `for-in`

`for var X in C do`. Implement `GetEnumerator`, `TEnumerator`, `TEnumerator<T>`, `TEnumerable`, `TEnumerable<T>`, `TGpEnumerator<T>`. `TGpNodeList`, `TGpHTMLCollection`, `TGpNamedNodeMap`, `TGpAttrList`, `TGpClassList`, `TGpTokenList`, `TGpCssRuleList`, `TGpStyleSheetList`, `TGpStylePropertyList`, `TGpSelectorList`, `TGpChildNodes`, `TGpDisplayList`, `TGpRenderTree`, `TGpSubscriptionList`, `TGpHtmlTokenList`. Specify mutation: throw / snapshot / live DOM.

## Generics

`TGpList<T>`, `TGpStack<T>`, `TGpQueue<T>`, `TGpDeque<T>`, `TGpRing<T>`, `TGpHashMap<K,V>`, `TGpDictionary<K,V>`, `TGpOrderedMap`, `TGpSet<T>`, `TGpTree<T>`, `TGpArena<T>`, `TGpPool<T>`, `TGpResult<T,E>`, `TGpOption<T>`, `TGpSpan<T>`, `TGpReadOnlySpan<T>`, `TGpObservable<T>`, `TGpSignal`, `TGpPromise<T>`, `TGpAsync<T>`, `TGpTask<T>`, `TGpComparer<T>`, `IComparer`, `IEqualityComparer`, `TComparer`, `TEqualityComparer`. Constraints: `T`, `class`, `constructor`, `record`, `interface`, `string`, `not null`. Verify. Prefer `TArray`, `TDictionary`, `TObjectDictionary`, `TThreadedQueue`, `TMonitor`, `TInterlocked`, `System.Threading` internally where proven; **wrap**.

## Anonymous methods

`reference to procedure`, `reference to function`, `TProc`, `TFunc`, `TFunc<...>`, `TGpCallback`, `reference to function(...): TGpResult`. Events, sorting, visitor, async continuation, JS native, invalidation. `Self` capture risk; `[weak]`; no throwing across threads; cancellation; `TThread.Queue`, `TThread.Synchronize`, `CheckSynchronize`, `TTask`, `TThreadPool`. Core not auto-VCL. `for-in` + inline var + anonymous method tested. `TGpSubscription` auto-unsubscribe.

## Record helpers for intrinsic types

`TStringHelper`, `Gp.Types`, verified `TArray` where available: `Integer`, `Cardinal`, `Int64`, `UInt64`, `NativeInt`, `NativeUInt`, `Byte`, `Word`, `ShortInt`, `Smallint`, `Single`, `Double`, `Extended`, `Currency`, `Boolean`, `ByteBool`, `WordBool`, `LongBool`, `Pointer`, `PChar`, `PWideChar`, `PAnsiChar`, `PUTF8Char`, `TGUID`, `TDateTime`, `Variant`, `TBytes`, `string`, `UTF8String`, `UnicodeString`, `RawByteString`. `IsEmpty`, `Split`, `Trim`, `Contains`, `StartsWith`, `EndsWith`, `Replace`, `ToInteger`, `TryToInteger`, `ToLower`, `ToUpper`, `IndexOf`, `Substring`, `Pad*`, `Join`, `ToHex`. Pure; encoding-safe; no conflicting built-ins; scoped names; test `TStringHelper` interactions. Own `TGp*Helper` record helpers must not shadow SysUtils helpers; string extras are `GpStringIsEmptyOrWhitespace`, `GpStringOrDefault`.

## Inline variables

`for var`, `begin var`, inline `const`, `var X: T :=`, `for var I := 0 to N-1`, scoped; no hidden globals. `{$INLINE ON/AUTO/OFF}` policy; `inline;` hint; profile. No FPC-only syntax. `$MODESWITCH` not required.

## Multiline strings

Delphi multiline string literals. **Win64 Delphi 37 verified `'''`; `"""` was rejected.** `'''` + newline + `...` + `'''` for HTML/CSS/JS fixtures, WebIDL snapshots, UA stylesheet, golden tests, error samples. No hidden Unicode; `TrimLeadingWhitespace` policy; external golden files preferred. No string concat spaghetti. No claiming `multiline strings` support before compiler test.

## Memory + threads

No `with`, no `goto`, no `FreeOnTerminate`, no `DisposeOf` on non-ARC paths without reason, no `nil` deref, no `@` on managed, no `Pointer(managed)`, no `VarClear` on Pascal managed, no raw `GetMem` in core, no `TObject.Free` + use. `try/finally`. `TAutoFree`, `TGuard`, `TGpOwned`, `TGpShared`. `TThread`, `TTask`, `TMonitor`, `TInterlocked`, `TCriticalSection`, `TSpinLock`, `TLightweightEvent`, `TEvent`, `TSemaphore`, `System.SyncObjs`, `System.Threading`. `TThread.Queue(AThread, AThreadProcedure)` + global `CheckSynchronize`, not `TThread.CheckSynchronize`. UI thread marshaling. **DOM main-thread.** No shared mutable DOM off-thread. No `TThread.Synchronize` in `Finalize`, `class destructor`, `Destroy`, `Finalization`. No async raising.

## Async

`TGpResult`, `TGpOption`, `TGpPromise`, `TGpAsync`, `TGpTask`, `TGpCancellation`, `TGpAsyncAwait` later; no exceptions across async/UI boundary; event queues; ordered delivery; `[weak]`; `TThread.Queue`. `System.Threading` `TTask`, `TThreadPool`, `IFuture`. No JS `Promise` first; Pascal async first, then `Gp.Js.Promise`.

## RTTI + attributes

`TCustomAttribute`, `System.Rtti`, `TValue`, `TypInfo`, `TRttiContext`, `TRttiType`, `TRttiMethod`, `TRttiProperty`, `TValue`, `Variant`, `GetTypeName`. `TGpJSExposed`, `TGpJSName`, `TGpJSGetter`, `TGpJSSetter`, `TGpEventHandler`, `TGpDomName`, `TGpWebIdl`. Optional generated binding, not XPCOM. `TValue` boundary only.

## Naming

- Units: `Gp.Base`, `Gp.Utf8`, `Gp.Types`, `Gp.Collections`, `Gp.Url`, `Gp.Net`, `Gp.Html`, `Gp.Dom`, `Gp.Css`, `Gp.Style`, `Gp.Layout`, `Gp.Text`, `Gp.Paint`, `Gp.Render`, `Gp.Js`, `Gp.Web`, `Gp.Ui`.
- Types: `TGp*`. Interfaces: `IGp*` (not `nsI*`). Records: `TGp*`. Events: `TGp*Event`. Results: `TGpResult`. No `ns`/`moz`/`JS` prefixes.
- `TGeckoPasBrowser`, not `TGeckoBrowser` wrapper around Gecko.

## No C++ remnants

No `nsCOMPtr`, `nsRefPtr`, `nsAutoString`, `nsCString`, `AString`, `UTF8String` C++ XPCOM semantics, `PR_TRUE/PR_FALSE`, `NS_OK`, `NS_ERROR_*`, `NS_IMETHODIMP`, `NS_DECL_*`, `NS_IMPL_*`, `CDATASection` C++ only, `nostdcall`, `binaryname`, `notxpcom`, `jsval`, `JS::`. Pascal `NS_OK` not needed; `TGpStatus` optional names only. No C++ shim.

## Comments

Minimal. Comment non-obvious invariants, ownership, threading, encoding, algorithm source, license. No commented-out code. Don’t remove unrelated comments. 

## Source encoding + line endings

UTF-8 no BOM preferred for new files; Delphi handles. CRLF for `.pas/.dpr/.dpk/.dproj/.inc/.dfm/.fmx`. `.gitattributes`. Don't mix.
