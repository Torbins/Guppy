#!/usr/bin/env python3
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

"""Generate ECMAScript RegExp property tables from ICU's preparsed UCD."""

import argparse
from collections import defaultdict
from pathlib import Path


# ECMA-262's binary properties of code points, using the UCD short names.
BINARY = frozenset("""
AHex Alpha Bidi_C Bidi_M CI Cased CWCF CWCM CWL CWKCF CWT CWU Dash
DI Dep Dia EBase EComp EMod EPres Emoji ExtPict Ext Gr_Base Gr_Ext
Hex IDC IDS Ideo IDSB IDST Join_C LOE Lower Math NChar Pat_Syn Pat_WS
QMark Radical RI STerm SD Term UIdeo Upper VS WSpace XIDC XIDS
""".split())


def bounds(field):
    first, _, last = field.partition("..")
    return int(first, 16), int(last or first, 16)


def apply(base, fields):
    properties = base.copy()
    for field in fields:
        key, equals, value = field.partition("=")
        if key in {"gc", "sc", "scx"}:
            properties[key] = value
        elif not equals:
            if key in BINARY:
                properties[key] = True
            elif key.startswith("-") and key[1:] in BINARY:
                properties.pop(key[1:], None)
    return properties


def property_ranges(source):
    aliases = {}
    ranges = defaultdict(list)
    defaults = {}
    block = {}
    position = 0
    block_end = -1

    def add(key, first, last):
        entries = ranges[key]
        if entries and entries[-1][1] + 1 == first:
            entries[-1] = entries[-1][0], last
        else:
            entries.append((first, last))

    def emit(first, last, properties):
        if first > last:
            return
        category = properties["gc"]
        script = properties["sc"]
        extensions = properties["scx"]
        add("gc=" + category, first, last)
        add("gc=" + category[0], first, last)
        if category in {"Lu", "Ll", "Lt"}:
            add("gc=LC", first, last)
        if category != "Cn":
            add("Assigned", first, last)
        add("sc=" + script, first, last)
        for extension in [script] if extensions == "<script>" else extensions.split():
            add("scx=" + extension, first, last)
        for key in properties.keys() & BINARY:
            add(key, first, last)

    def emit_gap(end):
        # Block defaults cover assigned points not explicitly listed in ppucd.
        emit(position, min(end, block_end), block)
        emit(max(position, block_end + 1), end, defaults)

    version = None
    for line in source.read_text(encoding="utf-8").splitlines():
        kind, *fields = line.split(";")
        if kind == "ucd":
            version = fields[0]
        elif kind == "property" and fields[0] == "Binary" and fields[1] in BINARY:
            for name in fields[1:]:
                if name:
                    aliases[name] = fields[1]
        elif kind == "value" and fields[0] in {"gc", "sc"}:
            category, key, *names = fields
            for name in [key, *names]:
                if category == "gc":
                    aliases[name] = "gc=" + key
                    aliases["gc=" + name] = "gc=" + key
                    aliases["General_Category=" + name] = "gc=" + key
                else:
                    for short, long in [("sc", "Script"), ("scx", "Script_Extensions")]:
                        aliases[short + "=" + name] = short + "=" + key
                        aliases[long + "=" + name] = short + "=" + key
        elif kind == "defaults":
            defaults = apply({}, fields[1:])
        elif kind in {"block", "cp", "unassigned"}:
            first, last = bounds(fields[0])
            assert position <= first, line
            emit_gap(first - 1)
            if kind == "block":
                position = first
                block_end = last
                block = apply(defaults, fields[1:])
            else:
                base = block if kind == "cp" and first <= block_end else defaults
                emit(first, last, apply(base, fields[1:]))
                position = last + 1
    emit_gap(0x10FFFF)
    if version != "17.0.0":
        raise ValueError(f"expected Unicode 17.0.0, found {version}")
    for name in ["Any", "ASCII", "Assigned"]:
        aliases[name] = name
    ranges["Any"] = [(0, 0x10FFFF)]
    ranges["ASCII"] = [(0, 0x7F)]
    return version, aliases, ranges


def case_equivalents(source):
    groups = defaultdict(set)
    for line in source.read_text(encoding="utf-8").splitlines():
        fields = line.split("#", 1)[0].strip().split(";")
        if len(fields) < 3 or fields[1].strip() not in {"C", "S"}:
            continue
        cp, canonical = int(fields[0], 16), int(fields[2], 16)
        groups[canonical].update((cp, canonical))
    return {cp: sorted(group - {cp}) for group in groups.values() for cp in group}


def generate(source, destination, script_destination=None):
    version, aliases, ranges = property_ranges(source / "ppucd.txt")
    if script_destination is not None:
        scripts = sorted(
            (first, last, tag)
            for key, entries in ranges.items()
            if key.startswith("sc=") and (tag := key[3:]) not in {"Zyyy", "Zinh", "Zzzz"}
            for first, last in entries
        )
        with script_destination.open("w", encoding="utf-8", newline="\n") as output:
            output.write(f"{{ Generated from Unicode {version}; see NOTICE. }}\nconst\n")
            output.write(f"  UnicodeScripts: array[0..{len(scripts) - 1}] of TUnicodeScriptRange = (\n")
            output.write(",\n".join(
                f"    (First: ${first:X}; Last: ${last:X}; Tag: ${tag.encode('ascii').hex().upper()}) {{ {tag} }}"
                for first, last, tag in scripts
            ))
            output.write(");\n")
    folds = case_equivalents(source / "CaseFolding.txt")
    offsets = {}
    flattened = []
    for key in sorted(set(aliases.values())):
        offsets[key] = len(flattened), len(ranges[key])
        flattened.extend(ranges[key])
    fold_entries = []
    fold_points = []
    for cp, equivalents in sorted(folds.items()):
        fold_entries.append((cp, len(fold_points), len(equivalents)))
        fold_points.extend(equivalents)
    with destination.open("w", encoding="utf-8", newline="\n") as output:
        output.write(f"{{ Generated from Unicode {version}; see NOTICE. }}\nconst\n")

        def array(name, pascal_type, items):
            output.write(f"  {name}: array[0..{len(items) - 1}] of {pascal_type} = (\n")
            output.write(",\n".join("    " + item for item in items))
            output.write(");\n")

        array("UnicodePropertyRanges", "TUnicodePropertyRange",
              [f"(First: ${first:X}; Last: ${last:X})" for first, last in flattened])
        array("UnicodePropertyAliases", "TUnicodePropertyAlias", [
            f"(Name: '{name}'; Offset: {offsets[key][0]}; Count: {offsets[key][1]})"
            for name, key in sorted(aliases.items())
        ])
        array("UnicodeCaseEquivalents", "TUnicodeCaseEquivalent", [
            f"(CodePoint: ${cp:X}; Offset: {offset}; Count: {count})"
            for cp, offset, count in fold_entries
        ])
        array("UnicodeCasePoints", "Integer", [f"${cp:X}" for cp in fold_points])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("unidata", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--script-destination", type=Path)
    args = parser.parse_args()
    generate(args.unidata, args.destination, args.script_destination)
