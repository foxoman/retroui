#!/usr/bin/env python3
"""Every exported routine of the kit says what it does: a `##` doc comment under its signature
(or on it). Lists those that have none and ends with 1 when there are any.

  python3 tools/exportdocs.py            (src/retroui and src/retroui.nim; uirelays is its own)
  python3 tools/exportdocs.py --list     (each one, file:line name)

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DECL = re.compile(r"^(proc|func|template|macro|iterator|method|converter)\s+`?([A-Za-z_][\w]*)`?\*")


def files():
    yield os.path.join(ROOT, "src", "retroui.nim")
    base = os.path.join(ROOT, "src", "retroui")
    for d, subs, fs in os.walk(base):
        if os.path.relpath(d, base).split(os.sep)[0] == "uirelays":
            continue
        for f in sorted(fs):
            if f.endswith(".nim"):
                yield os.path.join(d, f)


def undocumented(path):
    lines = open(path, encoding="utf-8").read().split("\n")
    out = []
    for i, l in enumerate(lines):
        m = DECL.match(l)
        if not m:
            continue
        # the signature runs on to the line that ends in "=" outside its parentheses (a body), or
        # to a forward declaration
        j = i
        depth = 0
        while True:
            depth += lines[j].count("(") - lines[j].count(")")
            ends = lines[j].rstrip().endswith("=") and depth <= 0
            if ends or lines[j].rstrip().endswith(".}") or "##" in lines[j] or j - i >= 8 or \
                    j >= len(lines) - 1 or lines[j + 1].strip() == "" or \
                    not lines[j + 1].startswith((" ", "\t")):
                break
            j += 1
        if "##" in "\n".join(lines[i:j + 1]):
            continue
        if not lines[j].rstrip().endswith("="):
            continue  # (a forward declaration, or one-line: its doc is with its body)
        k = j + 1
        while k < len(lines) and lines[k].strip() == "":
            k += 1
        if k < len(lines) and lines[k].lstrip().startswith("##"):
            continue
        # a one-line body (`= expr`) with its doc under it
        if "=" in lines[j] and not lines[j].rstrip().endswith("=") and k < len(lines) and \
                lines[k].lstrip().startswith("##"):
            continue
        out.append((i + 1, m.group(2)))
    return out


def main():
    found = []
    for p in files():
        for line, name in undocumented(p):
            found.append((os.path.relpath(p, ROOT), line, name))
    if "--list" in sys.argv:
        for f, l, n in found:
            print("%s:%d %s" % (f, l, n))
    print("exportdocs: %d exported routines with no doc comment" % len(found))
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()
