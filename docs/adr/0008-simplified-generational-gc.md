# ADR 0008: Simplified generational tracing GC for `Gp.Js`

## Status

Proposed. This is the step-44.c design decision; implementation follows in
phases 44.c.1–44.c.3 below (44.c.4 only if revisited after step 45). The one
open preference recorded here is the deferral of per-async-function young
pools (see Decision §2). **Phase 44.c.1 implemented 2026-12-14** (new
`Gp.Js.GC` unit; `CollectAll` stop-the-world tracing; cycle reclaim test
green under R3). **Phase 44.c.2 implemented 2026-12-14** (generations,
minor GC with remembered set + choke-point write barriers, promotion,
boundary-only allocation triggers; see `GpJs44c2Tests`).
**Phase 44.c.3 implemented 2026-12-14** (immortal evaluator registries
retired; refcounted frame roots; suspended-generator frames rooted;
see `GpJs44c3Tests`) — phase 44.c.4 remains pending.

## Context

### Current memory model (verified in-tree)

- `TGpJsObject` is a `TInterfacedObject`; `TGpJsValue.ObjectValue` holds an
  interface reference. Property values, scope bindings and call arguments
  therefore keep objects alive by refcount — and cycles leak forever.
- `TGpJsScope` and `TGpJsEnvironment` are plain `TObject`s. Scopes chain by a
  raw `FParent` pointer; `TGpJsEnvironment` owns (and frees) its scope.
  `TGpJsFunction` captures its scope (`FScope`), superclass constructor and
  home prototype by raw pointers.
- The evaluator keeps two immortal registries, `GExecEnvs` and
  `GStagedScopes`, freed only at unit finalization, because closures capture
  scopes by raw pointer and may outlive their creating call. This is
  documented in `Gp.Js.Evaluator` as "staged pending the 44.c GC".
- `TGpJsRealm` owns the global object/scope; its destructor frees only the
  global scope (the global object dies when that scope's binding drops).
- A probe program outside the repo (object `self` cycle + closure↔scope
  cycle through the Pascal API, all local references dropped) confirms the
  leak shape the runner (R3) would flag: `TGpJsObject x1`, `TGpJsScope x1`,
  `TGpJsFunction x1`, plus their ordered-map/list/dictionary containers.
- JS execution is effectively single-threaded: generator bodies run on their
  own thread (43.f.x) but the calling thread blocks in `next()` via event
  hand-off, so at most one thread executes JS at a time. Async functions
  have no execution contexts yet: `await` is the identity (43.f) until
  promises land in step 45.

### Firefox reference (read-only; algorithm-level borrowing only)

SpiderMonkey's collector (`firefox/js/src/gc/`, documented in
`firefox/js/src/doc/gc.md`) is precise, incremental, generational,
partially concurrent/parallel and compacting. The parts relevant here:

- **One nursery per runtime.** `GCRuntime` owns a single `Nursery`
  (`Nursery::collect`, `TenuringTracer` in `gc/Nursery.cpp` /
  `gc/Tenuring.cpp`): a minor GC traces roots, **copies** surviving nursery
  objects into the tenured heap (updating pointers), then clears/flips the
  nursery. There is no per-activation or per-job nursery.
- **Tenured heap partitioned by zone.** Each `Zone` (`gc/Zone.h`) owns its
  arena lists and can be collected independently; realms/compartments live
  inside zones.
- **Remembered set via the store buffer.** Post-write barriers on heap
  slots (`gc/Barrier.h`, `[SMDOC] GC Barriers`) record old→young stores
  into the `StoreBuffer` (`gc/StoreBuffer.h`), which a minor GC drains as
  extra roots instead of scanning the tenured heap.
- **Precise roots only.** Stack roots are explicit `Rooted<T>` handles
  traced per activation (`gc/RootMarking.cpp`); hazard analysis statically
  checks for unrooted pointers. No conservative stack scanning.
- **Major GC** is incremental marking (`gc/Marking.cpp`, `GCMarker`) with
  pre-barriers, then finalization and per-zone arena sweeping
  (`gc/Sweeping.cpp`), with rare compaction (`gc/Compacting.cpp`).
  Allocation is unified through `gc/Allocator.{h,cpp}`.

### Delphi constraints that rule out a literal port

