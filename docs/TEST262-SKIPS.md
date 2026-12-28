# test262 skip triage (through PLAN 65.m)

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
  case. Worker agents and module execution still have their own blockers.
- A leading `#!` is recognised by the lexer, including in eval source.
  Gecko-transformed raw files get their `reportCompare` hook; ordinary raw
  files run without the prelude. Twenty-seven formerly skipped hashbang
  cases pass. One module case still skips, as does the script case requiring
  sloppy `with`.
- Supported metadata tags now admit selected existing Promise,
  AggregateError, Object.is, RegExp and JSON behavior. Enabling a tag admits
  tests for measurement; individual failures still report as failures.
- Eight class-element tags now admit fields, private methods/accessors,
  static blocks and private `in`. Feature checks also read block-list metadata.

## Remaining reasons and owners

These rules classify every reported skip, including new tags in an alternate
checkout. A later blocker can surface when the first one is lifted.
The 65.i full run recorded 33,938 skips. Its metadata included 5,607
async-flagged files and 832 module-flagged files; those counts overlap.
Removing the async gate lets each file reach its next feature, host, or
harness check instead of implying those 5,607 cases now pass.

| Runner reason or tag family | Classification and owner |
| --- | --- |
| `module execution is staged out`; import/export goals, dynamic import, import attributes, top-level await, module namespaces | Engine feature · 65.o |
| Decorators | Engine feature · 65.n |
| `nonextensible-applies-to-private` | Alternate host policy; private elements use separate storage and are not governed by object extensibility |
| `ShadowRealm` | Engine/host feature · 65.k done; ShadowRealm itself not yet implemented |
| Async iteration, async-generator and async-function constructor tags | Engine feature · 65.o |
| Remaining language and builtin tags: numeric separators, destructuring/default-parameter edge cases, `with`, Set methods, WeakMap symbol keys, Error stack/isError, Map upsert, groupBy, JSON source/raw JSON, iterator helpers, RegExp extensions, and other ECMA-262 tags without an earlier owner | Engine feature or unverified runner eligibility · 65.n |
| `WeakRef`, `FinalizationRegistry`, explicit GC requirements | Engine feature · deferred pending a GC-observation design |
| `Temporal`, `Intl.*`, locale/tz data, ECMA-402 tags | Engine feature · deferred pending a data/backend decision |
| `$262.agent`, worker/agent and blocking tests, Atomics/shared memory; `IsHTMLDDA` and browser-only host APIs | Out of scope for this runner; requires a worker or browser host |
| Unrecognised `$262` member | Host requirement · 65.k admits `evalScript`, `createRealm`, `detachArrayBuffer`, `gc`; other members skip until a later step owns them |
| `harness include unavailable` | Harness availability; if the helper belongs to a deferred feature or SpiderMonkey-only shell, its host is the blocker. Supply the matching library for portable tests; no empty shim |
| `harness include failed` or `staged parse rejection` | Engine/host dependency named by the diagnostic · corresponding feature owner above, or 65.n |
| `async+raw` or an unmapped negative parse type | Harness format; no such combination/type in the measured tree |
| Explicit parser-recursion and RegExp stack exclusions from 65.i | Engine robustness · 65.n |
| `test262#absent` | Local test data unavailable; provide a checkout with `--test262=DIR` |

### Measured subset

The expanded default subset, including the full Proxy, Reflect and `new.target`
areas, is **1,963 / 0 / 371** (pass / fail / skip) across 2,334 files.
Reflect and `new.target` passed all 153 and 14 files respectively. Proxy
passed 300 of 311 files; nine require sloppy `with`, one requires modules,
and one requires tail-call optimization. The default subset skips are:

| Owner | Skips | Reasons |
| --- | ---: | --- |
| 65.n | 360 | Set methods (186), upsert (66), Error stack (35), WeakMap symbol keys (22), JSON source (21), grouping (14), Error.isError (12), `with` (10) |
| 65.o | 2 | Module execution |
| Staged execution | 1 | Tail-call optimization |
| Deferred GC | 2 | WeakRef |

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
