#!/usr/bin/env python3
"""Writes the C face of the Blood engine from its exports: the header LumaCore calls through, and the stand-ins
used where the engine is not linked in.

    Tools/luma_engine_header.py            write both files
    Tools/luma_engine_header.py --check    fail when either is not what the exports say
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Packages/LumaCore/Sources/CLumaEngine"
TYPES = {"f64": "double", "f32": "float", "i32": "int32_t", "u64": "uint64_t", None: "void"}


def exports():
    for path in sorted((ROOT / "Engine/blood").glob("*.blood")):
        for m in re.finditer(r'@export\("(\w+)"\)\npub fn \w+\((.*?)\)(?: -> (\w+))? \{', path.read_text()):
            yield m.groups()


def declared(name, args, ret):
    out = []
    for p in filter(None, args.split(", ")):
        changes, p = p.startswith("mut "), p.removeprefix("mut ")
        n, t = p.split(": ")
        n = n.rstrip("_")
        if t.startswith("["):
            out += [f"{'' if changes else 'const '}{TYPES[t[1:-1]]} *{n}", f"size_t {n}_count"]
        else:
            out.append(f"{TYPES[t]} {n}")
    return f"{TYPES[ret]} {name}({', '.join(out) or 'void'})"


def files():
    by = "Written by Tools/luma_engine_header.py."
    head = [f"// The calculations of the Blood engine (`Engine/blood`), as C sees them. {by}", "#pragma once",
            "#include <stddef.h>", "#include <stdint.h>", ""]
    body = ["// Stand-ins for when the engine is not linked in: `luma_engine_version` answers 0, so LumaCore does not use it",
            f"// and none of the others is called. A linked engine takes their place. {by}",
            '#include "luma_engine.h"', "#define STAND_IN __attribute__((weak))", ""]
    for name, args, ret in exports():
        d = declared(name, args, ret)
        head.append(d + ";")
        body.append(f"STAND_IN {d} {{ return 0; }}" if ret else f"STAND_IN {d} {{}}")
    head += ["", "/// What stopped the last call on this thread, or 0. A call that was stopped answers 0.",
             "uint32_t blood_last_trap_code(void);"]
    body.append("STAND_IN uint32_t blood_last_trap_code(void) { return 0; }")
    return {OUT / "include/luma_engine.h": "\n".join(head) + "\n", OUT / "stand_in.c": "\n".join(body) + "\n"}


def main():
    stale = [p for p, text in files().items() if not p.exists() or p.read_text() != text]
    if "--check" in sys.argv:
        for p in stale:
            print(f"{p.relative_to(ROOT)} is not what the engine exports: run Tools/luma_engine_header.py")
        return 1 if stale else 0
    for p, text in files().items():
        p.write_text(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
