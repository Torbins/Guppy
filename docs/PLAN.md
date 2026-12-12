# GeckoPas plan — small executable steps

This plan supersedes any earlier Gecko-embedding plan. **GeckoPas is Delphi-native.** Firefox Gecko is source reference only. See `SCOPE.md`, `ARCHITECTURE.md`, `BORROWING.md`, `STYLE.md`, `DELPHI-FEATURES.md`. **MPL-2.0.** Detailed per-module state: `docs/PROGRESS.md`.

## Rules for every step

- **Small:** one artifact + one test.
- **Verify before next:** don't claim done without output from a **clean, out-of-tree build** (`tools/run-tests.ps1`, step R2). A pass against stale in-tree `.dcu` does not count.
- **No Gecko runtime:** no `xul.dll`, `XPCOM`, `SpiderMonkey`, C++ shim, `firefox/` linkage. Optional LLVM 24 JIT uses source-built `LLVM-C`, not Gecko and not a C++ shim.
- **No edits to `firefox/`.**
- **Modern Delphi Win64:** `docs/STYLE.md`; feature probes first.
- **License:** **MPL-2.0** (`LICENSE`, `NOTICE`, `LICENSES.md`, ADR-0003); preserve notices; record attribution in `NOTICE` when data/tables/tests are imported.
- **Honesty:** unsupported = not supported. A step is ✅ only when every item listed in it exists and is tested; otherwise it stays 🟡 with its gaps listed.

**Status legend:** ✅ done · 🟡 partial (gaps listed as `NN.x` sub-steps) · ⬜ not started.

---

## Audit 2026-12-02

Every step 1–63 was checked against tracked source (`git ls-files`), declared types, and tests. All 50 test programs and the 3 packages were rebuilt **out-of-tree from a clean state** with dcc64 37.0 Win64 and run.

- **Packages:** `GeckoPas`, `GeckoPas.Vcl`, `GeckoPas.Fmx` build clean.
- **Tests:** 35/50 build and pass as committed. **15/50 do not build from a clean checkout** (`F2613 Unit 'Gp.Events' / 'Gp.Utf8' / 'Gp.PngImage' not found`): `GpDomTests`, `GpDomMutationTests`, `GpCssTests`, `GpCssAtRuleTests`, `GpCssCascadeTests`, `GpStyleTests`, `GpLayoutTests`, `GpRenderTests`, `GpRendererSoftTests`, `GpBitmapTests`, `GpRenderTargetTests`, `GpRendererVclTests`, `GpRendererFmxTests`, `GpRendererDirect2DTests`, `GpPngImageFmxTests`. Their `uses` clauses omit transitive units; earlier "PASS" relied on stale `.dcu` files in `src/`. With all `src/*` dirs on `-U` all 15 pass. → fixed by R1.
- **No leak checking** in any test (`ReportMemoryLeaksOnShutdown` absent). → fixed by R3 (found 4 leaks).
- **No data-driven conformance tests** (html5lib, WHATWG URL, CSS syntax); all tests are hand-written checks. → R8.
- **Two selector engines:** `Gp.Dom` `QuerySelector`/`Matches` use their own small subset (no `+`, `~`, `:nth-*`, `:not`, `:is`, `:has`), while `Gp.Css` has the full staged engine. → fixed by R5.
- **Skipped steps:** Phase 1 steps 12–13 (ownership/signals/async) and Phase 2 steps 17–20 (MIME, streams, net, loader) were never started although later phases were. `First 10 commits` item 8 (`[weak]`/`TGpSubscription`/`TGpSignal`) is not done.
- **`CSS.supports` over-reports:** `TGpCss.IsSupportedProperty` uses a fixed 164-name list, not what `Gp.Style`/`Gp.Layout` implement — violates step 34's "reports actual implemented support". → 34.a.
- **Paint gap:** `Gp.Render` emits `gpRenderBorder`, but no renderer consumes it; there is no text at all (`Gp.Text` empty), so no page text can render. → 38, 39.a.
- **JS GC risk:** `TGpJsObject = class(TInterfacedObject)` with refcounted values; object cycles will leak. No GC design yet. → 44.c.

---

## Phase R — repair (do first; small, unblock honest verification)

R1. ✅ **Self-contained test programs.** Explicit transitive `Gp.*` units in every `.dpr` (relative paths; the absolute path in `GpCssTests.dpr` removed).
    **Verified:** 50/50 build out-of-tree with no `-U` path.
R2. ✅ **`tools/run-tests.ps1`.** Clean out-of-tree build (temp `-E`/`-NU`) of the 3 packages + every `tests/**/*.dpr`; runs each test with timeout; fails on build error, non-zero exit, `FAIL` line, or leak report; runs R4 checks; exit code 0/1.
    **Verified:** 56/56 green; injected `Halt(3)` → FAIL, injected leak → LEAK, runner exit 1.
R3. ✅ **Leak checking.** `ReportMemoryLeaksOnShutdown := True` in all 50 tests (probe: console exes print the report to stdout, no dialog, exit code unchanged → runner parses it). FastMM5 not probed.
    **Verified:** 4 leaking tests found and fixed — 3 test-side (detached DOM nodes / reassigned sheets not freed) and 1 engine-side (`TGpLayout.UAStyleSheet`/`WithUA` returned a fresh unowned sheet per call → now one shared, lazily created, unit-owned instance).
R4. ✅ **Policy checkers.** `tools/check-style.ps1` (`with`, `goto`, `FreeOnTerminate` everywhere; `GetMem`/`ReallocMem`/`AllocMem`/`FillChar` in `src/`; MPL header), `tools/check-no-gecko.ps1` (no native files tracked; Gecko identifiers in code; Gecko DLL names in string literals; `-BinDir`: PE import + delay-import tables of built binaries). Shared `tools/GpScan.psm1` blanks comments/strings first, so prose like "no SpiderMonkey" is not flagged. No `dumpbin` dependency. Closes step 15; covers the scan part of 62.
    **Verified:** seeded file with `with`/`goto`/`GetMem`/`FillChar`/no header/`nsIChannel`/`external 'xul.dll'` → all 7 caught; repo clean.
R5. ✅ **One selector engine.** `Gp.Dom` `QuerySelector`/`QuerySelectorAll`/`Matches` + new `Closest` (25.a) delegate to `Gp.Css` selectors via an implementation-level `uses Gp.Css`; the `Gp.Dom` subset matcher is deleted. Element `QuerySelector*` search descendants only; `TGpDom.QuerySelector*(Root)` include `Root`; invalid selector → no match; selector parsed once per call.
    **Deviation:** no separate `Gp.Selectors` unit yet — the selector parser runs on the `Gp.Css` tokenizer, so a split means also extracting `Gp.Css.Tokenizer`. Do that when a consumer needs selectors without the cascade (R5.a).
    **Verified:** existing DOM/CSS tests unchanged + new `GpDomTests` cases (`li:nth-child(2n) + li`, `~`, `:not`, `:has`, `closest('.a:not(.b)')`, invalid selectors, descendants-only).
    - R5.a ⬜ Extract `Gp.Css.Tokenizer` + `Gp.Selectors` units (optional; architecture only).
R6. ✅ **Honest `PROGRESS.md`.** "Verified" now records the runner run; history of the pre-R state kept.
R7. ✅ **`.dproj` decision (default, reversible):** build of record is `packages/*.dpk` + `dcc64` via `tools/run-tests.ps1`; `.dproj` files are IDE-generated with machine-local paths and are not committed. Recorded in `packages/README.md`; step 4 amended.
R8. ✅ **Conformance data harness** (`tests/WebPlatform`, see its `README.md`): `Gp.Conformance` (results, expectations = list of passing keys, `--update`/`--verbose`/`--report=JSON`, exit 1 only on regressions) + `Gp.Conformance.Html5lib` (`.dat` reader, `Gp.Dom` → html5lib dump). Data imported unmodified from `firefox/` @ `46b47ff` with provenance/licenses (`data/README.md`, `NOTICE`, `LICENSES.md`), stored `-text` (some `.dat` cases contain literal CR). Runner now also picks up untracked test programs and shows conformance counts.
    **Verified:** `GpConformanceHarnessTests` (reader, dump, compare, save/load, escape); injected expectation for a failing case → `REGRESSION` + exit 1; full runner 59/59. Baselines: URL 322/904, html5lib tree 39/1973 (81 skipped).

---

## Phase 0 — skeleton + compiler reality

1. ✅ **Repo skeleton.**
2. ✅ **Pin toolchain.** dcc64 37.0 Win64 in `DELPHI-FEATURES.md`.
3. ✅ **Compiler probes.** Present: inline vars, `for var`, `for-in`, multiline `'''`, managed records, `[weak]` interface field, class constructor/destructor, anonymous methods, `TThread.Queue`, `TTask`, RTTI/`TCustomAttribute`/`TValue`, `AnsiString(CodePage)`.
   - 3.a ✅ `[unsafe]` interface field suppresses `AddRef`/`Release` and does not retain; `[weak]` breaks an interface cycle, does not retain, and auto-clears on target release; raw object cycles can form and are torn down explicitly. `[weak]` object references are accepted but simple `Free` does not clear them; no production `[unsafe]`. Verified `CompilerFeatures`.
   - 3.b ✅ `class operator` probe on real `TGpLength`; `Add`, `Subtract`, scalar `Multiply`, scalar `Divide`, `Negative`, `Equal`, `NotEqual`, unit checks, `IsZero`, `IsAuto`, `IsAbsolute`, `IsRelative`. Verified `GpLengthTests`. (`CompilerFeatures` itself stays on `Gp.Base`; `Gp.Types` + `SysUtils.TStringHelper` interaction verified in `GpTypesHelpersTests`, conflict resolution in 11.a.)
   - 3.c ✅ Exception-boundary probe: anonymous method raising inside `TThread.Queue` / `TTask` → `TGpTry.Capture<T>` returns `TGpResult<T,TGpError>`; no exception escapes. Verified `CompilerFeatures`; `TGpTask` exception mapping verified `GpTaskTests`.
   - 3.d ✅ `PUREPASCAL` **unsupported**: `{$PUREPASCAL}` is rejected; no built-in `PUREPASCAL`; `{$DEFINE PUREPASCAL}` only defines a conditional. `readonly` fields **unsupported**: `readonly FX` is rejected on records/classes; `[readonly]` is only an unknown custom attribute; readonly properties remain the supported form. Verified dcc64 37.0; unsupported syntax kept out of engine.
