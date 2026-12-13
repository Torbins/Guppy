# ADR 0007: `TGpAttr` is a DOM `Attr` node class

## Status

Accepted (2026-12-13). Supersedes ADR-0005. Amends ADR-0006 (namespaced
attributes are now `Attr` nodes; its namespace rules are unchanged).

## Context

PLAN step W1 imports `Attr.webidl`, `NamedNodeMap.webidl` and `Element.webidl`,
which require `Attr` objects with `ownerElement`, a writable `value`,
`getAttributeNode`/`setAttributeNode`/`removeAttributeNode` (and NS forms),
`Document.createAttribute(NS)` and a live `NamedNodeMap`. ADR-0005 kept
`TGpAttr` a plain record and explicitly left a class for a later decision.
Delphi has no garbage collector, so a live `Attr` object needs an explicit
ownership rule.

## Decision

`TGpAttr = class(TGpNode)` with node kind `gpNodeAttribute`. The qualified
name is the node `Name`; `NamespaceURI`/`Prefix`/`LocalName` use the node
fields; the value lives in the node data slot and is read/written through
`Value` (not `Data`). `HasValue` keeps the valueless-vs-empty distinction.
`TGpAttrInit` (the old record shape) is plain attribute data for the parser
(`AssignAttributes`, `AppendMissingAttributes`) and snapshots
(`AttributeInits`).

Ownership:

- An attached `Attr` is owned by its `OwnerElement`; the element frees it.
- When an attribute is removed, the element frees the `Attr` unless it was
  **exposed** — handed out by a public API (`Attributes`,
  `AttributesNamedMap` items, `GetAttributeNode*`, `Set/RemoveAttributeNode*`
  results or arguments). An exposed removed `Attr` is kept detached in the
  element's retained list until the element is destroyed or the `Attr` is
  attached to some element (which takes ownership).
- `TGpAttr.Create*` / `Document.CreateAttribute*` results are caller-owned
  until attached. A node refused by an insertion API stays caller-owned.
- A reference to a detached `Attr` is valid only while its keeping element
  lives — the same rule as other nodes owned by a destroyed tree.

Behavior: setting `Value` on an attached `Attr` goes through the element
(`attributes` mutation record, invalidation). `SetAttributeNode` returns the
replaced `Attr` (detached) or nil; DOM exceptions are nil results
(`InUseAttributeError`, `NotFoundError`), no exceptions cross the API.
An `Attr` is never inserted as a child and never gets children
(`AppendChild`/`InsertBefore` return nil). `NamedNodeMap` is a live,
caller-owned view that must not outlive its element. Cloning an element
copies its attributes into new `Attr` objects; cloning an `Attr` yields a
detached caller-owned `Attr`.

## Consequences

- DOM `Attr`, `NamedNodeMap` and the `Element` attribute-node API are real.
- `Attributes` no longer returns copies: callers get live objects and must
  not free them; changing `Value` changes the element.
- Bounded retention: only exposed-and-removed `Attr`s are retained, freed
  with their element; engine-internal paths (`AttributeInits`, the parser,
  dataset) do not expose.
- Verification: `GpDomAttrTests` (replaces `GpDomAttrRecordTests`),
  `GpDomNamedNodeMapTests` (now live), `GpDom25eTests`, html5lib tree
  construction unchanged; full `tools/run-tests.ps1` incl. SafeMM passes.
