#!/usr/bin/env python3
"""The copies Nim makes for closures (0.99.59). A proc that hands a closure to `parallelRows`, or has a proc of its
own inside that reads one of its parameters, keeps that parameter in the closure's environment -- and Nim copies it
there: a whole picture for a filter, a whole file for each tile of a raw photo, all the letters of a page for each
letter asked of. Nothing in the source shows it; the generated C does. This reads it: every proc of the kit that
copies a list, an object or a file's bytes it was given into an environment is named, unless its closure outlives
the call (KEPT below) and needs its own.

The cure is one line at the proc's start, a cursor -- the same data, not counted, not copied:
    let src {.cursor.} = src
(for a closure that runs before the proc returns, and only then).

    python3 tools/closurecopies.py                    examples/photo.nim, gallery, navigator, mail: ends with 1 on one
    python3 tools/closurecopies.py examples/tasks.nim tests/test_pdf.nim
    python3 tools/closurecopies.py --cache build/nc   a nimcache there is

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import collections
import glob
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROGRAMS = ["examples/photo.nim", "examples/gallery.nim", "examples/navigator.nim", "examples/mail.nim"]
# (what a closure given back, or run later, keeps for itself)
KEPT = {("photofx", "cubeFn"), ("photofx", "shear"), ("photofx", "lookFn"), ("photolooks", "controlPoints"),
        ("photoartistic", "displace"), ("photoblurs", "lensBlur"), ("photoblurs", "shapeBlur"), ("photomore", "flame"),
        ("photorelight", "relight"), ("photostyles", "strokePlane"), ("memwatch", "askPartsSample"),
        ("aivector", "startVector"), ("aichat", "commandTool"), ("jobs", "fetch"), ("undo", "record"),
        ("view3d", "applyChannel"), ("devicemodel", "deviceFetch")}
# (small ones, once a call: a calendar's look, a few points)
SMALL = {("calendarmaker", "addCalendarPage"), ("assetstore", "parseIconify"), ("photoshapes", "strokeEdges"),
         ("photoshapes", "expanded"), ("photopaint", "gradientFill"), ("platform", "androidFontsIn"), ("ttf", "stemFits"),
         ("personal", "addOccurrences"), ("photo", "applyGap"), ("textengine", "addMemo")}
BYTES = {"data", "body", "bytes", "buf", "src", "s", "text"}       # (a string by such a name is a file's)


def found(cache):
    files = [f for f in glob.glob(os.path.join(cache, "*.c")) if re.search(r"retroui@s\w+(@s\w+)?\.nim\.c$", f)]
    text = {f: open(f, errors="replace").read() for f in files}
    kinds = {}
    for t in text.values():
        for m in re.finditer(r"\(void, (eqcopy\w+)\)\((\w+)(\**) dest_p0", t):
            kinds[m.group(1)] = (m.group(2), m.group(3))
    out = collections.defaultdict(set)
    for f, t in text.items():
        module, proc = re.search(r"@s(\w+)\.nim\.c$", f).group(1), None
        for line in t.split("\n"):
            m = re.match(r"^(?:static |N_LIB_PRIVATE |inline )*N_\w+\([^,]*, (\w+)\)\(", line)
            if m and not line.rstrip().endswith(";"):
                proc = re.sub(r"_u\d+__.*", "", m.group(1))
            m = re.search(r"(eqcopy\w+)\(\(*&\(\*colonenv\w*\)\.(\w+?)_\d+\)*, (\w+)_p\d+\)", line)
            # (the parameter itself, under its own name: a `var o = src` is a copy its author wrote)
            if not m or not proc or m.group(2) != m.group(3):
                continue
            kind, star = kinds.get(m.group(1), ("?", ""))
            if star == "**" or not (kind.startswith(("tySequence", "tyObject", "tyTuple")) or
                                    kind.startswith("NimStringV2") and m.group(3) in BYTES):
                continue
            out[(module, proc)].add(m.group(3))
    return out


def main():
    args, caches = sys.argv[1:], []
    while "--cache" in args:
        i = args.index("--cache")
        caches.append(args[i + 1])
        del args[i:i + 2]
    out = collections.defaultdict(set)
    with tempfile.TemporaryDirectory() as tmp:
        for p in args or ([] if caches else PROGRAMS):
            d = os.path.join(tmp, os.path.basename(p))
            r = subprocess.run(["nim", "c", "-d:release", "-d:ssl", "--hints:off", "--warnings:off", "--compileOnly", "--path:src",
                                "--nimcache:" + d, p], cwd=ROOT, capture_output=True, text=True)
            if r.returncode:
                print(p + " does not compile:\n" + (r.stdout + r.stderr)[-2000:])
                return 2
            caches.append(d)
        for c in caches:
            for k, v in found(c).items():
                out[k] |= v
    bad = {k: v for k, v in out.items() if k not in KEPT and k not in SMALL}
    for (module, proc), names in sorted(bad.items()):
        print("%s.nim: %s copies %s for a closure at every call" % (module, proc, ", ".join(sorted(names))))
    print("closure copies: %d to mend (%d kept on purpose)" % (len(bad), len(out) - len(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
