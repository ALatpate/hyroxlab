#!/usr/bin/env python3
"""Reads the linker's map of the app and says whose calculations are in it: the Blood engine's, or the stand-ins.

    Tools/luma_engine_linked.py <folder to look for the map in>

It tells, and never fails the build: the app asks the engine itself when it starts, and works everything out in Swift
when it is not there. Each package has a map of its own, with the stand-ins in it; only the app's is read.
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
        text = p.read_text(errors="replace")
        path = re.search(r"^# Path: (.+)$", text, re.M)
        if not path or not re.search(r"\.app/[^/]+$", path[1].strip()):
            continue
        found = owners(text)
        engine = [s for s, f in found.items() if "libluma_engine" in f]
        print(f"{p.name}: {len(found)} calculations in the app, {len(engine)} of them from the Blood engine")
        if "luma_engine_version" in engine and len(engine) == len(found):
            return 0
        for s in sorted(found):
            if s not in engine:
                print(f"  {s}: {found[s]}")
        print("::warning::the app holds stand-ins: it works everything out in Swift")
        return 0
    print("::warning::no linker map of the app was found")
    return 0


if __name__ == "__main__":
    sys.exit(main())
