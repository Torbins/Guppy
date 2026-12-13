# ADR 0006: DOM namespaces without live attribute nodes

## Status

Accepted; amended by ADR-0007 (2026-12-13): attributes are now `Attr` nodes, namespace rules unchanged.

## Context

Phase 3 step 25.e requires `namespaceURI`, `createElementNS`, and `getAttributeNS`. ADR-0005 keeps attributes as value records rather than `Attr` nodes and explicitly permits namespace attributes with a new decision.

## Decision

- Add `NamespaceURI`, `Prefix`, and `LocalName` to `TGpAttr`; `Name` remains the qualified name. `NamespaceURI=''` means no namespace. Attribute identity for `isEqualNode` is namespace + local name + value, ignoring prefix; matching is order-insensitive.
- Add read-only `NamespaceURI`, `Prefix`, and `LocalName` to `TGpNode`. `CreateElement` retains its existing no-namespace behavior. `TGpDocument.CreateElementNS(ANamespaceURI, AQualifiedName)` creates an element in a namespace, preserves qualified-name case, and splits an optional single colon into prefix/local name. HTML parsing namespaces and foreign-content adjustments are layered on in step 23.f.
- Add `HasAttributeNS`, `GetAttributeNS`, `SetAttributeNS`, and `RemoveAttributeNS`. `GetAttributeNS(ANamespaceURI, ALocalName)` matches namespace + local name; local-name matching is case-sensitive. `SetAttributeNS` takes a qualified name and renames an existing namespace + local-name match's prefix. Both `GetAttributeNS` out-value and string-returning forms are provided; the out-value form distinguishes absent from explicitly empty.
- Ordinary `SetAttribute` creates no-namespace attributes. Name matching is case-insensitive in HTML but case-sensitive in foreign content; source case is preserved for foreign attrs. Namespaced attributes are not live `Attr` child nodes.
- Preserve namespace fields through cloning and attr copies.

## Consequences

- No WHATWG qualified-name or namespace/prefix validation, namespace declaration synthesis, named-map NS extensions, CSS namespace matching, `getElementsByTagNameNS`, or namespace-aware mutation fields are implied. Those require later work. Step 23.f implements HTML foreign-content namespaces + tag/attr adjustments.
- Serialization emits the stored qualified name but does not synthesize `xmlns` declarations.
- Verification: `GpDom25eTests`, plus `GpDomAttrRecordTests`, `GpDom25dTests`, `GpDomMutation*Tests`, `GpDomSerializationTests`, and `GpDomTemplateCloneSerializeTests`; full `tools/run-tests.ps1`.