- GC objects are Delphi heap objects referenced by raw pointers
  (`FPrototype`, `FScope`, `FSuperConstructor`, `FHomePrototype`, scope
  parents), interface references everywhere, and generator-thread state.
  A **moving/copying** nursery cannot update those safely, and compaction
  is likewise out.
- Pascal locals (managed records, registers, interface temps) cannot be
  enumerated precisely, so roots must be **explicitly registered** by the
  evaluator and by embedders — the `Rooted<T>` analogue, enforced by
  contract and tests rather than static analysis.
- `TGpArena`/`TGpPool<T>` (`Gp.Collections`, step 10) pool raw memory/free
  instances; they are not a tracing heap and are not reused as one here.

## Decision

### 1. Simplified model: precise, generational, non-moving, stop-the-world

Keep SpiderMonkey's generational insight — most allocations die young, so
collect the young generation often and cheaply; survivors are tenured;
old→young edges are remembered — and drop moving, incremental marking,
compaction and parallelism.

- **Heap per realm.** `TGpJsRealm` owns a `TGpJsGCHeap` (the zone analogue:
  realms are collected independently). It holds a **young pool** and one
  **common old pool** per realm. Pool entries are records
  `{Obj: IGpJsGCObject; Generation; MarkedEpoch; InRememberedSet; PoolId}`
  keyed by object identity. The pool holds one interface reference per
  record so objects stay allocated for tracing.
