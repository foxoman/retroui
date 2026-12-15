#!/usr/bin/env python3
"""Each control's cost (0.99.27): every example of the guide (tools/shots.nim, SHOTS_COST) drawn in
its own window -- 60 frames that change nothing, then 20 drawn whole -- and the slowest said: the
own work a frame while nothing on it changes (what a control costs while something else on the
page moves), the view alone, a frame drawn whole, the allocations a frame.

    python3 tools/controlcost.py               (the 15 slowest of each)
    python3 tools/controlcost.py --top 30
    python3 tools/controlcost.py --only button,combo,grid

Headless (the shots tool's own driver): no screen needed. The table goes to the standard output
and to build/controlcost.tsv. Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net --
sultan@foxoman.net
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def arg(name, default):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return default


def main():
    top = int(arg("--top", "15"))
    only = arg("--only", "")
    out = os.path.join(ROOT, "build", "controlcost")
    os.makedirs(out, exist_ok=True)
    exe = os.path.join(out, "shots-cost")
    subprocess.run(["nim", "c", "--hints:off", "--warnings:off", "-d:release", "-d:nimAllocStats",
                    "--nimcache:" + os.path.join(out, "cache"), "-o:" + exe,
                    os.path.join(ROOT, "tools", "shots.nim")], check=True, cwd=ROOT)
    tsv = os.path.join(ROOT, "build", "controlcost.tsv")
    env = dict(os.environ, SHOTS_COST=tsv)
    if only:
        env["SHOTS_ONLY"] = only
    subprocess.run([exe], check=True, cwd=ROOT, env=env)
    rows = [l.rstrip("\n").split("\t") for l in open(tsv)][1:]
    rows = [(r[0], int(r[1]), int(r[2]), float(r[3]), float(r[4]), float(r[5]), float(r[6])) for r in rows]

    def table(title, key, unit):
        print("\n" + title)
        print("| Example | Window | At rest | The view | Drawn whole | Allocations a frame |")
        print("|---|---|---|---|---|---|")
        for r in sorted(rows, key=key, reverse=True)[:top]:
            print("| %s | %dx%d | %.0f us | %.0f us | %.0f us | %.2f |" % (r[0], r[1], r[2], r[3], r[4], r[5], r[6]))

    table("The slowest at rest (each frame while something else moves)", lambda r: r[3], "us")
    table("The slowest drawn whole", lambda r: r[5], "us")
    alloc = [r for r in rows if r[6] >= 0.5]
    print("\n%d of %d examples allocate at rest (half an allocation a frame or more)" % (len(alloc), len(rows)))
    for r in sorted(alloc, key=lambda r: r[6], reverse=True)[:top]:
        print("  %s: %.2f a frame" % (r[0], r[6]))


if __name__ == "__main__":
    main()
