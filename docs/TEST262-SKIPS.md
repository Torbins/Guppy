# test262 skip triage (through PLAN 65.o)

The runner reports one result per file. `--verbose` prints the first blocker;
`--report=FILE` records it per file. The counts below refer to the Firefox
test262 checkout pinned at `ebf6ae6` in `firefox/js/src/tests/test262/GIT-INFO`.
Expectations still guard recorded passes; this is not a conformance claim.

## Harness fixes

- The runner loads requested includes from the nearest generated `shell.js`
  section with that name, falling back to `harness/`. This reuses same-revision
  libraries such as `decimalToHexString.js`, `nativeErrors.js`, `promiseHelper.js`
  and `asyncHelpers.js` without executing the shell wrapper or loading
  same-named harness self-tests in place of libraries. An upstream checkout
  supplied via `--test262=DIR` uses its own `harness/`.
- Async cases require `$DONE()`. Promise jobs drain at execution boundaries;
  the runner also pumps due work and advances the virtual clock by up to 10 s.
  An error passed to `$DONE`, a missing call, or a deadline expiry fails the
  case. Worker agents still require a separate host.
- A leading `#!` is recognised by the lexer, including in eval source.
  Gecko-transformed raw files get their `reportCompare` hook; ordinary raw
  files run without the prelude. Twenty-seven formerly skipped hashbang
  cases passed in 65.j. The script case using sloppy `with` and the module
  case also run now.
- Supported metadata tags now admit selected existing Promise,
  AggregateError, Object.is, RegExp and JSON behavior. Enabling a tag admits
  tests for measurement; individual failures still report as failures.
- Eight class-element tags now admit fields, private methods/accessors,
  static blocks and private `in`. Feature checks also read block-list metadata.
- Module cases use the module parse goal. Resolution negatives must fail
  during linking; successful links proceed to evaluation, with the same job
  loop driving top-level await and `$DONE`. `_FIXTURE.js` files remain
  available to the resolver and are excluded from standalone enumeration.

## Remaining reasons and owners

These rules classify every reported skip, including new tags in an alternate
checkout. A later blocker can surface when the first one is lifted.
The 65.i full run recorded 33,938 skips. Its metadata included 5,607
async-flagged files and 832 module-flagged files; those counts overlap.
Removing the async gate lets each file reach its next feature, host, or
harness check instead of implying those 5,607 cases now pass.

| Runner reason or tag family | Classification and owner |
| --- | --- |
| `source-phase-imports`, `import-defer`, `json-modules`, `import-text` | Module proposals or non-JavaScript module formats · still gated |
| Decorators | Engine feature · still gated pending decorator semantics |
| `nonextensible-applies-to-private` | Alternate host policy; private elements use separate storage and are not governed by object extensibility |
| `ShadowRealm` | Engine/host feature · 65.k done; ShadowRealm itself not yet implemented |
| Iterator helpers, RegExp extensions, and other ECMA-262 tags without an earlier owner | Engine feature or unverified runner eligibility · full-suite follow-up |
| Destructuring/default-parameter edge cases | Run where metadata permits; formal patterns, defaults for explicit `undefined`, and later-parameter TDZ are implemented. Other binding and parameter-environment failures remain full-suite follow-up. |
| `WeakRef`, `FinalizationRegistry`, explicit GC requirements | Engine feature · deferred pending a GC-observation design |
| `Temporal`, `Intl.*`, locale/tz data, ECMA-402 tags | Engine feature · deferred pending a data/backend decision |
| `$262.agent`, worker/agent and blocking tests, Atomics/shared memory; `IsHTMLDDA` and browser-only host APIs | Out of scope for this runner; requires a worker or browser host |
| Unrecognised `$262` member | Host requirement · 65.k admits `evalScript`, `createRealm`, `detachArrayBuffer`, `gc`; other members skip until a later step owns them |
| `harness include unavailable` | Harness availability; if the helper belongs to a deferred feature or SpiderMonkey-only shell, its host is the blocker. Supply the matching library for portable tests; no empty shim |
| `harness include failed` or `staged parse rejection` | Engine/host dependency named by the diagnostic · corresponding feature owner above |
| `async+raw` or an unmapped negative parse type | Harness format; no such combination/type in the measured tree |
| Explicit parser-recursion and RegExp stack exclusions from 65.i | Engine robustness · retained until those cases can pass in the full runner |
| `test262#absent` | Local test data unavailable; provide a checkout with `--test262=DIR` |

