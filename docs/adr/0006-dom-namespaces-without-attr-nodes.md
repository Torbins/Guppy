# ADR 0006: DOM namespaces without live attribute nodes

## Status

Accepted.

## Context

Phase 3 step 25.e requires `namespaceURI`, `createElementNS`, and `getAttributeNS`. ADR-0005 keeps attributes as value records rather than `Attr` nodes and explicitly permits namespace attributes with a new decision.

## Decision

- Add `NamespaceURI`, `Prefix`, and `LocalName` to `TGpAttr`; `Name` remains the qualified name. `NamespaceURI=''` means no namespace. Attribute identity for `isEqualNode` is namespace + local name + value, ignoring prefix; matching is order-insensitive.
- Add read-only `NamespaceURI`, `Prefix`, and `LocalName` to `TGpNode`. `CreateElement` retains its existing no-namespace behavior. `TGpDocument.CreateElementNS(ANamespaceURI, AQualifiedName)` creates an element in a namespace, preserves qualified-name case, and splits an optional single colon into prefix/local name. It does not infer XHTML, SVG, or MathML namespaces for HTML parsing.
- Add `HasAttributeNS`, `GetAttributeNS`, `SetAttributeNS`, and `RemoveAttributeNS`. `GetAttributeNS(ANamespaceURI, ALocalName)` matches namespace + local name; local-name matching is case-sensitive. `SetAttributeNS` takes a qualified name and renames an existing namespace + local-name match's prefix. Both `GetAttributeNS` out-value and string-returning forms are provided; the out-value form distinguishes absent from explicitly empty.
- Ordinary `SetAttribute` creates no-namespace attributes and retains its existing name matching. Namespaced attributes are not live `Attr` child nodes.
- Preserve namespace fields through cloning and attr copies.

## Consequences

- No WHATWG qualified-name or namespace/prefix validation, namespace declaration synthesis, named-map NS extensions, CSS namespace matching, `getElementsByTagNameNS`, namespace-aware mutation fields, or HTML foreign-content adjustments are implied. Those require later work.
- Serialization emits the stored qualified name but does not synthesize `xmlns` declarations.
- Verification: `GpDom25eTests`, plus `GpDomAttrRecordTests`, `GpDom25dTests`, `GpDomMutation*Tests`, `GpDomSerializationTests`, and `GpDomTemplateCloneSerializeTests`; full `tools/run-tests.ps1`.
