# ADR 0005: `TGpAttr` remains a record, not an `Attr` node

## Status

Superseded by ADR-0007 (2026-12-13): `TGpAttr` is now a DOM `Attr` node class.

## Context

Phase 3 step 25.c asks for either a DOM `Attr` node object (`ownerElement`, `value` setter) or an explicit record choice. `Gp.Dom` currently stores element attributes as `TArray<TGpAttr>` inside `TGpElement`; `TGpAttr` contains `Name`, `Value`, `HasValue`, `NamespaceURI`, `Prefix`, `LocalName`. Attribute mutations flow through `TGpElement.SetAttribute`, `RemoveAttribute`, class helpers, `style`, and HTML parsing. `TGpNamedNodeMap` is explicitly a snapshot, not a live map. Full DOM `Attr` nodes would require synchronization between per-element attribute arrays and live attribute node objects, `ownerElement`, `ownerDocument`, attribute `value`, `nodeValue`, `textContent`, child text synchronization, mutation records, invalidation, cloning, serialization, namespace fields, and ordering semantics.

## Decision

Keep **`TGpAttr` as a plain record**, not a `TGpNode` subclass.

- No `ownerElement`.
- No `value` setter on an `Attr` node; the element is the mutation owner. `TGpAttr.Value` is only a field on a returned or local record; it does not write back to an element.
- Attribute reads return records. `TGpElement.Attributes` returns a copy of the current records. `TGpNamedNodeMap` returns a snapshot copy. `GetAttribute` returns the current value or `''`; presence is checked with `HasAttribute`. `HasValue` preserves source/boolean-attribute serialization: `Value=''` + `HasValue=True` differs from a valueless attribute (`HasValue=False`, `Value=''`).
- Attribute changes are made with `TGpElement.SetAttribute(AName, AValue)`, `RemoveAttribute(AName)`, `SetAttributeNS`, `RemoveAttributeNS`, or helpers layered on those. These paths emit attribute mutation and invalidate live lists / render style caches as already wired; direct mutation of returned records has no element effect.
- Namespaced attr records and `GetAttributeNS` are implemented in step 25.e (ADR-0006). Live `Attr` child nodes, `ownerDocument`, `ownerElement`, `value`/`nodeValue` accessors on `Attr`, attribute-node cloning as live nodes, and attr-level mutation observation on a separate `Attr` object are not implemented.

## Consequences

- Simpler ownership: attributes are value data inside the owning element; no attribute/element reference cycles, no attr-node lifetime tracking, no dual-source-of-truth synchronization, no attr-node leaks.
- All value changes go through element mutation APIs, which preserves mutation serial bumps, `TGpMutationObserver` `attributes` records, HTML serialization state, and live-list invalidation. Downstream render invalidation is a separate concern.
- Consumers needing real DOM `Attr` nodes or attr `value` setters are outside current scope; they can add a `TGpAttrNode`/`TGpAttr` class in a later step or a superseding ADR.
- Verification: `GpDomAttrRecordTests` checks record shape, valueless vs empty value, returned-copy isolation, named-map snapshot behavior, and element-owned mutation; full `tools/run-tests.ps1`.