### 65.o feature measurements

The expanded default selection is **7,972 / 0 / 410** across 8,382 files
with the default Win64 allocator. `GpJs65oTests` covers live imports and
namespace behavior, top-level-await cycles and cached failures, and async
generator queueing and iterator closing in all three memory-manager modes.
The 65.o areas below produced the same counts when run separately in
SafeMM footer and header modes. The expanded selection could not complete
as a single SafeMM run: the debugger caught an out-of-memory error, and
`built-ins/Iterator/zipKeyed/basic-longest.js` also crashes in isolation
under SafeMM on the unchanged 65.n baseline.

| Area | Pass / fail / skip |
| --- | ---: |
| `language/module-code` (all 31 resolution negatives pass) | 595 / 0 / 4 |
| `language/expressions/dynamic-import` | 619 / 0 / 386 |
| `language/expressions/import.meta` | 22 / 0 / 0 |
| `language/statements/for-await-of` | 1,232 / 0 / 2 |
| Async generator declarations and expressions | 924 / 0 / 0 |
| `built-ins/AsyncFunction` and `AsyncGeneratorFunction` | 41 / 0 / 0 |
| `built-ins/AsyncGeneratorPrototype` and `AsyncFromSyncIteratorPrototype` | 86 / 0 / 0 |
| `built-ins/AsyncIteratorPrototype` | 4 / 0 / 9 |
| `built-ins/Promise/withResolvers` | 6 / 0 / 0 |

Separate `--all --area` runs passed all 396 class declaration/expression
async-generator method cases, all five SpiderMonkey module cases, and
skipped 17 import-attribute cases that require the JSON or text module format.

The skips in these areas are for source-phase imports, deferred evaluation
imports, JSON/text module formats, or explicit resource management. The
Test262 host resolves relative JavaScript module fixtures within the checkout.
`TGpJsModuleLoader` accepts an embedder-supplied resolver; the engine does
not do filesystem or network I/O for modules. The full-tree expectations
drop 35 entries that were fixtures rather than tests.

### 65.n measured subset

The 65.n default subset is **4,440 / 0 / 12** (pass / fail / skip) across
4,452 files, up from **1,963 / 0 / 371** across 2,334 files.
It adds numeric and BigInt separator literals, sloppy `with`, grouping,
iterator helpers, four destructuring areas, and RegExp escaping, match
indices, dotAll, lookbehind, flag accessors, and scoped modifiers. Proxy
passes 309 of 311 files; Reflect and `new.target` pass all 153 and 14 files.

The default expectations include both Unicode-set areas and the named-group
area. Targeted runs recorded 6,280 new passes in `test262-all.txt`
(21,922 total), preserving all 15,642 original expectations.
A full-tree run at 60 seconds per file measured **28,927 / 7,075 / 18,126**
across 54,128 files and reported seven leaked blocks at shutdown. It missed
32 of the 17,903 expectations in use at the time: 24 also failed or skipped
when checked on the unchanged baseline. The other eight were in generator
instantiation and delegation, derived default constructors, and `try`/loop
completions. All eight now pass in targeted reruns. A generator parameter case
also reproduced an isolated shutdown leak, which no longer occurs with call-time
parameter binding.