4. ✅ **Project skeleton.** `GeckoPas.dpk` + `GeckoPas.Vcl.dpk` + `GeckoPas.Fmx.dpk` build. `.dproj` not committed by decision (R7).
5. ✅ **Style + scope lock.** Enforced by `tools/check-style.ps1` (R4).
6. ✅ **License policy.**

---

## Phase 1 — `Gp.Base` + modern Pascal core

7. ✅ `TGpResult<T,E>`, `TGpOption<T>`, `TGpStatus`, `TGpError` done. Construction + reuse, `ValueOr`, custom error types, `Ok`/`Err`, `Some`/`None`, `IsOk`/`IsError`, `IsSome`/`IsNone`, `GpOk`, `GpFailed`, `GpStatusOk`, `GpStatusError`, `GpStatusNotImplemented`, `GpStatusInvalidArgument`, `TGpError.Create`. Verified `GpBaseTests`.
   - 7.a ✅ `Gp.Try*`: `TGpTry.Capture<T>(func): TGpResult<T,TGpError>` capturing exceptions at boundaries (Delphi has no global generic functions → static method on `TGpTry`, not a free `GpTry<T>`); used by async (13) and JS native callbacks (47). Verified `GpTryTests`.
8. ✅ `TGpUtf8`, `TGpUtf16`, `TGpTextEncoding` (UTF-8, UTF-16LE/BE, ASCII, Windows-1252, ISO-8859-1, BOM detect, `FromName`). `TGpTextEncoding.FromNameWhatwg`, `TGpTextDecodeMode`, `TGpTextDecoder`.
   - 8.a ✅ `TGpUnicode` (`Gp.Unicode`, RTL `System.Character.TCharHelper` for Char; `TCharacter` string+index for astral; not deprecated-only): UTF-16 **code-point iteration** (surrogate-pair aware; `CodePointCount`/`CodePoints`→UCS-4 + `for-in`; `SurrogatePairToCodePoint`/`CodePointToString`); **general category** (`Category`,`CategoryOfCodePoint`,`IsLetter`,`IsDigit`,`IsLetterOrDigit`,`IsCombiningMark`,`TGpUnicodeCategory=TUnicodeCategory`); **whitespace**; **ID_Start/ID_Continue** (`IsIDStart`=L*+Nl; `IsIDContinue`=+Nd+marks+`Pc`; `…CodePoint`); **case folding** (`ToUpper`/`ToLower`/`SimpleCaseFold`/`…Text`/`FoldCase`). Needed by JS lexer 43 + CSS idents. **Found dcc64 `TUnicodeCategory` ordinals ≠ Unicode; `ucCombiningMark`=Mc; combining=`ucNonSpacingMark`+`ucCombiningMark`+`ucEnclosingMark`.** Verified `GpUnicodeTests`.
   - 8.b ✅ WHATWG Encoding label table **228 labels → all 42 encodings** (`CGpWhatwgEncodingLabels`, `FromNameWhatwg`); canonical `TGpEncodingKind`s. **All legacy single-byte encodings:** IBM866; ISO-8859-2/3/4/5/6/7/8/8-I/10/13/14/15/16; KOI8-R/U; macintosh; windows-874; windows-1250/1251/1252/1253/1254/1255/1256/1257/1258; x-mac-cyrillic; `x-user-defined`; plus ASCII, ISO-8859-1, Windows-1252. Delphi RTL `TEncoding.GetEncoding` + `TMBCSEncoding` conversions used where supported; pure-Pascal `x-user-defined`; generated ISO-8859-10/14/16 high tables + reverse encoding; explicit CP1252 undefined rejection; `gpDecodeStrict` rejects invalid sequences/bytes; `gpDecodeReplacement` emits U+FFFD; `TGpTextEncoding.TryDecode(...,AMode)`. Legacy multi-byte kinds are recognized but conversion remains unsupported. Generated tables + provenance: `docs/LICENSE-WHATWG.txt`, `NOTICE`. Verified `GpTextDecoderTests`, `GpTextEncodingTests`, generated-table check.
   - 8.c ✅ Incremental decoder (`TGpTextDecoder` with state across chunks; `Feed`/`Finish`/`Reset`; `HasError`; split UTF-8 sequences + UTF-8 BOM; split UTF-16LE/BE code units + surrogate pairs + BOM; incomplete/unpaired tails; single-byte chunks; strict vs replacement; leading BOM removal; BOM dispatch in one-shot). Needed by 18 and incremental HTML (50). Verified `GpTextDecoderTests`.
9. ✅ `TGpSpan<T>`, `TGpReadOnlySpan<T>`, `TGpBytes`, `TGpUtf8Span`, `TGpUtf16Span`/`TGpStringSpan`. Non-owning, pointer-backed, bounds-checked, slice with relative (overflow-safe) range checks; `TGpSpan<T>` rewritten from array-backed `TArray<T>` reference to pointer-based so it no longer pins a whole backing array; `Equals`/`EqualsText` on text spans. Verified `GpSpanTests`. `TGpStringSpan.EqualsText` replaces `Copy`+`SameText` in `Gp.Html.Tokenizer.StartsWith`; all 43 test programs that compile `Gp.Html.Tokenizer` explicitly add `Gp.Collections` (R1 transitive-uses rule). Verified full runner 87/87.
10. ✅ `TGpList`, `TGpHashMap`, `TGpSet`, `TGpStack`, `TGpQueue`, `TGpEnumerator`.
    - 10.a ✅ `TGpOrderedMap` (insertion order; needed by JS property order + CSS declarations). `Add`/`AddOrSetValue`/`Remove`/`Clear`/`TryGetValue`/`Keys`/`Values` + insertion-order `KeyOrder`/`ValueOrder` + `Items[Key]`; update-in-place keeps order, remove drops, re-add appends. Verified `GpOrderedMapTests`.
    - 10.b ✅ `TGpDeque`, `TGpRing`. `TGpDeque<T>`: wrapped-array double-ended queue with O(1) Push/Pop at both ends, `Items` logical indexing, for-in, `ToArray`, `Clear`; elements handed out by value, refs released on pop/clear/destroy so managed types are not leaked. `TGpRing<T>`: fixed-capacity circular buffer that overwrites the oldest when full. Verified `GpCollectionsTests`.
    - 10.c ✅ `TGpArena` + `TGpPool` + `TGpAlloc`. `TGpAlloc.Block` is the single allowed core raw-memory primitive (no other `src/` unit may call `GetMem`/`FreeMem`/`ReallocMem`, enforced by `tools/check-style.ps1`). `TGpArena` is a bump-pointer region allocator handing out zero-initialized blocks released together on `Clear`/`Destroy`; `TGpPool<T: class, constructor>` pools class instances (nodes/boxes) via `Acquire`/`Release`. Verified `GpCollectionsTests`.
    - 10.d ✅ `TGpTree` — abstract tree-node base class in `Gp.Collections`.
      Base owns insertion-ordered children recursively; `FParent` is non-owning.
      Attached children transfer ownership between parents without being freed;
      `BaseRemoveChild*` detaches without freeing; `BaseClear`/`Destroy` free children
      still attached. Base child insertion/removal + navigation (`BaseChild*`,
      `BaseParent`, `BaseRoot`, `BaseDepth`, `BaseSiblingIndex`, `BaseHasChildren`,
      `BaseIsLeaf`, `BaseIsAncestorOf`, `BaseIsDescendantOf`, `BaseForEachChild`,
      `BaseFind`) use `TGpTree`; navigation is `strict protected`, with concrete
      subclasses exposing chosen public typed wrappers. `TGpEventTarget` (and thus
      `TGpNode`), `TGpStyledTree`, and `TGpBox` inherit `TGpTree`.
      `TGpStyledTree` + `TGpBox` are classes, not recursive records; `TGpNode`
      reuses base child storage/lifetime. (The former `TGpHtmlNode` tree type
      was removed by 23.g in favor of building `Gp.Dom` directly.)
      `TGpEventTarget` leaves base children unused. Typed `Find` uses a
      `TPredicate<TGpTree>` adapter wrapping a derived-type predicate.
      Verified `tools/run-tests.ps1`: full repository run 249/249 incl. packages,
      checks, DOM/HTML, layout/render, renderers, and SafeMM modes; `GpCollectionsTests`
      3/3 after adding typed `Find`; DOM mutation tests 6/6 after destruction check.
    - 10.e ✅ Leak tests for every container (deque, ring, arena, pool added to `GpCollectionsTests`; `ReportMemoryLeaksOnShutdown` enforced by R3). Verified leak-free by `tools/run-tests.ps1`.
