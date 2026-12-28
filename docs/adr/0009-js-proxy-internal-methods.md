# ADR 0009: Dispatch JavaScript Proxy through object internal methods

Status: Accepted

## Context

Proxy has its own object identity. It can occur anywhere an ordinary object
can occur, including in a prototype chain or as a property receiver. Handling
traps only in the evaluator would bypass them in native builtins.

## Decision

Dispatch at the object layer through virtual, key-typed internal methods.
String convenience methods delegate to these entry points. Get and set take
the original receiver, and own-key collection returns one ordered list of
strings and symbols. Keep ordinary descriptor validation reusable for Proxy
invariant checks, without mutating the target.

A proxy retains its target and handler as GC-traced edges. Revocation clears
both edges; callability and constructibility are fixed at creation. Call and
construct dispatch are distinct, and construction carries an explicit
`newTarget`. Trap failures use the existing pending JavaScript throw channel.
Capture the target and handler before invoking user code so a trap that revokes
its proxy does not invalidate the operation already in progress.

## Consequences

JS-facing consumers must preserve pending throws instead of treating them as
missing properties or rejected writes. Internal slots are not forwarded to the
target. Array branding follows the target as required by `IsArray`.
