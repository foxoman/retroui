#!/usr/bin/env python3
"""Checks that the kit's modules can all be imported together by one app.

Every module the docs tell an app to import (`retroui/x` named in the README,
docs/, llms.txt, the skill or BUILDING.md), with `import retroui`, is put in
one program; `nim jsondoc --project` lists what each exports; a type, a
constant or a variable exported under the same name by two modules is a
clash: an app that imports both and names it gets "ambiguous identifier".
Procs and enum values are left out (Nim tells them apart by their types).

    python3 tools/namescheck.py

Exit code: 0 when no two modules export the same name.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import collections
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = ["README.md", "llms.txt", "BUILDING.md", os.path.join("skills", "retroui", "SKILL.md")] + \
       sorted(glob.glob(os.path.join("skills", "retroui", "references", "*.md"))) + \
       sorted(glob.glob(os.path.join("docs", "*.md"))) + \
       sorted(glob.glob(os.path.join("docs", "manual", "*.md")))
NOT_APP = {"uirelays"}        # (the drivers' own: not imported by apps as one module)


def modules():
    found = set()
    for p in DOCS:
        path = os.path.join(ROOT, p)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            for m in re.findall(r"retroui/([a-z0-9_]+)", f.read()):
                if m not in NOT_APP and os.path.exists(os.path.join(ROOT, "src", "retroui", m + ".nim")):
                    found.add(m)
    # (0.99.47: the map of the modules -- docs/modules.md -- names them without the "retroui/")
    with open(os.path.join(ROOT, "docs", "modules.md"), encoding="utf-8") as f:
        for m in re.findall(r"`([a-z0-9_]+)`", f.read().split("## Building and the GPU")[0]):
            if os.path.exists(os.path.join(ROOT, "src", "retroui", m + ".nim")):
                found.add(m)
    return sorted(found)


def main():
    mods = modules()
    prog = os.path.join(ROOT, "src", "zz_namescheck.nim")
    with open(prog, "w") as f:
        f.write("import retroui\nimport retroui/[%s]\n" % ", ".join(mods))
    out = tempfile.mkdtemp(prefix="namescheck-")
    try:
        r = subprocess.run(["nim", "check", "--hints:off", "--warnings:off", "-d:ssl", prog],
                           cwd=ROOT, capture_output=True, text=True)
        if r.returncode != 0:
            print(r.stdout[-2000:], r.stderr[-2000:])
            print("namescheck: the modules do not build together")
            shutil.rmtree(out, ignore_errors=True)
            return 1
        # (the API of each, as JSON; some modules' doc build takes other `when` branches and
        # complains, but writes their JSON all the same)
        subprocess.run(["nim", "jsondoc", "--hints:off", "--warnings:off", "-d:ssl", "--project",
                        "--outdir:" + out, prog], cwd=ROOT, capture_output=True, text=True)
    finally:
        os.remove(prog)
    defs = collections.defaultdict(set)
    kinds = {}
    for p in glob.glob(os.path.join(out, "**", "*.json"), recursive=True):
        m = os.path.relpath(p, out)[:-5]
        if m in ("theindex", "zz_namescheck"):
            continue
        try:
            with open(p, encoding="utf-8", errors="replace") as f:
                d = json.load(f)
        except ValueError:
            continue
        for e in d.get("entries", []):
            # (a deprecated name kept for a release while apps move to the new one: not counted)
            if "deprecated" in e.get("code", ""):
                continue
            if e.get("type") in ("skType", "skConst", "skVar", "skLet"):
                defs[e["name"]].add(m)
                kinds[e["name"]] = e["type"][2:].lower()
    shutil.rmtree(out, ignore_errors=True)
    clashes = {n: ms for n, ms in defs.items() if len(ms) > 1}
    for n in sorted(clashes):
        print("  %s (%s): %s" % (n, kinds[n], ", ".join(sorted(clashes[n]))))
    print("namescheck: %d modules imported together, %d names in two of them"
          % (len(mods) + 1, len(clashes)))
    return 1 if clashes else 0


if __name__ == "__main__":
    sys.exit(main())