The subsequent full run hit excessive memory use in a Promise combinator
test. The combinators now use the supplied constructor and its `resolve`
method; all eight iterator-close stress cases pass in isolation.
A follow-up at 60 seconds per file completed with **30,001 / 6,473 / 17,654**
across all 54,128 files. It missed 10 of 20,603 recorded passes: seven
module-gated files, one pre-existing failure boxing sloppy `this`, and two
`for` completion regressions. The three non-module cases now pass on the
updated build. The full run again reported seven leaked blocks at shutdown.
A one-second full-tree diagnostic measured **30,646 / 5,847 / 17,635**
with 47 expectation misses, including timeouts at the shorter deadline,
and reproduced the seven-block leak. All seven blocks were isolated to
local Date setter TimeClip cases at the edge of the JavaScript date range.
The Date suite now completes without a leak report, and Date cloning
copies the internal time value without invoking conversion hooks.
A later full run stopped on the generated `Alphabetic` RegExp case with an
access violation, reproduced in isolation. The matcher now iterates repeats
of single-code-point atoms, and the focused 100,000-character regression
passes in the default, SafeMM footer, and SafeMM header modes. The generated
case also reaches the 240-second deadline without crashing.
A subsequent one-second full-tree run measured **30,727 / 5,792 / 17,609**
across all 54,128 files, with no shutdown leak reported. Of the 49 misses
against 21,620 recorded passes, 40 timed out, seven were module-gated,
and two were assertion failures in Array reduction and the property helper.
All 42 timed-out or failed cases passed in targeted reruns at 60 seconds
per file after the two assertion failures were fixed.
The `Iterator.zipKeyed/basic-longest.js` stress test passed with the default
allocator but hit the original SafeMM limit of 100,000 available pools.
With the local SafeMM copy's 10,000,000-entry Win64 queue, the isolated
case passes in both SafeMM configurations.
The focused 65.n executable passes in all three memory-manager modes.

| Owner | Skips | Reasons |
| --- | ---: | --- |
| 65.o | 3 | Module execution (2), async iteration (1) |
| Deferred language and builtins | 6 | Explicit resource management |
| Staged execution | 1 | Tail-call optimization |
| Deferred GC | 2 | WeakRef |

### 65.n feature measurements

| Family | Test262 result or measured gain |
| --- | --- |
| Numeric separators | Number 63/0/0; BigInt 46/0/0. Large radix literals round once, and the `Number(BigInt)` conversion case passes. |
| Sloppy `with` | `language/statements/with` 180/0/1; also unblocks ten files in the old default selection |
| Set operations | 186 newly passing files |
| Map and WeakMap upsert | 66 newly passing files |
| Non-registered symbol keys | 22 newly passing WeakMap/WeakSet files |
| `Object.groupBy` and `Map.groupBy` | 14/0/0 each |
| Error brand and stack | `Error.isError` 12/0/0; `Error.prototype.stack` 35/0/0 |
| JSON source and raw JSON | 21 newly passing files; all 166 JSON cases pass |
| RegExp escaping and match indices | `escape` 20/0/0; `match-indices` 14/0/0; `prototype/hasIndices` 8/0/0 |
| RegExp dotAll and flag accessors | `dotall` 4/0/0; `prototype/dotAll` 8/0/0; `prototype/flags` 16/0/0 |
| RegExp lookbehind | 17/0/0; matches right to left while preserving alternation order |
| RegExp modifiers | 70/0/0; 55/0/0 arithmetic modifier syntax errors |
| RegExp Unicode sets | `unicodeSets` 114/0/0 including `\q` and Unicode 17 emoji string properties; `prototype/unicodeSets` 38/0/0 |
| RegExp literal early errors and named groups | `language/literals/regexp` 240/0/0; `named-groups` 36/0/0; staging RegExp 4/0/0 |
| Annex B `RegExp.prototype.compile` | 23/0/0, including immutable `lastIndex`, cross-realm receivers, and subclass receivers |
| RegExp Unicode character properties | Unicode 17 general categories, binary properties, scripts and script extensions. Character-class property escapes 5/0/0; the generated Greek `Script` and `Script_Extensions` cases exceeded 180 seconds per file. |
| Iterator helpers, sequencing, chunking, and joint iteration | `built-ins/Iterator` 678/0/6; `staging/sm/Iterator` 170/0/4 after array iterators began reading from the live array |
| Destructuring | Assignment 368/0/0; arrow parameters 231/0/0; `let` and `const` bindings 93/0/0 each |
| Generator and object method semantics | Generator expressions 278/12/0; declarations 258/8/0; object expressions 820/51/299 |
| Function declarations, sloppy receiver boxing, and loop completions | `function-code` 217/0/0; `for` 357/23/5; `while` 28/8/2; `do-while` 26/8/2. No lost recorded passes in these areas. |
| Strict function names and parameter scope | Function declarations 430/21/0; function expressions 256/8/0; arrow expressions 336/7/0; async function declarations 71/3/0. Default-parameter closures retain bindings separate from body vars. |
| Exponentiation | `**` 44/0/0; `Math.pow` 28/0/0 |
| Promise constructor and combinators | `built-ins/Promise` 551/73/110; no lost recorded passes |
| Logical assignment | 81/0/0 |
| `findLast` and `findLastIndex` | Array 40/0/8; TypedArray 40/24/12. The 24 failures require BigInt typed arrays. |
| Array `reduce` and `reduceRight` | 510/2/8 combined; callbacks receive the boxed receiver and skip missing elements. Array literals define own elements even over inherited accessors. The two failures require Arguments object branding. |
| `Symbol.toPrimitive` | Symbol 1/0/1; Date 18/0/0 |
| Date cloning and TimeClip | `built-ins/Date` 452/150/8; no lost recorded passes or shutdown leaks |