- **GC-managed types** implement `IGpJsGCObject` with `TraceChildren`
  (visit property values/getters/setters, prototype, scope bindings and
  parent, function scope/super/home edges, generator frame/args) and
  `ClearEdges` (drop all outgoing GC references without dereferencing raw
  edges). `TGpJsScope`/`TGpJsEnvironment` become interfaced classes
  (source-compatible for raw-pointer callers). Registration happens at
  creation choke points against the current heap (threadvar set by
  evaluator entry points, mirroring SpiderMonkey's runtime affinity);
  objects created with no current heap stay legacy refcount-only.
- **Roots are explicit and precise:** realm global scope/object; evaluator
  frame roots pushed for the duration of calls and block/iteration
  execution; suspended generator frames (a generator's execution env is
  traced from the generator object while it is reachable); remembered-set
  sources (minor GC only); and embedder pins. Holding a `TGpJsValue`
  across a collection point requires pinning (heap pin API / rooted-value
  helper) — the documented hazard contract, analogous to `Rooted<T>`.
- **Minor GC (`CollectYoung`):** mark from roots + remembered sources,
  following young edges (old objects are traversal stops except remembered
  sources, which are traced). Sweep unmarked young records: detach, then
  `ClearEdges`. Promote marked young records to the old pool (logical
  move — same Delphi address). Clear remembered set and marks.
- **Major GC (`CollectAll`):** mark the full graph from roots; sweep
  unmarked records in both pools; survivors end in the old pool.
- **Write barriers, choke-point only:** storing a young-pool reference
  into an old-pool object through `SetProperty`, the define operations,
  `TrySetPrototype`, scope `Define`/`Assign` adds the source to the
  remembered set. Young→young and old→old stores need none; construction
  of a fresh (young) object rarely barriers. This replaces
  SpiderMonkey's per-slot `HeapSlot` barriers.
- **Refcount interplay:** sweeping detaches the whole unreachable set
  first, then `ClearEdges` on each member (releasing internal interface
  edges so cycles collapse), then releases pool references. An object
  also held by an unpinned external reference survives as a detached
  zombie — accepted in v1 under the pin contract above, and covered by
  tests that pin what they hold.
- **Triggers:** an allocation counter checked at evaluator allocation
  choke points (minor GC over a threshold; major GC/manual
  `CollectAll` when the old pool grows past a growth threshold).
  Collection runs only on the thread currently executing JS for the
  realm (the generator hand-off already guarantees a single active JS
  thread); a heap lock serializes register/collect. No finalizers or
  resurrection in v1 (no `WeakRef`/`FinalizationRegistry` yet).

### 2. Per-async-function young pools: feasible later, not in v1

SpiderMonkey itself has one nursery per runtime, not per job/activation,
because the nursery is also a contiguous bump-allocation space
(semispace flip, `isInside` checks). A GeckoPas analogue is *possible* in
the non-moving design — records already carry a `PoolId`, minor GC could
be scoped per pool, and escape is handled by promotion/traversal — but:

- today there are no async execution contexts to own a pool (`await` is
  identity; promises/jobs are step 45);
- per-pool remembered sets plus cross-pool young→young escapes (async
  executions routinely store into shared closures/objects allocated by
  other executions) erode the benefit, since a pool's minor GC must still
  trace everything reachable from its roots through other pools;
- the common case that motivates it (many short-lived temporaries inside
  one async call) is already served by the per-realm young pool, which a
  minor GC collects without touching the old pool.

**Decision:** v1 ships one young pool per realm shared by all executions,
and one common old pool per realm. The `PoolId` seam and a
`CollectYoung(APoolId)` entry point are reserved so step 45 can add
per-job young pools behind the same API if profiling justifies it; that
would be an addendum to this ADR, not a redesign.

### 3. Rejected alternatives

- *Refcount + trial-deletion cycle collection:* a second, divergent
  algorithm; tracing is needed anyway for plain scopes/environments.
- *Arena-only (reclaim at realm death):* unbounded growth for long-lived
  realms; acceptable only as a test mode, already current behaviour.
- *Moving/copying nursery or handles:* unsafe/expensive with Delphi raw
  pointers and interface references (see Context); plan already chose
  tracing over handles.
- *Conservative stack scanning:* unreliable for managed Pascal locals and
  contrary to SpiderMonkey's precise model.

### Implementation phases (follow-ups, each test-gated)

1. **44.c.1** Heap type, registration, `TraceChildren`/`ClearEdges` on
   object/scope/function/environment, stop-the-world `CollectAll`,
   cycle-leak test green under R3 (the probe cycles above reclaimed).
2. **44.c.2** Young/old generations, remembered-set barriers at the
   choke points, promotion, allocation-counter triggers.
3. **44.c.3** Retire `GExecEnvs`/`GStagedScopes`: pool registration plus
   explicit frame/generator roots replace the immortal registries.
4. **44.c.4 (after step 45, optional)** Per-job young pools per §2.

## Verification already run

- Current suite green at commit `c691ed6` (402/402, R2 runner incl. R3
  leak reports and R4 no-Gecko scans). No `Gp.Js` GC exists yet; this ADR
  claims design only.
- Cycle probe (temporary program outside the repo, Pascal API only):
  object self-cycle and closure↔scope cycle, all local references dropped
  → FastMM reports leaked `TGpJsObject x1`, `TGpJsScope x1`,
  `TGpJsFunction x1` and their containers (exit 0; the R2 runner flags
  this as LEAK). These are exactly the shapes phase 44.c.1 must reclaim.
- Firefox reference read (no files modified, no code copied):
  `js/src/doc/gc.md` feature list; `gc/Nursery.h/.cpp` and
  `gc/Tenuring.{h,cpp}` (minor GC + `TenuringTracer`);
  `GCRuntime.h` (single nursery per runtime); `gc/Zone.h` (per-zone
  tenured arenas); `gc/Barrier.h`/`gc/StoreBuffer.h` (remembered set);
  `gc/Heap.h` (arena/free-span tenured allocation).

## Consequences

### Benefits

- Cycles (the 44.c problem statement) become collectable; the immortal
  evaluator registries can be retired; long-lived realms stop growing
  without bound.
- The design stays recognizably SpiderMonkey-shaped (generations,
  remembered set, precise roots, per-realm partitioning) while remaining
  implementable in Delphi: no moving, no stack scanning, no C++.

### Costs and risks

- **Root discipline is the main correctness risk.** A missed root or a
  missing write barrier can detach a live object. Mitigations: barriers
  only at a few choke points, evaluator-owned frame roots, pin contract
  for embedders, cycle/escape tests under R3 leak checking.
- Stop-the-world pauses; no incremental marking in v1 (acceptable at
  current engine scale; major GC frequency is bounded by thresholds).
- Scope/environment become interfaced classes; lifetime code in the
  evaluator (registries, realm teardown, generator threads) is touched
  in phase 44.c.3 and must keep the leak-free suite green throughout.
- The zombie-detach caveat for unpinned external references is a
  documented v1 limitation, not hidden: embedders pin across collection
  points (the `Rooted<T>` rule in Pascal form).
- No object has JS-visible finalizers until later steps; sweep-time
  `ClearEdges` runs no JS code, so collection cannot re-enter the
  evaluator (generator threads are resumed only outside collection).
