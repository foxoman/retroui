#!/usr/bin/env python3
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""A static function of a C or Objective-C file called above where it is written, and
nowhere declared before: Apple's clang stops there, and nothing here compiles Apple's files
(0.99.47's applyUnified: no app built on a Mac).

    python3 tools/corder.py            # every .m, .c and .h of src; exit code 1 when one is found
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent


def blank(s):
    """The text with comments, strings and character constants as spaces, its lines kept."""
    pat = re.compile(r'/\*.*?\*/|//[^\n]*|@?"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'', re.S)
    return pat.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)), s)


def check(path):
    s = blank(path.read_text(encoding="utf-8", errors="replace"))
    first = {}
    # (static, its type, its name, its parameters, then its body or a `;`: a declaration)
    for m in re.finditer(r"^static\s+[^;={}()]*?\b([A-Za-z_]\w*)\s*\([^;{}]*\)\s*(?:__attribute__\s*\(\(.*?\)\)\s*)?[;{]",
                         s, re.M):
        if m.group(1) != "__attribute__": first.setdefault(m.group(1), m.start(1))
    bad = []
    for name, at in first.items():
        m = re.search(r"(?<![\w.>])" + name + r"\s*\(", s[:at])
        if m: bad.append((s.count("\n", 0, m.start()) + 1, name, s.count("\n", 0, at) + 1))
    return sorted(bad)


failed = 0
for p in sorted(root.glob("src/**/*")):
    if p.suffix not in (".m", ".c", ".h", ".mm") or "vendor" in p.parts: continue
    for line, name, at in check(p):
        print(f"{p.relative_to(root)}:{line}: {name} is called here and written at {at}: declare it above")
        failed += 1
print("corder: every static function is declared before it is called" if not failed else f"corder: {failed}")
sys.exit(1 if failed else 0)
