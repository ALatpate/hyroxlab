#!/usr/bin/env python3
"""Reads the linker's map of the app and says whose calculations are in it: the Blood engine's, or the stand-ins.

    Tools/luma_engine_linked.py <folder to look for the map in>

Fails only when the map shows that the stand-ins were taken although the engine was there. A map that is missing or
is written another way is said and let pass: the app asks the engine itself when it starts, and does without it.
"""
import pathlib
import re
import sys


def owners(text):
    """{symbol: object file} for the engine's functions that are live in the app."""
    files = {m[1]: m[2] for m in re.finditer(r"^\[\s*(\d+)\] (.+)$", text, re.M)}
    live = text.split("# Dead Stripped Symbols:")[0].split("# Symbols:")[-1]
    return {m[2]: files.get(m[1], "?") for m in re.finditer(r"^0x\S+\s+0x\S+\s+\[\s*(\d+)\] _(luma_[a-z0-9_]+)$", live, re.M)}


def main():
    for p in pathlib.Path(sys.argv[1]).rglob("*LinkMap*.txt"):
        found = owners(p.read_text(errors="replace"))
        if "luma_engine_version" not in found:
            continue
        engine = [s for s, f in found.items() if "libluma_engine" in f]
        print(f"{p.name}: {len(found)} calculations in the app, {len(engine)} of them from the Blood engine")
        if "luma_engine_version" in engine and len(engine) == len(found):
            return 0
        others = sorted(s for s in found if s not in engine)
        print(f"::error::not from the engine: {', '.join(others[:8])}")
        return 1
    print("::warning::no linker map names the engine; Settings, Data check in the app says which one is at work")
    return 0


if __name__ == "__main__":
    sys.exit(main())