11. ✅ `TGpIntegerHelper`, `TGpDoubleHelper`, `TGpBooleanHelper`, `TGpPointerHelper`, `TGpGuidHelper`, `TGpTBytesHelper`, `GpStringIsEmptyOrWhitespace`, `GpStringOrDefault`.
    - 11.a ✅ **Conflict check:** original `TGpStringHelper = record helper for string` hid SysUtils `TStringHelper` in any unit that uses `Gp.Types` (only one helper per type is active); conflicting own string helpers renamed to free functions `GpStringIsEmptyOrWhitespace` / `GpStringOrDefault`. Verified in a unit using `System.SysUtils` + `Gp.Types`: `S.ToUpper`, `S.ToLower`, `S.Split`, `S.Contains`, `S.StartsWith`, `S.EndsWith`, `S.Replace`, `S.Trim`, `S.IndexOf`, `S.Substring`, `string.Join`. Verified `GpTypesHelpersTests`, `GpCollectionsTests`.
    - 11.b ✅ `TArrayHelper` **not declared** on dcc64 37.0 (`{$IF Declared(TArrayHelper)}`). `System.Generics.Collections.TArray` verified `Contains`, `IndexOf`, `LastIndexOf`, `Concat`, `Copy`, `Sort`, `BinarySearch`, plus `TArray<T>.Create`; no `TGpArray` needed. Verified `GpTypesHelpersTests`.
12. ✅ **Ownership.** `TGpOwned<T>`, `TGpShared<T>`, `TGpWeak<T>`, `TGpSubscription`, `TGpSignal<T>`.
    - 12.a ✅ `TGpOwned`/`TGpShared` managed records + test. `TGpOwned<T>` move-on-`A := B` (`class operator Assign`); dcc64 does not call `Assign` for record-valued function results, so owned-take is `A.Take(F)`/`A.Reset(F)`, not `A := TGpOwned.Take(F)`. `TGpShared<T>` reference-counted cell. `Initialize`/`Finalize`/`Assign` verified on dcc64 37.0. Verified `GpOwnershipTests`.
    - 12.b ✅ `TGpWeak<T>` over `[weak]` interface (probe 3.a first). `TGpWeak<T: IInterface>` managed record, `[weak]` target, no refcount effect, auto-clears on target death; `Reset`/`TryGet`/`Get`/`IsEmpty`; no owned resource → no `class operator Assign`. `[weak]` verified on dcc64 37.0 (interface + managed-record field; strong cycles leak). Verified `GpWeakTests`.
    - 12.c ✅ `TGpSignal<T>` + `TGpSubscription` (auto-unsubscribe on scope exit); cycle test; no `FreeOnTerminate`. `TGpSubscription` managed record, `[weak]` back-ref to `TGpSignalBase`, `Finalize`→unsubscribe; listeners non-owning `reference to procedure`; `Subscribe(listener, out sub)` uses out-param (a returned managed record would be `Finalize`d→unsubscribed); `Emit` snapshots + safe unsubscribe-during-emit; cycle test. `Unsubscribe(subscription)` only removes a listener when `subscription` belongs to that signal; `IsActive` reflects listener registration; copied-subscription and wrong-signal tests. Verified `GpSignalTests`.
13. ✅ **Async.**
    - 13.a ✅ `TGpCancellation` (token + source combined; shared; one-way `Cancel`, `IsCancelled`; atomic `TInterlocked` state). Verified `GpCancellationTests`, incl. cancel + observe from background thread.
    - 13.b ✅ `TGpTask`/`TGpPromise<T>` resolving to `TGpResult`; no exception crosses thread; continuation on UI thread via `TThread.Queue`. New `Gp.Task`; `TGpPromise<T>` (`Resolved`/`Rejected`/`Complete`/`Resolve`/`Reject`/`&Then`/`IsResolved`/`IsRejected`/`Result`/`TryGetResult`, `TCriticalSection`, snapshot, first-completion-wins, continuation exception swallowed); `TGpTask.Run<T>(TGpTryFunc<T>)` on `TThread.CreateAnonymousThread`, worker exception→`TGpError`, `CheckSynchronize` pump verified; `TThread.Queue` confirmed on main. Verified `GpTaskTests`.
    - 13.c ✅ `TGpEventLoop`: task queue + microtask queue + timers, single-threaded, deterministic test pump. **Required by 27 (microtask MutationObserver), 45, 50.** New `Gp.EventLoop`; `TList<TTask>` FIFO macrotask + microtask (dcc64 `TQueue<reference-to-procedure>` mismatch); `PostTask`/`QueueMicrotask`; `SetTimeout(cb,ms) returns id`; `ClearTimeout(id)`; deterministic virtual clock `NowMs`+`AdvanceTimeMs`; `RunUntilIdle`/`RunDueTimers`; `RunDueTimers` runs only due timers, not pending FIFO macrotasks; microtask drains after current + before next macrotask + after timer; timers ordered (due,insertion); no exception crosses callback. `TList` not `TQueue`. Verified `GpEventLoopTests`.
    - 13.d ✅ Shutdown test: pending tasks cancelled, no `Synchronize` in destructors. `GpShutdownTests`. `TGpEventLoop.Destroy` clears pending macrotasks/microtasks/timers without invoking them. `TGpPromise.Destroy` cancels pending listeners + already queued dispatch via shared cancellation. `TGpTask.Run` checks cancellation before starting work, before queued completion, and inside `TGpPromise.Complete`; shutdown prevents listener dispatch + completion after `Free`. No `CheckSynchronize`/`Synchronize` in async destructors; source scan + SafeMM shutdown tests. Verified `GpShutdownTests`.
14. ✅ `TGpSize`, `TGpPoint`, `TGpRect`, `TGpRgba` exist (integer).
    - 14.a ✅ `TGpRectF`, `TGpPointF`, `TGpInsets` (Double) in `Gp.Types` — `Gp.Layout.TGpLayoutRect` replaced (`TGpLayoutRect = TGpRectF` alias; `Gp.Layout` now `uses Gp.Types`; R1 added `Gp.Types` to `GpLayoutTests`/`GpRenderTests`). `TGpRectF` Create/Right/Bottom/IsEmpty/Contains/ContainsPoint/Offset/Inflate/`=`; `TGpPointF` Create/Add/Subtract/`=`; `TGpInsets` Create/CreateSymmetric/CreateAll/`=`. Verified `GpGeometryTests`.
    - 14.b ✅ `TGpLength` (Double value + `TGpLengthUnit`: px/em/rem/%/vw/vh/vmin/vmax/pt/pc/in/cm/mm/q/ch/ex/number/auto/unknown) with `class operator`s in `Gp.Types`; `Px`/`Em`/`Rem`/`Percent`/`Number`/`Auto`/`Zero`; `Add`/`Subtract`(same unit, else `EConvertError`)/`Multiply`/`Divide`/`Negative`/`Equal`; `IsZero`/`IsAuto`/`IsAbsolute`/`IsRelative`. Field named `LengthUnit` (`Unit` reserved). Verified `GpLengthTests`.
    - 14.c ✅ `TGpColor` (sRGB + alpha Double, `Gp.Color`; `Create`/`FromRgba8`/`Transparent`/`Black`/`White`, `ToRgba`, `ToCssString` rgb/rgba, `=`, `TryParseCssColor`, `TryParseCssColorRgba`) — **`TryParseCssColor` moved out of `Gp.RendererSoft`** into `TGpColor.TryParseCssColorRgba`; re-pointed `Gp.RendererSoft` + `GpRendererDirect2D`/`GpRendererFmx`/`GpRendererSkia` + tests; removed duplicated `Hex*`/`SplitCsv`/`ClampByte`/`AsciiLowerLocal` helpers. Verified `GpColorTests`.
    - 14.d ✅ `TGpMatrix` (2D affine; 3D later) for transforms (39). Fields `A,B,C,D,E,F`; convention `x' = A*x + C*y + E`, `y' = B*x + D*y + F`. `Create`, `Identity`, `Translation`, `Scaling`, `Rotation`, `Multiply` operator, `Equal`, `NotEqual`, `TransformPoint`, `TransformVector`, `TryInverse`, `IsIdentity`. Verified `GpGeometryTests`.
15. ✅ **No-Gecko check.** `tools/check-no-gecko.ps1` (R4), run by `tools/run-tests.ps1`. Scans Pascal `.pas`/`.dpr` + include `.inc`, packages, tests/samples for forbidden Gecko identifiers + DLL names; rejects tracked native/binary artifacts; `-BinDir` checks PE import + delay-import tables. Negative probes verified.

---

## Phase 2 — URL + bytes + networking