The broad `built-ins/RegExp` run measured 1,247/527/105 with no recorded
regressions before the Unicode 17 character-property tables were added.

The Error stack string records JavaScript function names. Weak collections
store non-registered symbols by ID; observing symbol collection remains part
of the deferred GC work.

Decorators remain gated. Arguments objects, direct eval scope, BigInt typed
arrays, RegExp symbol methods, and exhaustive generated property tests remain open.
Both explicit stack-related exclusions remain in force.

### Class-element measurements

Run each area with `GpTest262Tests --all --area=PREFIX`. Use a trailing slash
in `language/expressions/in/` to exclude `instanceof`. The 19 private `in`
files are included in that area.

| Area | Before 65.m | After 65.m |
| --- | ---: | ---: |
| `language/expressions/class/elements` | 15 / 17 / 1,446 | 1,200 / 0 / 278 |
| `language/statements/class/elements` | 15 / 18 / 1,552 | 1,307 / 0 / 278 |
| `language/statements/class/syntax` | 10 / 3 / 0 | 13 / 0 / 0 |
| `language/expressions/in/` | 15 / 2 / 19 | 36 / 0 / 0 |

The targeted runs produced identical results in all three memory-manager
modes and lost no recorded passes. Remaining class-element skips
include async iteration, decorators, other gated dependencies, and the
alternate non-extensibility policy. The broader class expression and
statement areas measured 1,552 / 37 / 2,520 and 1,839 / 50 / 2,530,
respectively. Their only recorded-pass regressions (`subclass-RegExp.js`
and the class statement `strict-mode/with.js`) also occur on the 65.l baseline.

The prior SafeMM access violation came from the allocator's 100,000-entry
free-pool queue. The exhaustive multiline-comment `eval` test
(`language/comments/S7.4_A6.js`) retained enough empty scopes and their
unused dictionaries to fill that queue. SafeMM then allocated recursively
while reporting its own assertion and exhausted the stack. Scope dictionaries
now allocate on first use. The comments area passes in both SafeMM modes
(50 pass / 0 fail / 2 skip), and the default selection completes in all
three memory-manager modes (1,963 pass / 0 fail / 371 skip).

## More upstream tests

The default run now includes whole runtime directories for Set, WeakMap,
WeakSet, NativeErrors, MapIteratorPrototype, SetIteratorPrototype and Object.is.
They contribute 470 passes and 276 feature skips. AggregateError and Promise
remain available for manual area runs, where the newly admitted cases expose
engine failures. Spot runs measured `Promise/prototype/then` at 62/12/1
and `AggregateError` at 16/3/6. Loading Gecko's `sm/` helper sections
made 35 previously unavailable cases runnable in `staging/sm/strict`
(24/26/1 overall). None of these spot runs lost a full-baseline pass
among the cases they exercised.

Keep the large corpus in the upstream checkout: `--all` already reads its
`staging/sm` cases and `--test262=DIR` can use a standalone Test262 checkout.
Import whole passing directories into the default *selection* as coverage
improves. Additional SpiderMonkey shell tests require a distinct host adapter.
WPT browser tests are better run through the browser test harness; its second
test262 copy is pinned separately and would duplicate coverage here.
