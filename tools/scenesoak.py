#!/usr/bin/env python3
"""Memory that keeps growing, caught (0.99.26): tools/bench.nim's scenes run for a while each --
RETRO_BENCH_SOAK -- drawn by the processor and by the GPU's APIs asked for, the memory read every
5 seconds, and how fast its floor rose after the first third of the time (the least of the middle
third against the least of the last: pictures that come and go swing above it, a leak lifts it).
A scene that grew faster than the limit fails the run: Dial's tablet grew 7.8 MB a minute.
Beside tools/soak.sh -- each app an hour under random input, nightly, on the CPU --, this is for
every push: the kit's own scenes, a few minutes each, Vulkan's too.

    python3 tools/scenesoak.py                   (feed, messages, lottie; 180 s each; cpu and vulkan)
    python3 tools/scenesoak.py --seconds 300 --scenes feed,glass --apis cpu,gl,vulkan
    python3 tools/scenesoak.py --limit 512       (KB a minute; 1024 by default)

Linux (Xvfb when there is no screen) for now. The table goes to the standard output and, in a
GitHub run, to its summary. Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net --
sultan@foxoman.net
"""
import json, os, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench  # (its build, its screen, its runs)


def arg(name, default):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return default


def main():
    seconds = int(arg("--seconds", "180"))
    scenes = arg("--scenes", "feed,messages,lottie").split(",")
    apis = arg("--apis", "cpu,vulkan").split(",")
    limit = float(arg("--limit", "1024"))
    os.makedirs(bench.OUT, exist_ok=True)
    exe = bench.exe_name("bench-soak")
    bench.build(bench.ROOT, exe)
    env = dict(os.environ)
    xvfb = bench.screen(env)
    rows = ["| Scene | Drawn by | At the start | At the end | Its floor rose | |",
            "|---|---|---|---|---|---|"]
    bad = []
    try:
        for api in apis:
            e = dict(env, RETRO_BENCH_SOAK=str(seconds))
            if api != "cpu":
                e.update(RETRO_GPU="1", RETRO_GPU_API=api)
            for s in scenes:
                ee = dict(e, RETRO_BENCH=s, RETRO_BENCH_OUT="", RETRO_BENCH_REST="300")
                try:
                    p = subprocess.run([exe], env=ee, capture_output=True, text=True,
                                       timeout=seconds + 120)
                    line = [l for l in p.stdout.splitlines() if l.startswith("{")]
                    r = json.loads(line[-1]) if line else None
                except subprocess.TimeoutExpired:
                    r = None
                if not r or "growthKbPerMinute" not in r:
                    rows.append("| %s | %s | | | no result | |" % (s, api))
                    bad.append("%s on %s: no result" % (s, api))
                    continue
                kb = r["soakKb"]
                g = r["growthKbPerMinute"]
                mark = "grows" if g > limit else ""
                if mark:
                    bad.append("%s on %s: %.0f KB a minute (the limit %.0f)" % (s, api, g, limit))
                rows.append("| %s | %s | %.1f MB | %.1f MB | %+.0f KB a minute | %s |" %
                            (s, r.get("renderer", api), kb[0] / 1024, kb[-1] / 1024, g, mark))
                print(rows[-1], flush=True)
    finally:
        if xvfb:
            xvfb.terminate()
    table = "\n".join(rows)
    print(table)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write("## Memory over %d s a scene\n\n%s\n\n" % (seconds, table))
    if bad:
        print("scenesoak: " + "; ".join(bad))
        sys.exit(1)


if __name__ == "__main__":
    main()