16. 🟡 `TGpUrl` parse/serialize/resolve/origin, percent rules, `data:`, `file:`, `about:`, `blob:`; 136 hand checks.
    - 16.a ✅ Baseline via R8 (`GpWptUrlTests`): original **322/904** pass (2026-12-02); currently **571/904** after 16.b + 16.d, no regressions vs recorded baseline. Full conformance remains tracked separately; not a conformance claim.
    - 16.b ✅ Host parser: IPv4 numeric forms (hex/octal/short + overflow + trailing-dot + partial-length forms); IPv4 normalization; IPv6 validation + compression/serialization incl. embedded IPv4; forbidden code points; special-scheme percent/domain checks; port range validation; ASCII tab/newline removal. `GpUrlHostTests`. Conformance improved 322→571 with no regressions.
    - 16.c ✅ IDNA2008 (RFC 5891/5892/5893) + Punycode (RFC 3492) implemented. IDNA2008_Category table from unicode.org Idna2008.txt embedded in `Gp.IdnaTables`. `Gp.Unicode` improved with Script, Bidi_Class, Joining_Type, Canonical_Combining_Class properties (stub Unicode data tables; stubs return safe defaults). `Gp.Punycode` implements RFC 3492 bootstring. `Gp.Idna` implements ToASCII/ToUnicode/ValidateLabel per RFC 5891, including hyphen restrictions, leading combining mark check, contextual rules (RFC 5892 Appendix A), and Bidi rule (RFC 5893). IDNA wired into `Gp.Url` host parsing for special schemes, preceded by UTS #46 domain-to-ASCII preprocessing (fullwidth/alternate-dot normalization, ignored code points, case folding, mathematical alphanumeric→ASCII) plus percent-decoded host validation (conformance improved 571→611).
      - 16.c.1 ✅ `Gp.IdnaTables`: IDNA2008 derived property table (3117 ranges) generated from unicode.org Idna2008.txt; binary search lookup.
      - 16.c.2 ✅ `Gp.Punycode`: RFC 3492 bootstring encoder/decoder with ACE prefix handling in `Gp.Idna`.
      - 16.c.3 ✅ `Gp.Idna`: ToASCII/ToUnicode/ValidateLabel per RFC 5891; contextual rules for ZWJ/ZWNJ/middle dot/keraia/Hebrew punctuation/Katakana middle dot/Arabic-indic digits; Bidi rule per RFC 5893.
      - 16.c.4 ✅ IDNA wired into `Gp.Url` host parsing (replaces `LowerCase(Host)` with IDNA ToASCII for special schemes). Conformance 571→587.
      - 16.c.5 ✅ WPT URL IDNA cases (url#47, 278, 291-309, 320, 500/501, 734-738, 811-813) all pass: soft-hyphen removal, fullwidth/numeric, percent-decoded punycode, UTS #46 ignored code points, userinfo percent-encoding.
    - 16.d ✅ `TGpUrlSearchParams`. `application/x-www-form-urlencoded` parsing + serialization (UTF-8 percent rules, `+` space, replacement on invalid UTF-8, repeated names, valueless fields, optional leading `?`); `Append`, `Delete(name[,value])`, `Get`, `GetAll`, `Has(name[,value])`, `&Set`, `Sort` (stable UTF-16 name order), `Count`, name/value `GetEnumerator`, `Serialize`, `ToString`. Verified `GpUrlSearchParamsTests`.
17. ✅ `TGpMimeType` (parse/serialize, essence, params), `TGpContentType`, charset extraction, MIME sniffing (HTML/image/text). New `Gp.MimeType` (`TGpMimeType` record + `TGpContentType` wrapper) in `Gp.Base`, registered in `GeckoPas.dpk`. Implements WHATWG MIME Sniffing §4: parse (`TryParse`/`Parse`), serialize (`§4.5`, quoted values when needed), essence (`type/subtype`, lowercased), ordered parameters, case-insensitive param lookup, charset extraction. MIME type group predicates (§4.6): HTML, image, XML (`+xml`/text/xml/application/xml), JavaScript, JSON (`+json`/application/json/text/json), font. Sniffing (staged subset of §7-8): image signatures (PNG/GIF/JPEG/WEBP/BMP/ICO), HTML (`<!DOCTYPE html` prefix), response sniffing (supplied MIME type preferred, then binary/HTML sniff). Verified `GpMimeTypeTests` (parse/failures/serialize/params/charset/predicates/sniffing), leak-free under default + SafeMM.
18. ✅ `TGpStream`, `TGpByteReader`, `TGpByteWriter`, `TGpAsyncStream`, incremental decoding (uses 8.c). New `Gp.Stream` unit in `Gp.Base`, registered in `GeckoPas.dpk`. `TGpStream` abstract (read/write/seek/size), `TGpMemoryStream` (growable buffer), `TGpBytesStream` (read-only view). `TGpByteReader`/`TGpByteWriter` primitive (LE/BE u8/u16/u32/i32) + string I/O over a stream. `TGpAsyncStream` dispatches read/write to a background thread via `TGpTask` (13.b). `TGpStreamingTextDecoder` incrementally decodes a byte stream using `TGpTextDecoder` (8.c), chunked with split UTF-8/UTF-16 handling. Verified `GpStreamTests` (write/read/seek, primitive round-trip, read-only view, ReadAll/CopyTo, string round-trip, ReadLine, chunked/split/huge incremental decoding, async stream), leak-free under default + SafeMM.
19. ✅ `Gp.Net`: `TGpHttpClient` (WinHTTP or `System.Net.HttpClient` sink, documented in `DEPENDENCIES.md`), `TGpRequest`, `TGpResponse`, `TGpHeaders`, `TGpCookieJar`, `TGpCache`, redirects, timeout, cancellation (13.a). **Verify:** local server; `data:`; `file:`; `http`; `https`. **Not Gecko netwerk.**
    - 19.a ✅ `TGpHttpClient` + `IGpHttpSink` + `TGpRequest`/`TGpResponse` + `TGpHeaders` + `TGpCookieJar` + `TGpCache`. `data:`/`file:` verified against `GpNetTests`. `http`/`https` verified against a live local Python server (`GpNetLiveTests`, `tests/Gp.Net/live_server.py`, `TGpHttpSinkHttpClient`, `System.Net.HttpClient`): GET, custom headers, request bodies, POST echo, redirects + `Location`, 303 method/body rewriting, `MaxRedirects`, per-request timeout, in-flight cancellation, `Set-Cookie`, cookie resend, `data:`/`file:` (in `GpNetTests`); HTTPS uses a generated local test certificate + `ValidateServerCertificateCallback` in the test. Request-body forwarding, `Set-Cookie` forwarding, response stream ownership, cancellation monitoring, timeout/cancellation error mapping, cookie `Domain`/`Path`/`Secure`/`Expires`/`Max-Age`, replacement, domain matching, `Set-Cookie` value parsing, `file:` error capture, and redirect termination corrected. Registered in `GeckoPas.dpk`. Documented in `DEPENDENCIES.md`. `GpNetTests` + `GpNetLiveTests`, leak-free under default + SafeMM; `check-style` + `check-no-gecko`.
20. ✅ `TGpLoader`, `TGpResource`, cancellation, error mapping, safe `file:`. New `Gp.Loader` (in `src/Gp.Net`, registered in `GeckoPas.dpk`): `TGpLoader`, `TGpResource` (`RequestedUrl`/`FinalUrl`/`Source`/`StatusCode`/`MimeType`/`Headers`/`Body`, `Essence`/`Charset`/`TryDecodeText`/`IsHtml`/`IsImage`), `TGpLoadError` (`Code`/`Message`/`NetCode`/`HttpStatus`), `TGpLoadResult`, `TGpResourceSource`, `TGpFileAccessMode`, `TGpLoaderSinkFactory`, `GpMimeTypeForPath`, `GpDefaultCharsetForMime`. Routing: `data:`/`http(s):` via `Gp.Net` (`TGpHttpClient`, one client per load or worker from the sink factory, all sharing the loader's thread-safe cookie jar/cache and its `MaxRedirects`; timeouts/cancellation passed through), `file:` read by the loader behind its policy (synthetic `Content-Type`/`Content-Length` headers), `about:blank` → empty `text/html`, `blob:` → loader-registered in-memory blobs (`CreateBlob`/`RevokeBlob`); `javascript:` stays `GpLoadUnsupportedScheme` (navigational, not fetchable). Content type = `Content-Type` + `SniffResponse` fallback (image/HTML, BOM/leading-whitespace aware); missing → `application/octet-stream`; charset = BOM, else parameter, else HTML meta / XML declaration prescan (first 1024 bytes), else default (`text/html` → `windows-1252` per WHATWG, other text/JSON/JS/XML → `utf-8`, binary → none). Error mapping net→load 1:1 (`InvalidUrl`/`UnsupportedScheme`/`ConnectionFailed`/`Timeout`/`Cancelled`/`TooManyRedirects`/`ProtocolError`, `NetCode` kept) plus `GpLoadNotFound`, `GpLoadForbidden`, `GpLoadTooLarge`, `GpLoadHttpStatus` (non-2xx, `HttpStatus` kept). **Safe `file:`** default deny (`gpFileAccessDeny`); `AddFileRoot` (normalized, rejects relative/UNC) switches to `gpFileAccessRoots`; lexical checks require an absolute drive path and reject UNC/device paths, reserved device names, alternate data streams, `..` segments, trailing dot/space segments (Win32 trims them per component, so `.. ` would traverse) and control chars; normalized path must be under a root and its symlink/junction-resolved final path under a resolved root (fail closed); directories → `GpLoadNotFound`; `MaxResourceBytes` cap enforced during the chunked read. `LoadChunked` delivers the body in slices (file: streamed incrementally with cancellation between chunks; http(s)/data: via `TGpHttpClient.SendStreaming` — optional `IGpHttpStreamSink` transports deliver chunks as downloaded (the synchronous Delphi transport captures them per hop via a forwarding stream and replays non-redirect hops, since this RTL has no headers-first streaming API), other sinks are replayed after fetch; the loader enforces `MaxResourceBytes`/cancellation through an inner token between chunks). `LoadMany` runs N workers over a shared atomic index (results in input order); cancellation is observed before parse, before/after transport, before/after file read, and inside the sink. **Verify:** `GpLoaderTests` — `data:`/mock `http` resources, MIME/charset/nulling, error mapping (all codes), file policy (deny/roots/outside/traversal/directory/missing/device/ADS/oversize), extension MIME + sniffing, lexical `IsSafeFilePath`, parallel (observed concurrency ≥2, bounded by `MaxParallel`, faster than serial), mixed sources, cancellation (all results `GpLoadCancelled`, <5 s), pre-cancelled (no sink call, <1 s). Leak-free under default + SafeMM. **Audit fixes:** trailing dot/space path segments (`.. ` traversal bypass) rejected and symlink/junction escapes resolved fail-closed (junction tests via `mklink /J`); `FileRoots` returns a copy; BOM now wins charset resolution and is stripped before HTML sniffing; HTML meta prescan (comments skipped, 1024-byte limit) and XML encoding prescan; cookies persist across sequential loads and `LoadMany` workers (thread-safe shared jar; `TGpHttpClient` now actually consults its cache for GET 200 `max-age`/`Expires`, shared likewise); loader `MaxRedirects` policy; `about:blank` and in-memory `blob:` registry. **Remaining gaps:** true wire streaming (the Delphi synchronous transport buffers each hop internally before replaying chunks, so memory is hop-bounded rather than streamed from the socket; a headers-first transport would be needed for socket-level streaming); cancellation remains cooperative for foreign sinks that ignore the token (built-in file/http/data paths now abort promptly between chunks — a sink ignoring its token still blocks the `LoadMany` join until its timeout); cookie policy is accept-all/jar-disabled/per-cookie accept-proc (no per-host allow/block lists); cache is `max-age`/`Expires` GET-200 only with `Vary`/`Set-Cookie`/`Authorization` responses excluded rather than variant-cached; extension→MIME table is an expanded staged subset.

---

## Phase 3 — HTML5 + DOM

21. ✅ `TGpHtmlTokenizer` (tags, attrs, text, comments, doctype, CDATA, PI, EOF; `for-in`). The Data state and the RCDATA/RAWTEXT/script-data/PLAINTEXT/CDATA-section initial states are the WHATWG tokenizer state machines with parse errors (21.d); per-chunk `Feed` output (21.b).
    - 21.a ✅ Baseline via R8 (`GpHtml5libTokenizerTests`, data from upstream html5lib-tests @ `c5495c5`): **3449/7046** pass, 342 skipped (non-Data initial states → 21.b) (2026-12-03). 2119 failures are `namedEntities` (→ 22.a).
    - 21.e ✅ Fixes surfaced by 21.a: lowercase DOCTYPE names; DOCTYPE public/system ids + force-quirks flag (`TGpHtmlToken.PublicId`/`SystemId`/`ForceQuirks`, `PUBLIC`/`SYSTEM`, `ParseDoctype`, case-insensitive `DOCTYPE`); `<!DOC>`-style malformed markup declarations → bogus `gpHtmlComment` (not `gpHtmlDoctype`); no token for `</>`; drop duplicate attributes first-wins (case-insensitive). Verified `GpHtml21eTests`.
    - 21.b ✅ Content-model states: `TGpHtmlTokenizerState` (`gpHtmlStateData`, `gpHtmlStateRcdata`, `gpHtmlStateRawText`, `gpHtmlStateScriptData`, `gpHtmlStatePlaintext`, `gpHtmlStateCDataSection`); `SetState`; `SetAppropriateEndTag`; chunk-safe `Feed` with per-chunk output; `EOF`; `Reset`. `Gp.Html.TreeBuilder` tokenization uses `Reset` + `Feed` + `EOF`. **`<script>if (a<b)</script>`**; RCDATA (`<title>`,`<textarea>`, char refs); RAWTEXT (`<style>`,`<xmp>`,`<iframe>`,`<noembed>`,`<noframes>`, no refs); script data→appropriate matching end tag; PLAINTEXT→EOF; `FindClosingTag`; raw `FindScriptEnd`. WHATWG script data escaped + double-escaped states implemented (`<!--`, `<script`, `</script>`, `-->`, appropriate end tag boundary, reconsume); `</script>` inside a JS string still closes (HTML has no JS string tracking). Abrupt `<!-->` / `<!--->`. Scoped NUL replacement for RCDATA/RAWTEXT/script/PLAINTEXT. Verified `GpHtml21bTests`; html5lib **all initial states run; no initial states skipped**, original baseline **0 regressions +343 new passes**, **5935/7046** passing. `domjs#17` double-escaped abrupt-end case fixed; with the Data-state state machine (21.d) html5lib is **7046/7046** with 0 skips. **Per-chunk output:** `Feed` returns each token as soon as no later chunk can change it (a trailing text run or partial tag/comment/doctype/PI/raw element is held in the buffer; foreign-content depth and global error positions carry across chunks); concatenating all `Feed` results plus `EOF` equals one-shot `Tokenize` for every chunk split (exhaustive two-chunk splits plus 1/2/3-char chunking over a tricky corpus, all content-model states, and chunked-vs-one-shot error positions — `GpHtml21bTests`). `EOF` is terminal (further `Feed` returns nil; a repeat `EOF` returns only the EOF token); `Reset` reuses the instance. `Tokenize` remains for one-shot use. Also fixed while auditing: spaced `=` (`<a b = "v">`) lost its attribute value due to premature commit in the attribute-name state.
    - 21.c ✅ Character references inside the tokenizer state machine (attribute vs text rules) using 22. `TGpHtmlTokenizer` emits already-decoded output: character refs in **Data + RCDATA** text and in **attribute values** (attribute-context rule); **RAWTEXT/script/PLAINTEXT/CDATA/comments raw**; no double-decoding; `Gp.Html.TreeBuilder` no longer re-decodes; `Gp.Conformance.Html5lib.CanonicalEngine` passthrough. Verified `GpHtml21cTests`; conformance no regressions.
    - 21.d ✅ Parse-error reporting (code + position), no exceptions: WHATWG tokenizer state machine for the Data state (`data`, tag/attribute, markup declaration, bogus comment, full comment, full DOCTYPE, processing-instruction states); `TGpHtmlParseError` (`Code`, 1-based `Offset`/`Line`/`Column`) returned through `TokenizeWithErrors` and the instance `Errors` property (side channel; no `gpHtmlError` tokens); EOF-in-tag/attribute discards the partial token (`eof-in-tag`); CR/CRLF normalization before tokenizing; DOCTYPE name absent-vs-empty (`HasPublicId`/`HasSystemId`) and `ForceQuirks` → `quirks`; Data-state `<![CDATA[` is a bogus comment (`cdata-in-html-content`), CDATA-section state remains raw; PI `<?target data?>`; EOF in comment/DOCTYPE/PI rules. Data-state coverage completed by audit: character-reference errors (numeric null/outside-range/surrogate/noncharacter/control, absence-of-digits, missing-semicolon, unknown-named with the attribute historical-rule exception), input-stream errors (`control-`/`noncharacter-`/`surrogate-in-input-stream`, interleaved by position including raw-element and foreign-CDATA ranges), `duplicate-attribute`, `unexpected-character-in-attribute-name`, `end-tag-with-attributes`, `end-tag-with-trailing-solidus`, `invalid-first-character-of-processing-instruction-target`; a temporary probe against the html5lib error expectations (not in tree; the harness compares tokens only) went from 566 mismatching Data-state tests to 1 (PI-target vs input-stream ordering at the same char, then fixed and covered in `GpHtml21dTests`). Non-Data initial states completed: `TokenizeInitialState` and the embedded raw-content path in the Data tokenizer report `eof-in-cdata`, RCDATA/RAWTEXT `eof-in-tag` for an unterminated appropriate end tag, `eof-in-script-html-comment-like-text` at EOF in the script-data escaped/double-escaped states (the escape-start states reconsume in plain script data and report none), `unexpected-null-character` with U+FFFD replacement and input-stream errors in RCDATA/RAWTEXT/script/PLAINTEXT/CDATA content, RCDATA character-reference errors, and end-tag/remainder errors after the appropriate end tag (the end tag is parsed by a Data-tokenizer segment, so a quoted `>` in its attributes does not end it early; the streaming cut uses the same tag scan). A temporary probe against the html5lib error expectations (not in tree) matches **7046/7046** cases including error code/line/column for every initial state (73 mismatches before). Verified `GpHtml21dTests` (incl. 1-char-chunk error equivalence for the initial states); html5lib tokenizer tokens **7046/7046** (0 fail, 0 skip), tree 1094/1973 (+15 NUL-replacement passes, baseline regenerated).
22. ✅ `Gp.Html.Entities`: full named-entity table + numeric + Windows-1252 remap (22.a).
    - 22.a ✅ Full named-entity table **2,231 entries** generated by `tools/gen_html_entities.py` from WHATWG `entities.json` (WPT source; provenance+license in `NOTICE`) into `GpHtmlNamedEntities.inc`; `TGpHtmlEntity.CodePoint2` (93 two-codepoint); **WHATWG longest-prefix matching** (case-sensitive; `;`-terminated key wins; legacy no-semicolon set 106 keys + attribute rule); no fabricated `name;`+`;`. R8 `GpHtml5libTokenizerTests` **5592** (no regressions); `namedEntities` clean. Audit 2026-12-12: table regeneration is byte-identical (2,231 entries, 93 two-codepoint, 106 legacy); a temporary probe decoded all 2,231 keys in text and attribute contexts and swept numeric references 0..$110000 (decimal and hex) against the WHATWG remap/U+FFFD rules with 0 mismatches; fixed single-entity `Decode` doubling a leading `&` on failure and added a bounds guard to `TryDecodeNamedSpan`; `GpHtmlEntitiesTests` extended (character-reference error codes/offsets via `DecodeWithErrors`, the full 27-entry Windows-1252 remap plus the 5 unmapped C1 code points, two-codepoint and longest-name entities, case sensitivity, direct helpers). With the tokenizer, html5lib tokenizer remains **7046/7046**.
23. ✅ `TGpHtmlTreeBuilder`: HTML5 insertion modes, formatting + adoption agency, tables, `<template>`, void elements, mismatched-tag tolerance. html5lib tree construction **1967/1973 pass, 0 fail, 6 skipped** (the 6 skips in `scripted_*.dat` require inline script execution during parsing, e.g. `document.write`; tree construction itself is complete).
    - 23.a ✅ Baseline via R8 (`GpHtml5libTreeTests`): **39/1973** pass, 81 skipped (`#script-on`, SVG/MathML fragment contexts) (2026-12-02). 1,583 failures start at the missing implied `<html>` (23.b).
    - 23.b ✅ Insertion modes (staged subset); implied `<html>`/`<head>`/`<body>`; implied end tags.
    - 23.c ✅ Active formatting elements + WHATWG adoption agency algorithm. Track active formatting (`a,b,big,code,em,font,i,nobr,s,small,strike,strong,tt,u`) + markers; reconstruct active formatting; furthest-block re-parenting; cloning + bookmark (with bookmark move on first inner-loop clone); inner/outer loops; `<a>`-in-`<a>`; `<nobr>`; Noah's Ark; marker insertion/clearing for cells/caption/template/object/applet/marquee; in-cell/in-caption routing. Verified `GpHtml23cTests`; conformance baseline 907→986 (+79, no regressions). Audit 2026-12-12 (1094→**1598/1973**, +504, 0 regressions, baseline regenerated): namespace-aware html5lib dump + doctype public/system ids preserved into `TGpDocumentType`; processing-instruction nodes end-to-end (Dom `gpNodeProcessingInstruction`/`TGpProcessingInstruction`, tokenizer disallowed-`xml`-target and invalid-target bogus-comment rules, per-mode insertion mirroring comments); WHATWG template insertion-mode stack (in-head entry, mode switching for table-structure/ordinary starts, template-boundary end-tag rule, saved-mode restore, global `</template>` handling); table-scope guards (`</tr>`/`</table>`/`<table>`/CloseTable no-ops outside table scope) and the in-table `<form>` rule; foster-parenting fallback when no table is open; U+0000 ignored in HTML tree construction (U+FFFD in foreign content); ruby `rb`/`rtc`/`rp`/`rt` implied-end-tag rules; heading start tags pop an open heading; `<plaintext>` closes `p`; frameset insertion modes (`in frameset`/`after frameset`/`after after frameset`, after-head and in-body frameset with the frameset-ok flag); before-head/in-head/after-head end-tag and doctype ignores; fragment contexts `body`/`head`/`html` through the full machinery and source `<frameset>` starts ignored in fragment scaffolding. Verified `GpHtmlTreeBuilderTests` (template/frameset/ruby/heading/NUL), `GpDomProcessingInstructionTests` (new), `GpHtml21dTests` (PI target errors). Second audit 2026-12-12 (1598→**1967/1973**, 0 failures, 0 regressions; baseline regenerated, insertions only): spec end-tag dispatch (any-other-end-tag special scan, list-item scope for `</li>`, heading pop-to-nearest-heading, default-vs-button scope separation); namespace-aware scope markers and special category (`nobr` corrected: formatting but not special); AAA bookmark move; text-node merging on character insertion; `<image>`→`<img>`; first-LF drop after `pre`/`listing`/`textarea`; generic in-table anything-else processed as in-body with foster parenting (insertion mode stays in-table, including end tags), table-mode character reconstruction, close-cell rules for structure end tags, hidden-input and form-pointer (`<form>` start/end incl. in-table) rules; frameset-ok triggers (explicit `<body>`, `<template>`, foreign non-whitespace text); early-mode `</html>`/`</body>`/`</head>` machinery and after-body/after-after-body whitespace handling (no mode-blind global shortcuts); after-head rawtext return mode; in-head-noscript insertion mode (scripting disabled) and scripting-enabled `<noscript>` RAWTEXT (23.f-adjacent `TGpDocument.Parse(HTML, True)`); quirks mode from DOCTYPE lists incl. the p/table rule (no DOCTYPE also quirks); template elements ignore `<html>`/`<body>` starts; foreign-content end-tag rules (`</br>`/`</p>` pop-to-target, others scan without popping), CDATA as bogus comment at integration points, namespace-aware scope checks so foreign elements are not HTML scope targets; `<selectedcontent>` children mirror the selected option; fragment scaffolding hardened (structure-token and select/colgroup context filtering, namespace-aware context-root search, post-table sibling extraction, foreign fragment contexts run by the harness via `CreateElementNS`). **Remaining:** 6 `scripted_*` html5lib cases skipped (they require inline script execution during parsing, not tree construction); `<selectedcontent>` mirroring is final-state (cloned at end of parsing) rather than continuously updated; a foreign-content `<plaintext>` end tag is recovered at tree-construction level (tokenizer limitation).
    - 23.d ✅ Tables: in-table modes + foster parenting.
    - 23.e ✅ `<template>` insertion mode + template contents owner document (closes 24's staging).
    - 23.f ✅ Foreign content (SVG/MathML namespaces, attribute adjustments). Requires namespaces (25.e). XHTML for HTML, SVG + MathML namespaces; SVG tag + attr, MathML attr, XLink/XML/XMLNS foreign attr adjustments; HTML/MathML/SVG integration points; breakouts; namespace-aware `isEqualNode`, cloning, serialization; SVG/MathML fragment contexts incl. `annotation-xml` encoding; no QName validation, namespace declaration synthesis, CSS namespaces, namespace-aware mutation records, SVG/MathML element interfaces, or full html5lib conformance. `GpHtml23fTests`.
    - 23.g ✅ Build `Gp.Dom` directly instead of `TGpHtmlNode` → `TGpDocument.FromNode` copy (2026-12-12): the builder now constructs Dom nodes throughout (`TGpNode`/`TGpElement`/`TGpTemplateElement`/`TGpDocument`/`TGpDocumentFragment`, template contents via `Content`); `TGpHtmlNode`/`TGpHtmlNodeKind` and `TGpDocument.FromNode` are deleted; `Build` returns `TGpDocument`, `BuildFragment` returns `TGpDocumentFragment`, and `TGpDocument.Parse`/`SetInnerHTML`/`InsertAdjacentHTML` build Dom directly. Dom gained parser-facing helpers (`TGpElement` namespace constructor overload, `AssignAttributes`, namespace/prefix/local-name setters, `TGpDocument.FinishParsing`); the TreeBuilder uses effective-parent appends (template contents), effective-children snapshots, and creation-time attribute conversion replicating the former `FromNode` rules. html5lib tree conformance is unchanged at **1598/1973** (0 regressions vs the pre-refactor baseline); `GpHtmlTreeBuilderTests`/`GpHtml23bTests`/`GpHtml23cTests`/`GpHtml24aTests`/`GpHtml21cTests` updated to the Dom API.
24. 🟡 `InnerHTML`, `OuterHTML`, `InsertAdjacentHTML`, `<template>` (`TGpTemplateElement.Content`) staged.
    - 24.a ✅ HTML fragment parsing algorithm with context element (e.g. `innerHTML` on `<tr>`, `<select>`, `<template>`). `TGpHtmlTreeBuilder.BuildFragment(ASource; AContextTagName='')`; synthetic context root + scaffolding not in output; matching end-tag search stops at context root; `</context>` no-op; children moved back in document order; raw-text tokenizer initial-state adjustment for `title`, `textarea`, `style`, `xmp`, `iframe`, `noembed`, `noframes`, `script`, `plaintext`; full insertion-mode dispatch for in-body, in-table (`table`, `caption`, `colgroup`, `tbody`, `thead`, `tfoot`, `tr`, `td`, `th`, plus in-select-in-table paths), in-select, in-template, `div`, and table-context `td`/`th`. `SetInnerHTML` passes element tag name; `TGpTemplateElement` output is routed to `Content`. Verified `GpHtml24aTests`, `GpDomTemplateTests`, `GpHtml5libTreeTests`; original committed baseline: 0 regressions + 22 new passes; conformance no regressions.
    - 24.b ✅ `<template>` content cloned by `Clone` (+ deep Content) and serialized by `InnerHTML`/`OuterHTML`. `GpDomTemplateCloneSerializeTests`.
    - 24.c ✅ HTML serialization algorithm conformance (raw-text children not escaped; `&`/`<`/`>` text escaping; attr `&`+`"` escaping; void; `<template>`; CDATA; comment; doctype). `GpDomSerializationTests`.
25. 🟡 DOM core node classes present (`TGpDocument`, `TGpDocumentFragment`, `TGpElement`, `TGpText`, `TGpComment`, `TGpCData`, `TGpDocumentType`, `TGpShadowRoot`, `TGpNamedNodeMap`, `TGpHTMLCollection`).
    - 25.a ✅ `Closest` (done in R5).
    - 25.b ✅ `TGpNodeList` is `TArray<TGpNode>`; add live `childNodes` NodeList + live `HTMLCollection` (`children`, `getElementsBy*`) with invalidation on mutation. `TGpChildNodes` `ChildNodes` (all child kinds); `TGpHTMLCollection` `Children` (direct element children), `GetElementsByTagName`, `GetElementsByClassName` on Element + Document; lazy rebuild on access keyed by `GMutationSerial`, bumped on child-list/attribute/character-data mutation + `Clear`; root excluded; `for-in` snapshot. `Children` renamed `ChildNodes`. Caller-owned `GetElementsBy*` results; node-owned `Children`. **Verified:** `GpDomHTMLCollectionTests` + `GpDomTests`; full runner.
    - 25.c ✅ `TGpAttr` as a node object (`ownerElement`, `value` setter) or document the record choice in an ADR. Chose **ADR-0005**: keep `TGpAttr` a plain record; no `ownerElement`, no attr `value` setter; attr reads return copies/snapshots; `HasValue` preserves valueless vs explicitly empty; mutation only through `TGpElement.SetAttribute`/`RemoveAttribute` + helpers; namespaced attrs added in 25.e; live `Attr` nodes remain future. `TGpElement.Attributes` returns a copy. **Verified:** `GpDomAttrRecordTests`.
    - 25.d ✅ `compareDocumentPosition`, `contains`, `isEqualNode`, `normalize`, `ownerDocument`, `previousSibling`/`nextSibling`, `parentElement`, `TreeWalker`/`NodeIterator`, `Range` (needed for selection 39/51). `GpDom25dTests`. `Range` + traversal cover current node model; full WHATWG live-mutation adjustments / namespaces / shadow DOM / invalid-state exceptions remain staged.
    - 25.e ✅ Namespaces (`namespaceURI`, `createElementNS`, `getAttributeNS`) — prerequisite for 23.f and SVG. `NamespaceURI`, `Prefix`, `LocalName`; `CreateElementNS`, `SetAttributeNS`, `RemoveAttributeNS`, `HasAttributeNS`; both `GetAttributeNS` out-value + string forms; namespace + local-name matching; cloning/equality/attr-record propagation; no validation, CSS namespaces, live `Attr`, or named-map NS extensions; `CreateElement` itself retains no-namespace. HTML parsing + foreign-content namespaces are added in 23.f. `GpDom25eTests`.
    - 25.g ? `GetElementById` / id matching case-sensitive (no-quirks); was `SameText`. `GpDomGetElementByIdCaseTests`.
    - 25.h `TGpElement.ClassName` property hides `TObject.ClassName` (compiler W1009; also W1045 on `FName`). Rename to `ClassAttr`/`ClassNameAttr` before bindings (46) rely on RTTI names.
    - 25.f Shadow DOM completion: `mode`, slots/`assignedNodes`, `slotchange`, shadow-aware selectors (`:host`, `::slotted`) — or keep staged with explicit list.
26. ⬜ **HTML element interfaces.** `TGpHTMLDocument`, `TGpHTMLElement`, `TGpHTMLInputElement`, … WebIDL-shaped; `webidl/` is still empty.
    - 26.a Import selected `.webidl` files (record license) + generator or hand-written mapping doc.
    - 26.b Element factory by tag name; reflected attributes (`id`, `className`, `hidden`, `title`, `lang`, `dir`, `href`, `src`, `value`, `checked`, `disabled`).
    - 26.c `document.title`, `head`, `body`, `documentElement`, `readyState`, `URL`/`baseURI`.
27. 🟡 Mutation API + `TGpMutationObserver` (sync delivery).
    - 27.a Microtask-queued delivery + `takeRecords` (needs 13.c).
    - 27.b Instrument `Clear`; detached-node lifetime rule for removal records (no use-after-free).
    - 27.c Invalidation hooks to style/layout (dirty bits) — used by 29.e and 58.
28. 🟡 `Gp.Events`: dispatch, capture/bubble, `once`, `passive`, `signal`/`AbortController`, `CustomEvent`, `composedPath`.
    - 28.a Event subclasses: `UIEvent`, `MouseEvent`, `PointerEvent`, `WheelEvent`, `KeyboardEvent`, `InputEvent`, `FocusEvent`, `ProgressEvent`, `SubmitEvent`, `PageTransitionEvent`.
    - 28.b `isTrusted`, `timeStamp`, `eventPhase`, `currentTarget`, `defaultPrevented`, `cancelable`/`bubbles` init dict, `returnValue`.
    - 28.c Shadow retargeting + `composed` + `relatedTarget` retargeting (with 25.f).
    - 28.d `window` as event target at top of path (with 46/49).
    - 28.e Default-action hook (activation behavior: click on `<a>`, `<input type=checkbox>`, submit button) — used by 51.
29. 🟡 `TGpElement.Style` (`TGpCSSStyleDeclaration`, own minimal parser), `AddClass`/`RemoveClass`/`ToggleClass`/`ReplaceClass`.
    - 29.a `dataset` (`data-*` ↔ camelCase).
    - 29.b `classList` as `TGpDOMTokenList` (`contains`, `item`, `length`, `value`, iteration).
    - 29.c `TGpCSSStyleDeclaration` uses `Gp.Css` declaration parser (shorthands, `!important`, priority) instead of its own split.
    - 29.d CSSOM objects: `document.styleSheets`, `CSSStyleSheet` (`insertRule`/`deleteRule`/`replaceSync`), `CSSRuleList`, `CSSStyleRule.selectorText`/`style`.
    - 29.e `getComputedStyle(element)` on the document, wired to `Gp.Style` with invalidation (27.c).

---

## Phase 4 — CSS

30. 🟡 CSS Syntax 3 tokenizer + stylesheet parser + error recovery done; at-rules kept as generic blocks.
    - 30.a Run CSS syntax test data (`css-parsing-tests` JSON) via R8.
    - 30.b Interpret `@import` (via loader 20; media/supports/layer conditions; cycles), `@namespace`, `@font-face` (descriptors → 38.d), `@keyframes` (→ 35), `@property` (registered custom properties → 32.e), `@container` (→ 35), `@page` (ignore explicitly).
    - 30.c CSS Nesting (`&`, nested style rules).
31. 🟡 Selectors: type/universal/id/class/attr, all combinators, structural pseudos, `:not/:is/:where/:has` (staged), specificity.
    - 31.a Element state model (`hover`, `active`, `focus`, `focus-visible`, `focus-within`, `checked`, `disabled`, `enabled`, `target`, `link`/`visited`, `placeholder-shown`, `required`/`optional`, `valid`/`invalid`) + matching. Today `:hover` etc. never match.
    - 31.b Pseudo-elements in cascade: `::before`, `::after`, `::marker`, `::placeholder`, `::selection`, `::first-line`, `::first-letter` (computed style per pseudo; generated boxes in 36).
    - 31.c `:scope` + `:has` relative anchoring; `:nth-child(An+B of S)`; `:lang()`, `:dir()`, `:defined`, `:any-link`.
    - 31.d Selector invalidation sets (which mutations restyle which elements) — perf, with 58.
32. 🟡 Cascade: author + inline, `!important`, specificity, order, `@layer` + `revert-layer`, `@media`/`@supports`; `Gp.Style` inheritance, `inherit`/`initial`/`unset`, `var()`.
    - 32.a Origins: UA / user / author with `!important` origin reversal; move `TGpLayout.UAStyleSheet` into a real UA sheet resource (`resources/`) adapted from Gecko `html.css` (MPL notice).
    - 32.b Proper `revert` (roll back to previous origin) — today staged as `unset`.
    - 32.c `all` shorthand.
    - 32.d `@scope` (proximity + scoping roots).
    - 32.e Registered custom properties (`@property` syntax/inherits/initial-value); cycle detection for `var()` (spec-cycle → guaranteed-invalid, not just depth cap).
    - 32.f Recursive (tree-ordered) layer ordering for nested layers.
33. 🟡 Longhand subset with inheritance flags; shorthands only `margin`, `padding`, `border`, `border-width/style/color`, `overflow`.
    - 33.a Remaining shorthands: `background`, `font`, `border-top/right/bottom/left`, `border-radius`, `inset`, `list-style`, `outline`, `flex`, `flex-flow`, `gap`, `place-*`, `text-decoration`, `transition`, `animation`; shorthand/longhand ordering.
    - 33.b Typed computed values: lengths (`em`, `rem`, `%`, `vw`/`vh`, `ch`, `ex`) resolved per spec, `calc()`/`min()`/`max()`/`clamp()`, colors (all CSS Color 4 syntaxes via 14.c), keywords validated per property; invalid at parse → dropped.
    - 33.c Property registry = single source of truth (name, inherited, initial, parser, animatable, implemented-in-layout flag). Feeds 34.a.
    - 33.d Serialization (`cssText`, computed-value serialization) for CSSOM (29) and tests.
34. 🟡 `@supports`, `@media`, `TGpCss.Supports`, `SupportsPropertyValue`, `TGpMediaContext` threaded into `Gp.Style`.
    - 34.a `Supports` answers from the 33.c registry + value parser, not a fixed 164-name list. Test: an unimplemented property returns false.
    - 34.b Media features: `resolution`, `aspect-ratio`, `prefers-contrast`, `forced-colors`, `any-hover`, `any-pointer`, range syntax (`width >= 600px`); `window.matchMedia` hook for 46.
35. ⬜ Modern CSS staged: flex → grid → container queries → anchor → multi-column → `@starting-style`, transitions/animations. Nesting moved to 30.c, `@layer` already in 32.

---

## Phase 5 — Layout + text + render

36. 🟡 `TGpStyledTree`, `TGpBox` with `gpBoxBlock`, `gpBoxInline`, `gpBoxAnonymousBlock`, `gpBoxAnonymousInline`, `gpBoxNone`; `display` mapping; `display:none` pruning.
    - 36.a Anonymous box fix-up rules (block-in-inline split, whitespace-only text handling).
    - 36.b Box kinds: line box, inline text, replaced, list-item + marker, table (wrapper/row-group/row/cell), flex, grid, float, absolute, fixed, root; generated content boxes for `::before`/`::after` (31.b).
    - 36.c Box tree arena allocation (10.c) instead of value-record copies.
37. 🟡 Block normal flow: width/height px + `%` width, min/max, `box-sizing`, margins incl. sibling collapsing, `margin:auto` centering, `position:relative`; minimal UA sheet.
    - 37.a Parent/first-child/last-child and empty-block margin collapsing; clearance.
    - 37.b Inline formatting context: line breaking (38.b), line boxes, `text-align`, `vertical-align` (baseline/top/middle), `line-height`, `white-space`. **Blocked by 38.**
    - 37.c `<br>`, `<img>` (intrinsic size, `width`/`height` attrs), replaced elements.
    - 37.d Lists (`list-style-type`, markers, counters).
    - 37.e Floats + `clear`; BFC roots.
    - 37.f `position: absolute`/`fixed`/`sticky`, containing blocks, `z-index` stacking contexts.
    - 37.g `overflow` + scroll containers; `%` heights; `auto` height from content.
    - 37.h Tables (auto + fixed layout).
    - 37.i Reftest harness: render HTML → PNG, compare to reference HTML render (pixel diff) — feeds 56.
38. ⬜ **Text** (`Gp.Text` empty). Nothing renders text today.
    - 38.a `TGpFont`, `TGpFontFamily`, font matching (family list, weight, style, stretch) over OS font enumeration (sink, documented in `DEPENDENCIES.md`).
    - 38.b UAX #14 line breaking + UAX #29 graphemes/words (pure Pascal tables generated by `tools/`).
    - 38.c Glyph runs + measurement: `TGpGlyph`, `TGpGlyphRun`, `TGpTextRun`; MVP shaping via OS (DirectWrite/GDI) sink behind an interface; pure-Pascal OpenType reader/shaper later (reference `gfx/harfbuzz`, not linked).
    - 38.d `@font-face` loading (TTF/OTF; WOFF/WOFF2 later) + fallback chain.
    - 38.e Bidi (UAX #9) — staged after Latin MVP.
39. 🟡 `TGpDisplayList` with `gpRenderBoxRect`, `gpRenderBackground`, `gpRenderBorder`.
    - 39.a Paint borders in `Gp.RendererSoft` and all sinks (item exists, never rasterized); per-side colors/styles.
    - 39.b Text items (glyph runs from 38) + text decoration.
    - 39.c Image items + decoders (PNG/JPEG/GIF/WebP via sink, pure-Pascal later per 63).
    - 39.d Stacking-context ordering (CSS 2.1 Appendix E), clips (`overflow`), `opacity` groups, transforms (14.d), `border-radius`, `box-shadow`.
    - 39.e Caret, selection highlight (needs 25.d `Range`), scrollbars.
    - 39.f Display-list snapshot tests (textual dump compare).
40. 🟡 `TGpCanvas`, `TGpBitmap`, `TGpRenderTarget`, `TGpRendererSoft`, PPM + PNG (PNG via registered `TGpPngImage` backend; core has no encoder without a VCL/FMX sink).
    - 40.a Anti-aliased rasterization (fractional rects, paths, rounded rects), alpha blending.
    - 40.b Headless PNG in core without VCL/FMX (pure-Pascal deflate+CRC, or `System.ZLib` — document choice) so CI/reftests need no UI framework.
    - 40.c Golden-image pixel tests with tolerance.
41. 🟡 Sinks: VCL, FMX, Direct2D tested; Skia unit compiles only.
    - 41.a Skia sink test via an IDE project / `Skia.Package.VCL` (or remove from plan).
    - 41.b All sinks consume the full display list kinds from 39 (parity test).

---

## Phase 6 — `Gp.Js` Pascal ECMAScript

42. ✅ Pure-Pascal `Gp.Js`; no external JS DLL. LLVM JIT: design + probe only (ADR-0004).
43. 🟡 Lexer (numbers, strings, escapes, comments, punctuators, keywords) + **expression-only** parser (literals, identifiers, unary, binary, conditional, sequence, member, `=`).
    - 43.a Statements: `var`/`let`/`const`, block, `if`, `for`/`while`/`do`, `for-in`/`for-of`, `break`/`continue`/labels, `return`, `throw`/`try`/`catch`/`finally`, `switch`, expression statement, program.
    - 43.b Functions: declarations, expressions, arrows, default/rest params, closures.
    - 43.c Calls + `new`, object/array literals, spread, computed keys, getters/setters, shorthand.
    - 43.d Compound assignment, `++`/`--`, `delete`, `typeof`/`void`, logical assignment, `??`, `?.`.
    - 43.e Template literals (lexer currently rejects), regex literals (lexer goal symbols), ASI, strict mode, line terminators in tokens.
    - 43.f Classes, destructuring, generators, `async`/`await` syntax, modules (`import`/`export`).
    - 43.g Unicode identifiers (needs 8.a).
44. 🟡 Values (`undefined`/`null`/boolean/number/string/object), ordinary objects + attributes, prototype chain, scopes, environments, realm, `in`, `instanceof`, member read/write.
    - 44.a Symbol + BigInt value kinds.
    - 44.b Property attributes enforced (writable/configurable), accessors, `[[DefineOwnProperty]]` validation, insertion order (10.a), integer-index ordering.
    - 44.c **Memory model/GC ADR**: refcounted `TInterfacedObject` leaks on cycles (closures ↔ scopes, `obj.self = obj`). Choose tracing GC over arena/handles; cycle leak test with R3.
    - 44.d Callable invocation (`[[Call]]`/`[[Construct]]`), `this` binding, native functions.
    - 44.e Abstract ops: `ToPrimitive`, `ToNumeric`, `ToPropertyKey`, `==`/`===` full semantics, `typeof`.
    - 44.f Built-ins: `Object`, `Function`, `Array`, `String`, `Number`, `Boolean`, `Math`, `JSON`, `Error` family, `Map`/`Set`, `RegExp` (own engine), `Date`, `Symbol`.
    - 44.g Exceptions as completion records (no Pascal exceptions crossing evaluator).
45. ⬜ `TGpJsPromise`, microtasks (on 13.c event loop), `async/await`, timers, `queueMicrotask`, `requestAnimationFrame`. **Verify:** job ordering.
46. ⬜ DOM bindings: `document`, `window`, `navigator`, `location`, `history`, `addEventListener`, `classList`, `style`, `fetch`, `FormData`, `URL`, `URLSearchParams` (16.d), `TextEncoder`/`TextDecoder` (8), `MutationObserver`, `customElements`, `matchMedia` (34.b). Wrapper identity cache; GC integration with 44.c.
47. ⬜ `Gp.JsNative`, `TGpJsExposed`, `TGpJsName` attributes (RTTI), Pascal→JS→Pascal, `TGpResult` (7.a), no exception crossing.
48. ⬜ Conformance: test262 harness via R8; report only.

---

## Phase 7 — Browsing + VCL/FMX

49. ⬜ `TGpBrowsingContext`, navigation, history, `about:blank`, `data:`, `file:`, `http(s):`, `javascript:` policy, iframes, origins, `target`, `window.open`. Needs 20.
50. ⬜ Load pipeline: incremental parse (8.c, 21–23 resumable), `<script>` execution (blocking/`defer`/`async`), `<link rel=stylesheet>` + `<style>`, progressive paint; `DOMContentLoaded`, `load`, `readystatechange`, `pageshow`, `pagehide`, `beforeunload`, `unload`.
51. ⬜ Forms + input: controls, constraint validation, `submit`, `input`, `change`, `click` default actions (28.e), focus management, key/pointer, IME, clipboard, drag-drop.
52. ⬜ Scrolling/resize/zoom/DPI: `TGpScroll`, `TGpViewport`, `TGpDpi`, hit testing (box tree → element).
53. ⬜ `TGeckoPasBrowser` VCL `TCustomControl` + FMX sibling with listed API/events; samples (`samples/` empty). **Not `nsIWebBrowser`.**
54. ⬜ Optional `TGpBrowserShell`.

---

## Phase 8 — Conformance + hardening

55. ⬜ WPT data against Pascal (builds on R8); JSON output.
56. ⬜ Reftests (`firefox/layout/reftests` data) via 37.i.
57. ⬜ Security: same-origin, CORS, CSP, mixed content, `javascript:`/`data:`/`file:`, sandbox, `noopener`/`noreferrer`.
58. ⬜ Performance: benchmarks for parser/style/layout/paint/JS; dirty flags (27.c), selector invalidation (31.d), display-list cache.
59. ⬜ Memory: leak checker in CI (R3), stress, shutdown, cancellation.
60. ⬜ Packaging: Win64, no Gecko files, resource pack (UA sheet, entity/Unicode tables), `NOTICE`, clean-machine test.

---

## Phase 9 — “almost entirely in Delphi” cleanup

61. 🟡 `docs/DEPENDENCIES.md` exists; update as sinks land (OS fonts/DirectWrite, WinHTTP, image codecs, `Vcl.Imaging.pngimage`, FMX/Skia).
62. 🟡 No C++/shim today; automated check → R4 (`dumpbin /dependents`).
63. ⬜ Pure-Pascal optional replacements (TLS, compression, shaping, image decoders) as separate `Gp.*` packages + ADRs.

---

## Execution order from here

Earlier phases were left with gaps while later phases started. Close the gaps that block the next visible milestone first; keep each item one commit + one test.

1. **Phase R:** R1–R8 ✅ (2026-12-02), incl. baselines 16.a / 21.a / 23.a. Optional: R5.a.
2. **Foundations needed downstream:** 7.a, 12, 13.a–13.c, 14.a–14.c, 10.a, 8.a.
3. **Spec-correct HTML:** 22.a, 21.e, 21.b–21.c, 23.b–23.e, 24.a, 23.g (measured by R8 baselines 21.a/23.a).
4. **First real page render (milestone "text on screen"):** 33.b–33.c, 34.a, 38.a–38.c, 36.a–36.b (inline/text), 37.b–37.c, 39.a–39.b, 40.b, 37.i.
5. **JS core:** 44.c (GC ADR) → 43.a–43.d → 44.d–44.e → 44.g → 45 → 44.f subset.
6. **Load path:** 17, 18, 8.c, 19, 20, then 50 with `<script>`/`<style>`/`<link>`.
7. **Bindings + browser control:** 26, 28.a–28.e, 46, 47, 49, 53.
8. Remaining CSS (31.a–31.c, 32.a–32.f, 33.a, 35) and layout (37.d–37.h) interleaved by reftest failures.

Each commit: R2 runner green from clean build; leak-free; no Gecko linkage; `git status` clean; honest docs.
