#!/usr/bin/env python3
"""The kit measured: tools/bench.nim built for release, stripped, each scene
run 5 times (taking turns), the medians written to docs/benchmarks.md.

    python3 tools/bench.py            (from the repository's root)
    python3 tools/bench.py --runs 3   (fewer runs)
    python3 tools/bench.py --profile  (where each frame's time goes too: the
                                       frame profiler, retroui/frameprof)
    python3 tools/bench.py --gpu vulkan,gl [--runs N]
                                      (0.99.5: the busy scenes drawn by the GPU,
                                       each API asked for in turn -- vulkan,
                                       metal, gl, d3d12, d3d11, webgpu --: the
                                       time between frames, the draws, the
                                       vertices and pixels sent a frame, the
                                       memory, the first frame; written to
                                       docs/benchmarks.md's "On the GPU")
    python3 tools/bench.py --latency [cpu,gl,vulkan] [--runs N]
                                      (0.99.25, Linux: a finger dragging a list --
                                       the bench's drag scene --, its moves sent
                                       by X11's XTest 120 a second; each input's
                                       time to the screen from the X server's
                                       time of it: median, 95th percentile,
                                       longest, a frame's processor time;
                                       0.99.28: each frame's newest input
                                       too, and with RETRO_LATE_START=1 the
                                       frames begun late)
    python3 tools/bench.py --guibench [cpu,gl] [--runs N]
                                      (0.99.44, Linux: a benchmark of native GUI
                                       kits' scenes -- a dashboard of 30 and
                                       3,000 rows: the pointer onto rows, a
                                       chart shown and hidden, a menu opened;
                                       a list of a million rows scrolled by the
                                       wheel 60 times a second -- through XTest:
                                       each input's time to the screen, the
                                       memory at the end, the processor's share)
    python3 tools/bench.py --scroll [vulkan,gl] [--hz 144] [--runs N] [--check]
                                      (0.99.63: everything that scrolls, its frames
                                       asked for 144 times a second: what the drawing
                                       thread itself works in each, held against the
                                       target -- 99 frames in a hundred done in half of
                                       such a frame, and none longer than it --; written
                                       to docs/benchmarks.md's "Scrolling at 144 Hz";
                                       --check: nothing written, 1 when it is missed)
    python3 tools/bench.py --compare REF [--check] [--json FILE]
                                      (this tree against git's REF -- HEAD~1,
                                       a branch, a tag -- built and run in turn
                                       on this machine; --check: 1 when a scene
                                       got more than 10% slower, bigger or
                                       allocates more a frame -- 0.99.26: or its
                                       slowest frames, the 99th percentile,
                                       more than 25% and 1 ms slower; 0.99.37:
                                       or over its own budget on this system --
                                       BUDGETS: a frame's time, memory,
                                       allocations --, or gave no numbers)

Linux, Windows and macOS: on Linux on the screen there is ($DISPLAY), else on
Xvfb (software drawing: what a machine with no graphics card does). With
--compare nothing is written to docs/benchmarks.md; the table goes to the
standard output and, in a GitHub run, to the run's summary. Developed by
Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import collections, json, os, platform, re, shutil, statistics, subprocess, sys, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "build", "bench")
SCENES = ["rest", "list", "dashboard", "document", "type", "phone", "feed", "gallery",
          "bunnymark", "springs", "spinner", "memo", "sidebar", "table", "messages", "quotes",
          "lottie", "turned", "shapes", "glass", "paths", "long", "flick"]
BUSY = SCENES[1:]
NAMES = {"list": "A list: 100,000 rows of three texts, scrolled 8 pixels a frame",
         "dashboard": "A dashboard: 600 cells, each its own color and a number changing every frame",
         "document": "A document: 40 paragraphs (20,000 letters) wrapped to a new width every frame",
         "type": "Type: 24 lines, each in another of 48 sizes and four faces every frame",
         "phone": "A phone: a settings page in the Gloss look, a pixel lower every frame",
         "feed": "A feed: 5,000 posts with faces, text, photos and videos' stills, scrolled 8 pixels a frame",
         "gallery": "A gallery: 10,000 photos of 1600 x 1200 in 200-pixel cells, scrolled 8 pixels a frame",
         "bunnymark": "Bunnymark: 10,000 sprites moving and bouncing (`retroui/game`'s `drawSprites`)",
         "springs": "Springs: 500 values springing to new places every second",
         "spinner": "A spinner: a window of 300 still controls, a spinner turning beside them",
         "memo": "Memo: the same, the still part in a `memo`",
         "sidebar": "A sidebar of 243 pages beside a page of components, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4",
         "table": "A data table of 5,000 rows and 8 columns, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4",
         "messages": "A list of 5,000 messages, scrolled 32 pixels a frame (GPUI Fast's), 0.99.4",
         "quotes": "A watchlist of 60 symbols, a tenth of its quotes changing every frame (GPUI Fast's), 0.99.4",
         "turned": "Turned: 2,000 sprites drawn smooth, half turning, half one and a half times their size",
         "lottie": "Lottie: 12 animations of 200 x 200, each on another frame every frame (Canvas 2D)",
         "shapes": "Shapes: 60 cards whose corners and shadows change every frame, arcs growing, hands turning, 0.99.11",
         "glass": "Glass: six panes of the glass material, one growing and shrinking every frame, 0.99.11",
         "paths": "Paths: 12 blobs of 64 points and a chart's area of 100, their shapes changing every frame, 0.99.24",
         "long": "A long page: 3,000 rows laid out in every frame, thirty of them seen, 8 pixels lower each, 0.99.54",
         "flick": "A page flicked: cards with shadows, two scripts, pills and a new photo in every second one, up to 9,000 "
                  "pixels a second, 0.99.63"}
BUDGET_REST_KB = 20 * 1024     # (a plain window at rest on Linux: 14 to 16 MB in 0.97)
# (what --check holds a scene to: no more than 10% worse, and worse by more than the noise)
GATES = [("cpuMsPerFrame", 0.10, 0.05, "a frame"), ("peakKb", 0.10, 1024, "memory at most"),
         ("allocsPerFrame", 0.10, 5, "allocations a frame"),
         # (0.99.26: the slowest frames too -- an average hides a stutter; noisier on a shared
         # runner, so a quarter and a millisecond)
         ("p99Ms", 0.25, 1.0, "the slowest frames (99th percentile)")]

# (0.99.37, CPUI's) Each busy scene's own budget on each system, whatever came before it: a frame's
# processor time (ms), the most memory (MB), allocations a frame -- three times the time, twice the
# memory and one allocation more than the runners measured from 0.99.32 to 0.99.36, room for a
# shared runner (0.99.38: Windows' allocations one a frame, as Linux's -- 3 to 13 before, the
# environment read each frame and the threads counted again; none now under Wine's Direct3D 12).
# --check holds this tree to them too: a creep of pushes each under GATES' 10% is
# caught, and a scene that gives no numbers at all (macOS' crashed at every start in 0.99.35 and
# 0.99.36, the job green: nothing to compare).
BUDGETS = {
    "Linux": {"list": (2, 35, 1), "dashboard": (3, 34, 1), "document": (3, 38, 1), "type": (3, 44, 1),
              "phone": (2.5, 35, 1), "feed": (2, 93, 1), "gallery": (1.5, 89, 1), "bunnymark": (20.5, 38, 1),
              "springs": (4, 31, 1), "spinner": (1, 34, 1), "memo": (1, 35, 1), "sidebar": (2.5, 35, 1),
              "table": (2.5, 35, 1), "messages": (1, 36, 1), "quotes": (1.5, 34, 1), "lottie": (8.5, 39, 1),
              "turned": (48.5, 33, 1), "shapes": (12, 31, 1), "glass": (2.5, 53, 1), "paths": (2.5, 31, 1),
              "long": (4.5, 36, 1), "flick": (3.5, 48, 95)},
    "Darwin": {"list": (6.5, 186, 1), "dashboard": (9.5, 185, 1), "document": (9.5, 195, 1),
               "type": (10, 263, 1), "phone": (7.5, 186, 1), "feed": (6.5, 318, 1), "gallery": (5.5, 268, 1),
               "bunnymark": (26, 198, 1), "springs": (10, 179, 1), "spinner": (3.5, 184, 1),
               "memo": (2.5, 184, 1), "sidebar": (8.5, 188, 1), "table": (8.5, 187, 1),
               "messages": (3.5, 188, 1), "quotes": (6.5, 186, 1), "lottie": (7.5, 196, 1),
               "turned": (10.5, 185, 1), "shapes": (6.5, 180, 1), "glass": (6, 180, 1), "paths": (10, 184, 1),
               "long": (14, 190, 1), "flick": (14, 300, 95)},
    "Windows": {"list": (2.5, 48, 1), "dashboard": (4, 47, 1), "document": (3, 54, 1), "type": (3, 58, 1),
                "phone": (4, 48, 1), "feed": (2.5, 107, 1), "gallery": (2.5, 105, 1), "bunnymark": (41, 54, 1),
                "springs": (3.5, 45, 1), "spinner": (1, 48, 1), "memo": (1.5, 49, 1), "sidebar": (2.5, 48, 1),
                "table": (4.5, 48, 1), "messages": (1, 48, 1), "quotes": (2, 48, 1), "lottie": (10.5, 54, 1),
                "turned": (196.5, 49, 1), "shapes": (25, 45, 1), "glass": (2.5, 68, 1), "paths": (4.5, 46, 1),
                "long": (8.5, 49, 1), "flick": (8.5, 110, 95)}}


# What a release makes slower on purpose, and why (0.99.60): scene -> how much more of the time before it may take, against
# a tree older than that release alone. The next push is held to what it is then.
MEANT = ("0.99.60", {"feed": 0.7, "turned": 0.6},
         "pictures the processor draws smaller are smooth, turned ones have no dark line round what is clear in them: "
         "the graphics card's own picture, four pixels read for each instead of one")
meant_now = {}


def know_meant(ref):
    """`meant_now` filled when the tree at git's `ref` is older than the release that meant it (a phone's and a page's
    comparisons go through `report` too)"""
    def version(text):
        m = re.search(r'^version\s*=\s*"([0-9.]+)"', text, re.M)
        return tuple(int(x) for x in m.group(1).split(".")) if m else ()
    said = subprocess.run(["git", "show", ref + ":retroui.nimble"], cwd=ROOT, capture_output=True, text=True).stdout
    mine = version(open(os.path.join(ROOT, "retroui.nimble")).read())
    if version(said) and version(said) < version('version = "%s"' % MEANT[0]) <= mine:
        meant_now.update(MEANT[1])


def over_budget(results, system):
    """The scenes of `results` over their budgets on `system` (none for a system with no budgets)."""
    worse = []
    for s, caps in BUDGETS.get(system, {}).items():
        if not results.get(s):
            worse.append("%s: no numbers (it never ran to its end)" % s)
            continue
        for (key, scale, what), cap in zip((("cpuMsPerFrame", 1.0, "ms a frame"), ("peakKb", 1 / 1024, "MB at most"),
                                            ("allocsPerFrame", 1.0, "allocations a frame")), caps):
            v = med(results, s, key, scale)
            if v == v and v > cap:
                worse.append("%s: %.2f %s, over its budget of %g" % (s, v, what, cap))
    return worse


def build(src_root, exe):
    """tools/bench.nim of `src_root` built for release (its own src), counting allocations."""
    subprocess.run(["nim", "c", "--hints:off", "--warnings:off", "-d:release", "-d:useMalloc",
                    "-d:strip", "-d:nimAllocStats", "--path:" + os.path.join(src_root, "src"),
                    "-o:" + exe, os.path.join(src_root, "tools", "bench.nim")],
                   cwd=src_root, check=True)


def screen(env):
    """(Linux with no screen: Xvfb's) the process started, or None"""
    if platform.system() != "Linux" or env.get("DISPLAY") or env.get("WAYLAND_DISPLAY"):
        return None
    env["DISPLAY"] = ":93"
    p = subprocess.Popen(["Xvfb", ":93", "-screen", "0", "1280x800x24"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.5)
    return p


def run(exe, scene, env, profile, rest_ms=None):
    e = dict(env, RETRO_BENCH=scene, RETRO_BENCH_OUT="")
    if profile:
        e["RETRO_BENCH_PROFILE"] = "1"
    if rest_ms is not None and scene != "rest":
        e["RETRO_BENCH_REST"] = str(rest_ms)
    # (0.99.31: its numbers taken as they are printed. One still running 10 s after them is
    # stopped and said -- Windows' runner waited 120 s for every scene, nothing kept --, and one
    # that never printed them says its last words)
    p = subprocess.Popen([exe], env=e, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    out, err, done = [], collections.deque(maxlen=6), threading.Event()

    def read(f, into, last):
        for l in f:
            into.append(l.rstrip())
            if last and l.startswith("bench: done"):
                done.set()
        if last:
            done.set()
    threading.Thread(target=read, args=(p.stdout, out, True), daemon=True).start()
    threading.Thread(target=read, args=(p.stderr, err, False), daemon=True).start()
    done.wait(120)
    try:
        p.wait(timeout=10)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()
        if any(l.startswith("bench: done") for l in out):
            print("%sbench: %s still running 10 s after its numbers: stopped" %
                  ("::warning::" if os.environ.get("GITHUB_ACTIONS") else "", scene), flush=True)
    line = [l for l in out if l.startswith("{")]
    if not line and err:
        print("bench: %s said last: %s" % (scene, " | ".join(err)), flush=True)
    return json.loads(line[-1]) if line else None


def med(results, scene, key, scale=1.0):
    v = [r[key] for r in results.get(scene, []) if r and key in r]
    return statistics.median(v) * scale if v else float("nan")


def exe_name(name):
    return os.path.join(OUT, name + (".exe" if platform.system() == "Windows" else ""))


def compare(ref, runs, check, out_json):
    """This tree against `ref`, built and run in turn: the medians side by side."""
    os.makedirs(OUT, exist_ok=True)
    base_dir = os.path.join(OUT, "base")
    if os.path.isdir(base_dir):
        subprocess.run(["git", "worktree", "remove", "--force", base_dir], cwd=ROOT)
        shutil.rmtree(base_dir, ignore_errors=True)
    subprocess.run(["git", "worktree", "add", "-q", "--detach", base_dir, ref], cwd=ROOT, check=True)
    head, base = exe_name("bench-head"), exe_name("bench-base")
    # (the scenes `ref`'s bench has: one it lacks would run its plain window instead)
    base_src = open(os.path.join(base_dir, "tools", "bench.nim")).read()
    # (0.99.29: a scene sharing its `of` with another -- `of "spinner", "memo":` -- counted too)
    base_scenes = {s for s in SCENES if s == "rest" or re.search(r'\bof [^\n:]*"%s"' % s, base_src)}
    base_built = True
    try:
        build(ROOT, head)
        try:
            build(base_dir, base)
        except subprocess.CalledProcessError:
            # (0.99.38: the commit before does not build here -- 0.99.37's Direct3D shaders crashed
            # Nim's compiler on Windows -- this tree is held to its budgets alone, and said so)
            base_built = False
            print("bench: %s does not build here: this tree held to its budgets alone" % ref, flush=True)
            summary = os.environ.get("GITHUB_STEP_SUMMARY")
            if summary:
                with open(summary, "a") as f:
                    f.write("%s does not build here: this tree held to its budgets alone.\n\n" % ref)
    finally:
        subprocess.run(["git", "worktree", "remove", "--force", base_dir], cwd=ROOT)
    env = dict(os.environ)
    xvfb = screen(env)
    res = {"head": {s: [] for s in SCENES}, "base": {s: [] for s in SCENES}}

    def rounds(scenes, n):
        for _ in range(n):
            for s in scenes:
                for which, exe in (("base", base), ("head", head)):
                    if which == "base" and (not base_built or s not in base_scenes):
                        continue
                    t0 = time.time()
                    r = run(exe, s, env, False, rest_ms=300)
                    if r:
                        res[which][s].append(r)
                    else:
                        # (0.99.19: said as it happens -- Windows' job ran past its time saying
                        # nothing, each scene stopped at 120 s)
                        print("bench: %s %s: no result in %.0f s" % (which, s, time.time() - t0),
                              flush=True)
    try:
        rounds(SCENES, runs)
        # (0.99.31: a scene worse on a shared runner is run as many times again, each way, before
        # it fails the job -- macOS' gallery, 1.53 -> 1.77 ms one push, was its noise)
        again = [s for s in SCENES if any(w.startswith(s + ":") for w in
                                          report(res, ref, platform.system(), say=False))]
        if again and check:
            print("bench: again, to be sure: " + ", ".join(again), flush=True)
            rounds(again, runs)
    finally:
        if xvfb:
            xvfb.terminate()
    worse = report(res, ref, platform.system())
    # (and a budget of its own, whatever came before: a window at rest on Linux holds no more
    # than BUDGET_REST_KB -- what a small phone's app may)
    rest = med(res["head"], "rest", "restKb")
    if platform.system() == "Linux" and rest == rest and rest > BUDGET_REST_KB:
        worse.append("rest: %.1f MB at rest, over its budget of %.0f MB" % (rest / 1024, BUDGET_REST_KB / 1024))
        print("bench: " + worse[-1])
    for w in over_budget(res["head"], platform.system()):
        worse.append(w)
        print("bench: " + w)
    if out_json:
        with open(out_json, "w") as f:
            json.dump({"system": platform.system(), "ref": ref, "results": res}, f)
    if worse and check:
        sys.exit(1)


def shown(key, v):
    """(a measure as the table shows it)"""
    if key.endswith("Kb"):
        return "%.1f MB" % (v / 1024)
    if key.endswith("Ms") or key == "cpuMsPerFrame":
        return "%.3f ms" % v if v < 100 else "%.0f ms" % v
    return "%.0f" % v


def spread(results, scene, key):
    """(how far the runs of one scene lie apart: 0 for one run)"""
    v = [r[key] for r in results.get(scene, []) if r and key in r]
    return max(v) - min(v) if len(v) > 1 else 0.0


def report(res, ref, system, time_noise=0.0, frame_floor=False, say=True):
    """`res` ({"head"|"base": {scene: [results]}}) as a table, `ref`'s against this tree's, on the
    standard output and in a GitHub run's summary (`say`); what got worse past the gates. A
    frame's time is worse only past the runs' own spread too, and past `time_noise` of it
    (0.99.18: an emulator's one run a scene moves 10 % from one run to the next). `frame_floor`
    (0.99.31, a phone's and a page's frames, each at the screen's beat): the slowest frames
    worse only when later by more than one frame -- one missed beat, 16.7 -> 33.3 ms, came and
    went from scene to scene, push to push, on the emulator and in headless Chromium. Where the
    machine itself stops now and then (0.99.53: a rented Mac's slowest frames 140 ms in nearly every
    scene, their work 2 to 9), a scene's slowest frames are its own only past what the scenes before
    had as a rule: one that was spared once, 101 ms, then not, 136, was called worse while its frames
    took less than half the time."""
    know_meant(ref)
    stops = [v for v in (med(res["base"], s, "p99Ms") for s in SCENES) if v == v]
    stops = statistics.median(stops) if stops else 0.0
    rows = ["| Scene | | %s | this tree | |" % ref, "|---|---|---|---|---|"]
    worse = []
    for s in SCENES:
        # (0.99.54: judged too, no longer only told: a third later by 20 ms, a tenth more by a megabyte)
        keys = [("startupMs", 0.33, 20, "to the first frame"), ("restKb", 0.10, 1024, "memory at rest")] \
            if s == "rest" else GATES
        for key, rel, floor, what in keys:
            b, h = med(res["base"], s, key), med(res["head"], s, key)
            if h != h:      # (NaN: not measured)
                continue
            if key in ("cpuMsPerFrame", "p99Ms", "startupMs"):
                rel = max(rel, time_noise) + (meant_now.get(s, 0) if key != "startupMs" else 0)
                floor = max(floor, spread(res["base"], s, key), spread(res["head"], s, key))
                if frame_floor and key == "p99Ms":
                    floor = max(floor, 1.1 * med(res["head"], s, "medianMs"))
                if frame_floor and key == "startupMs":
                    floor = max(floor, b)          # (an emulator's start comes and goes: twice as late)
                if key == "p99Ms" and stops > 10 * med(res["head"], s, "cpuMsPerFrame"):
                    floor = max(floor, stops * (1 + rel) - b)
            mark = ""
            if b == b and h > b * (1 + rel) and h - b > floor:
                mark = "worse"
                worse.append("%s: %s %.3g -> %.3g" % (s, what, b, h))
            elif b == b and h < b * 0.9:
                mark = "better"
            rows.append("| %s | %s | %s | %s | %s |" % (s, what, shown(key, b) if b == b else "(new)",
                                                       shown(key, h), mark))
    if not say:
        return worse
    table = "\n".join(rows)
    if meant_now:
        table += "\n\nMore work on purpose since %s: %s (%s)." % (MEANT[0], ", ".join(sorted(meant_now)), MEANT[2])
    print(table)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write("## Performance: %s, this tree against %s\n\n%s\n\n" % (system, ref, table))
    if worse:
        print("bench: worse than %s:\n  " % ref + "\n  ".join(worse))
    return worse


GPU_SCENES = ["list", "dashboard", "document", "type", "phone", "feed", "gallery", "bunnymark",
              "springs", "spinner", "sidebar", "table", "lottie", "turned", "shapes", "glass", "paths"]


def gpu_lines(apis, res, runs, how):
    """(the "On the GPU" section: `res` -- {api: {scene: [results]}} -- a table per API)"""
    lines = ["## On the GPU (0.99.5)", "",
             "%s: medians of %d runs; the time between" % (how, runs),
             "frames (60 a second asked for), the processor's time a frame (every thread), what the GPU",
             "was given a frame (draw calls, vertices, pixels of glyphs and pictures sent), the most",
             "memory (the process's resident memory: a graphics card's own is not in it).", ""]
    for a in apis:
        who = [r.get("renderer", "?") for s in GPU_SCENES for r in res[a].get(s, [])]
        lines += ["### %s" % a, "",
                  "Drawn by: %s. Start to the first frame: %.0f ms." % (
                      max(set(who), key=who.count) if who else "?", med(res[a], "rest", "startupMs")), "",
                  "| Scene | Median frame | 99th percentile | Processor a frame | Draw calls | Vertices | "
                  "Pixels sent | Most memory |",
                  "|---|---|---|---|---|---|---|---|"]
        for s in GPU_SCENES:
            if not res[a].get(s):
                continue
            lines.append("| %s | %.1f ms | %.1f ms | %.2f ms | %.0f | %.0f | %.0f | %.1f MB |" % (
                s, med(res[a], s, "medianMs"), med(res[a], s, "p99Ms"), med(res[a], s, "cpuMsPerFrame"),
                med(res[a], s, "drawCalls"), med(res[a], s, "vertices"), med(res[a], s, "pixelsSent"),
                med(res[a], s, "peakKb", 1 / 1024)))
        lines.append("")
    return lines


def gpu(apis, runs):
    """(0.99.5) The busy scenes drawn by the GPU, each of `apis` asked for in turn (RETRO_GPU=1
    RETRO_GPU_API=...), the frame profiler on for its counters: a table per API, under what drew
    it (`gpuDescription`: an API that cannot start here falls back, and says so)."""
    os.makedirs(OUT, exist_ok=True)
    exe = exe_name("bench")
    build(ROOT, exe)
    env = dict(os.environ, RETRO_GPU="1")
    xvfb = screen(env)
    res = {a: {s: [] for s in ["rest"] + GPU_SCENES} for a in apis}
    try:
        for _ in range(runs):
            for s in ["rest"] + GPU_SCENES:
                for a in apis:
                    r = run(exe, s, dict(env, RETRO_GPU_API=a), True, rest_ms=None if s == "rest" else 300)
                    if r:
                        res[a][s].append(r)
    finally:
        if xvfb:
            xvfb.terminate()
    lines = gpu_lines(apis, res, runs, "`python3 tools/bench.py --gpu %s --runs %d` on %s" % (
        ",".join(apis), runs, platform.system()))
    print("\n".join(lines))
    path = os.path.join(ROOT, "docs", "benchmarks.md")
    old = open(path).read()
    head = "\n## On the GPU (0.99.5)\n"
    if head in old:
        # (this machine's tables in place of the last ones; what follows the section kept)
        a = old.index(head) + 1
        b = old.find("\n## ", a + 3)
        new = old[:a] + "\n".join(lines) + (old[b:] if b >= 0 else "\n")
    else:
        new = old.rstrip("\n") + "\n\n" + "\n".join(lines)
    open(path, "w").write(new)
    print("written:", path)


SCROLL_SCENES = ["list", "messages", "sidebar", "table", "phone", "feed", "gallery", "long", "flick"]


def scroll(apis, hz, runs, check):
    """(0.99.63) What scrolls, its frames asked for `hz` times a second, on each of `apis` (vulkan, gl, metal, d3d12 ...,
    cpu): the drawing thread's own work in each frame -- what the kit has in its hands, whatever draws: a machine
    with no graphics card shows fewer frames of the same work -- against the target. 99 frames in a hundred done in
    half of a frame's time, so the system, the app's own work and the card's have the other half; none longer than
    the whole of it. Judged by the best of `runs`: another program in the way of one is not the kit's."""
    frame = 1000.0 / hz
    os.makedirs(OUT, exist_ok=True)
    exe = exe_name("bench-scroll")
    build(ROOT, exe)
    env = dict(os.environ, RETRO_BENCH_HZ=str(hz), RETRO_SCREEN_HZ=str(hz))
    xvfb = screen(env)
    res, missed = {}, []

    def work(a, s, key):
        v = [r["frameWork"][key] for r in res.get((a, s), []) if "frameWork" in r]
        return min(v) if v else float("nan")

    def judge(a, s):
        p99, most = work(a, s, "p99"), work(a, s, "most")
        if p99 != p99:
            return "no numbers"
        if p99 > frame / 2:
            return "99 in a hundred: %.2f ms, over half a frame (%.2f)" % (p99, frame / 2)
        if most > frame:
            return "the longest: %.2f ms, over a frame (%.2f)" % (most, frame)
        return ""

    def rounds(pairs, n):
        for _ in range(n):
            for a, s in pairs:
                e = dict(env, RETRO_GPU="0") if a == "cpu" else dict(env, RETRO_GPU="1", RETRO_GPU_API=a)
                r = run(exe, s, e, True, rest_ms=300)
                if r:
                    res.setdefault((a, s), []).append(r)
    try:
        pairs = [(a, s) for a in apis for s in SCROLL_SCENES]
        rounds(pairs, runs)
        again = [p for p in pairs if judge(*p)]
        if again:
            print("bench: again, to be sure: " + ", ".join("%s on %s" % (s, a) for a, s in again), flush=True)
            rounds(again, runs)
    finally:
        if xvfb:
            xvfb.terminate()
    lines = ["## Scrolling at %d Hz (0.99.63)" % hz, "",
             "`python3 tools/bench.py --scroll %s --hz %d --runs %d` on %s: everything here that" % (
                 ",".join(apis), hz, runs, platform.system()),
             "scrolls, its frames asked for %d times a second. What the drawing thread itself" % hz,
             "works in each of 600 frames, milliseconds; a frame has %.2f. The target: 99 in a" % frame,
             "hundred done in half of that, none longer than all of it. The best of the runs."]
    for a in apis:
        who = [r.get("renderer", "?") for s in SCROLL_SCENES for r in res.get((a, s), [])]
        who = max(set(who), key=who.count) if who else "?"
        lines += ["", "### %s, %s" % (a, who), "",
                  "| Scene | Median | 95 in 100 | 99 in 100 | The longest | Frames a second here | Draw calls | "
                  "Allocations | |", "|---|---|---|---|---|---|---|---|---|"]
        for s in SCROLL_SCENES:
            why = judge(a, s)
            if why:
                missed.append("%s on %s: %s" % (s, a, why))
            best = {s: res.get((a, s), [])}
            lines.append("| %s | %.2f | %.2f | %.2f | %.2f | %.0f | %.0f | %.0f | %s |" % (
                s, work(a, s, "median"), work(a, s, "p95"), work(a, s, "p99"), work(a, s, "most"),
                med(best, s, "fps"), med(best, s, "drawCalls") if a != "cpu" else 0,
                med(best, s, "allocsPerFrame"), "missed" if why else "held"))
    lines.append("")
    print("\n".join(lines))
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write("\n".join(lines) + "\n")
    for m in missed:
        print("bench: missed: " + m)
    if check:
        sys.exit(1 if missed else 0)
    path = os.path.join(ROOT, "docs", "benchmarks.md")
    old = open(path).read()
    at = re.search(r"\n## Scrolling at \d+ Hz[^\n]*\n", old)
    if at:
        b = old.find("\n## ", at.end())
        new = old[:at.start() + 1] + "\n".join(lines) + (old[b:] if b >= 0 else "")
    else:
        b = old.find("\n## Against GPUI Fast")
        b = b if b >= 0 else len(old)
        new = old[:b + 1] + "\n".join(lines) + "\n" + old[b + 1:]
    open(path, "w").write(new)
    print("written:", path)


def finger(display, ready, x, y, moves, step, hz):
    """(0.99.25) A finger through X11's XTest -- what the X server sends as a person's own:
    pressed at `x`, `y` once `ready` is set, `moves` moves of `step` pixels up, `hz` a second,
    let go."""
    import ctypes
    x11 = ctypes.CDLL("libX11.so.6")
    xt = ctypes.CDLL("libXtst.so.6")
    x11.XOpenDisplay.restype = ctypes.c_void_p
    d = ctypes.c_void_p(x11.XOpenDisplay(display.encode()))
    if not d:
        return
    ready.wait(60)
    xt.XTestFakeMotionEvent(d, -1, x, y, 0)
    xt.XTestFakeButtonEvent(d, 1, 1, 0)
    x11.XFlush(d)
    t = time.monotonic()
    for i in range(moves):
        t += 1.0 / hz
        time.sleep(max(0.0, t - time.monotonic()))
        xt.XTestFakeMotionEvent(d, -1, x, y - (i + 1) * step % 300, 0)
        x11.XFlush(d)
    xt.XTestFakeButtonEvent(d, 1, 0, 0)
    x11.XFlush(d)
    x11.XCloseDisplay(d)


def window_origin(x11, d):
    """(0.99.44) Where the bench's window is on the X screen: the biggest window under the root."""
    import ctypes
    root = x11.XDefaultRootWindow(d)
    r, p, kids, n = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.POINTER(ctypes.c_ulong)(), ctypes.c_uint()
    if not x11.XQueryTree(d, ctypes.c_ulong(root), ctypes.byref(r), ctypes.byref(p), ctypes.byref(kids),
                          ctypes.byref(n)):
        return 0, 0
    best, at = 0, (0, 0)
    for i in range(n.value):
        attrs = (ctypes.c_int * 64)()        # (XWindowAttributes: x, y, width, height first)
        if x11.XGetWindowAttributes(d, ctypes.c_ulong(kids[i]), attrs):
            if attrs[2] * attrs[3] > best:
                best, at = attrs[2] * attrs[3], (attrs[0], attrs[1])
    return at


def gb_drive(display, scene, targets, ready, done):
    """(0.99.44) The inputs of a gui-bench scene through XTest, once `ready` is set: the pointer
    onto rows, the switch clicked, the menu opened and closed, the wheel turned 60 times a second;
    F12 at the end."""
    import ctypes
    x11 = ctypes.CDLL("libX11.so.6")
    xt = ctypes.CDLL("libXtst.so.6")
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XDefaultRootWindow.restype = ctypes.c_ulong
    x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    x11.XQueryTree.argtypes = [ctypes.c_void_p, ctypes.c_ulong] + [ctypes.c_void_p] * 4
    x11.XGetWindowAttributes.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_void_p]
    x11.XStringToKeysym.restype = ctypes.c_ulong
    x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    d = ctypes.c_void_p(x11.XOpenDisplay(display.encode()))
    if not d:
        return
    ready.wait(120)
    ox, oy = window_origin(x11, d)
    pts = [tuple(int(v) for v in t.split(",")) for t in targets]
    def move(x, y):
        xt.XTestFakeMotionEvent(d, -1, ox + x, oy + y, 0)
        x11.XFlush(d)
    def button(b, down):
        xt.XTestFakeButtonEvent(d, b, 1 if down else 0, 0)
        x11.XFlush(d)
    def key(name):
        code = x11.XKeysymToKeycode(d, x11.XStringToKeysym(name.encode()))
        xt.XTestFakeKeyEvent(d, code, 1, 0)
        x11.XFlush(d)
        time.sleep(0.02)
        xt.XTestFakeKeyEvent(d, code, 0, 0)
        x11.XFlush(d)
    time.sleep(0.5)
    if scene == "gbhover":
        for i in range(96):                       # (a row each 100 ms)
            move(*pts[(i * 7) % len(pts)])
            time.sleep(0.1)
    elif scene == "gbchart":
        move(*pts[0])
        time.sleep(0.2)
        for _ in range(40):
            button(1, True)
            time.sleep(0.05)
            button(1, False)
            time.sleep(0.25)
    elif scene == "gbmenu":
        for _ in range(40):
            move(*pts[0])
            button(1, True)
            time.sleep(0.05)
            button(1, False)
            time.sleep(0.2)
            key("Escape")
            time.sleep(0.2)
    else:
        move(*pts[0])
        t = time.monotonic()
        for _ in range(600):                      # (10 s of the wheel, 60 a second)
            t += 1 / 60
            time.sleep(max(0.0, t - time.monotonic()))
            button(5, True)
            button(5, False)
    time.sleep(0.3)
    key("F12")
    done.set()
    x11.XCloseDisplay(d)


GB_SCENES = [("gbhover", 30, "Row hover latency, 30-row dashboard"),
             ("gbchart", 30, "Chart toggle latency, 30-row dashboard"),
             ("gbmenu", 30, "Menu open latency, 30-row dashboard"),
             ("gbchart", 3000, "Chart toggle latency, 3,000-row dashboard"),
             ("gbscroll", 0, "1M-row scroll, 60 Hz")]


def guibench(runs, apis):
    """(0.99.44) The scenes of a benchmark of native GUI kits -- a dashboard of 30 and 3,000 rows,
    a list of a million -- each `runs` times on each of `apis` (cpu, gl): each input's time to the
    screen, the memory at the end, the processor's share while the list scrolls."""
    import threading
    os.makedirs(OUT, exist_ok=True)
    exe = exe_name("bench-gui")
    build(ROOT, exe)
    env = dict(os.environ)
    xvfb = screen(env)
    res = {}
    try:
        for _ in range(runs):
            for a in apis:
                for scene, rows, _title in GB_SCENES:
                    e = dict(env, RETRO_BENCH=scene, RETRO_BENCH_OUT="", RETRO_BENCH_REST="300",
                             RETRO_BENCH_ROWS=str(rows or 30))
                    if a != "cpu":
                        e.update(RETRO_GPU="1", RETRO_GPU_API=a)
                    p = subprocess.Popen([exe], env=e, stdout=subprocess.PIPE, text=True)
                    ready, done = threading.Event(), threading.Event()
                    targets = []
                    f = threading.Thread(target=gb_drive, args=(e["DISPLAY"], scene, targets, ready, done))
                    f.start()
                    out = []
                    for line in p.stdout:
                        out.append(line)
                        if " ready" in line and line.startswith("bench: gb"):
                            targets.extend(line.split()[3:])
                            ready.set()
                    p.wait(300)
                    ready.set()
                    f.join()
                    got = [json.loads(l) for l in out if l.startswith("{")]
                    if got:
                        res.setdefault((a, scene, rows), []).append(got[-1])
    finally:
        if xvfb:
            xvfb.terminate()
    lines = ["| Scene | Drawn by | Inputs | Median to the screen | 95 in 100 | Longest | Memory at the end | Processor | Frames a second |",
             "|---|---|---|---|---|---|---|---|---|"]
    for a in apis:
        for scene, rows, title in GB_SCENES:
            rs = res.get((a, scene, rows), [])
            if not rs:
                lines.append("| %s | %s | no result | | | | | | |" % (title, a))
                continue
            m = lambda k: statistics.median(r.get(k, 0) for r in rs)
            lines.append("| %s | %s | %d | %.1f ms | %.1f ms | %.1f ms | %.1f MB | %.1f %% | %.1f |" % (
                title, rs[-1].get("renderer", a), m("inputs"), m("inputMedianMs"), m("inputP95Ms"),
                m("inputMostMs"), m("endKb") / 1024, m("cpuPct"), m("fps")))
    print("\n".join(lines))
    return lines


def latency(apis, runs):
    """(0.99.25) The drag scene on each of `apis` (cpu, gl, vulkan), `runs` times: what an input
    costs to reach the screen."""
    import threading
    os.makedirs(OUT, exist_ok=True)
    exe = exe_name("bench-latency")
    build(ROOT, exe)
    env = dict(os.environ)
    xvfb = screen(env)
    res = {a: [] for a in apis}
    try:
        for _ in range(runs):
            for a in apis:
                e = dict(env, RETRO_BENCH="drag", RETRO_BENCH_OUT="", RETRO_BENCH_REST="300")
                if a != "cpu":
                    e.update(RETRO_GPU="1", RETRO_GPU_API=a)
                p = subprocess.Popen([exe], env=e, stdout=subprocess.PIPE, text=True)
                ready = threading.Event()
                f = threading.Thread(target=finger, args=(e["DISPLAY"], ready, 400, 450, 480, 4, 120))
                f.start()
                out = []
                for line in p.stdout:
                    out.append(line)
                    if "drag ready" in line:
                        ready.set()
                p.wait(120)
                ready.set()
                f.join()
                got = [json.loads(l) for l in out if l.startswith("{")]
                if got:
                    res[a].append(got[-1])
    finally:
        if xvfb:
            xvfb.terminate()
    print("| Drawn by | Inputs | From the system's time | Median | 95 in 100 | Longest | The newest, median | Begun late (missed) | A frame's processor time |")
    print("|---|---|---|---|---|---|---|---|---|")
    for a in apis:
        rs = res[a]
        if not rs:
            print("| %s | no result | | | | | | | |" % a)
            continue
        m = lambda k: statistics.median(r.get(k, 0) for r in rs)
        print("| %s | %d | %d | %.1f ms | %.1f ms | %.1f ms | %.1f ms | %d (%d) | %.2f ms |" % (
            rs[-1].get("renderer", a), m("inputs"), m("fromSystem"), m("inputMedianMs"), m("inputP95Ms"),
            m("inputMostMs"), m("newestMedianMs"), m("lateHeld"), m("lateMissed"), m("cpuMsPerFrame")))
    return res


def main():
    runs = 5
    if "--guibench" in sys.argv:
        i = sys.argv.index("--guibench")
        apis = sys.argv[i + 1].split(",") if i + 1 < len(sys.argv) and not sys.argv[i + 1].startswith("-") \
            else ["cpu"]
        guibench(int(sys.argv[sys.argv.index("--runs") + 1]) if "--runs" in sys.argv else 3, apis)
        return
    if "--scroll" in sys.argv:
        i = sys.argv.index("--scroll")
        apis = sys.argv[i + 1].split(",") if i + 1 < len(sys.argv) and not sys.argv[i + 1].startswith("-") \
            else {"Darwin": ["metal"], "Windows": ["d3d12", "d3d11"]}.get(platform.system(), ["vulkan", "gl"])
        scroll(apis, int(sys.argv[sys.argv.index("--hz") + 1]) if "--hz" in sys.argv else 144,
               int(sys.argv[sys.argv.index("--runs") + 1]) if "--runs" in sys.argv else 3, "--check" in sys.argv)
        return
    if "--latency" in sys.argv:
        i = sys.argv.index("--latency")
        apis = sys.argv[i + 1].split(",") if i + 1 < len(sys.argv) and not sys.argv[i + 1].startswith("-") \
            else ["cpu", "gl", "vulkan"]
        latency(apis, int(sys.argv[sys.argv.index("--runs") + 1]) if "--runs" in sys.argv else 3)
        return
    profile = "--profile" in sys.argv
    if "--runs" in sys.argv:
        runs = int(sys.argv[sys.argv.index("--runs") + 1])
    if "--gpu" in sys.argv:
        gpu(sys.argv[sys.argv.index("--gpu") + 1].split(","), min(runs, 3) if "--runs" not in sys.argv else runs)
        return
    if "--compare" in sys.argv:
        out_json = sys.argv[sys.argv.index("--json") + 1] if "--json" in sys.argv else None
        compare(sys.argv[sys.argv.index("--compare") + 1], min(runs, 3) if "--runs" not in sys.argv else runs,
                "--check" in sys.argv, out_json)
        return
    os.makedirs(OUT, exist_ok=True)
    exe = exe_name("bench")
    build(ROOT, exe)
    env = dict(os.environ)
    xvfb = screen(env)
    results = {s: [] for s in SCENES}
    try:
        for _ in range(runs):
            for s in SCENES:
                r = run(exe, s, env, profile)
                if r:
                    results[s].append(r)
    finally:
        if xvfb:
            xvfb.terminate()

    for w in over_budget(results, platform.system()):
        print("bench: " + w)
    size = os.path.getsize(exe) / 1e6
    cpu = platform.processor() or "?"
    try:
        for l in open("/proc/cpuinfo"):
            if l.startswith("model name"):
                cpu = l.split(":", 1)[1].strip()
                break
    except OSError:
        pass
    nim = subprocess.run(["nim", "-v"], capture_output=True, text=True).stdout.splitlines()[0]
    shown = "Xvfb (no graphics card: drawn by the processor)" if xvfb else "the screen"
    rest = "rest"
    lines = [
        "# Benchmarks",
        "",
        "What an app made with Retro Nim UI costs, measured by `tools/bench.py`",
        "(its scenes are in `tools/bench.nim`). Medians of %d runs, the scenes" % runs,
        "taking turns. Run it on your own machine for your own numbers.",
        "",
        "| | |",
        "|---|---|",
        "| Machine | %s, %d cores |" % (cpu, os.cpu_count()),
        "| System | %s %s |" % (platform.system(), platform.release()),
        "| Compiler | %s, `-d:release -d:useMalloc -d:strip` |" % nim,
        "| Drawn on | %s |" % shown,
        "",
        "## At rest",
        "",
        "A number and three buttons, 5 seconds after its first frame, nothing happening.",
        "",
        "| | |",
        "|---|---|",
        "| The program (stripped) | %.1f MB |" % size,
        "| Start to the first frame on screen | %.0f ms |" % med(results, rest, "startupMs"),
        "| Memory at rest (resident) | %.1f MB |" % med(results, rest, "restKb", 1 / 1024),
        "| Processor at rest | %.2f%% of a core |" % med(results, rest, "restCpuPct"),
        "",
        "## Busy",
        "",
        "600 frames, each asked for 16 ms after the last, as a 60 Hz screen would.",
        "",
        "| Scene | Processor a frame | Frames a second | Slowest frames (99th percentile) | Most memory | Allocations a frame |",
        "|---|---|---|---|---|---|",
    ]
    for s in BUSY:
        lines.append("| %s | %.2f ms | %.1f | %.1f ms | %.1f MB | %.0f |" % (
            NAMES[s], med(results, s, "cpuMsPerFrame"), med(results, s, "fps"),
            med(results, s, "p99Ms"), med(results, s, "peakKb", 1 / 1024),
            med(results, s, "allocsPerFrame")))
    lines += ["",
              "The processor's time is the whole process's (every thread). The frame rate",
              "stops at the 62 frames a second the scenes ask for (one each 16 ms); the",
              "slowest frames are the time between frames as each starts. Bunnymark's",
              "pictures in a 60 Hz frame, at this rate: %.0f." % med(results, "bunnymark", "spritesAt60"),
              ""]
    if profile:
        lines += profile_lines(results)
    path = os.path.join(ROOT, "docs", "benchmarks.md")
    kept = ""
    try:
        old = open(path).read()
        # (the sections this does not write -- earlier releases' measures, the apps' -- kept)
        at = [old.index(h) for h in ["\n## Scrolling at ", "\n## Against GPUI Fast", "\n## On the GPU", "\n## The Glass look",
                                     "\n## The apps"] if h in old]
        if at:
            kept = old[min(at) + 1:]
    except OSError:
        pass
    open(path, "w").write("\n".join(lines) + ("\n" + kept if kept else ""))
    print("\n".join(lines))
    print("written:", path)


SPANS = [("app", "The app's code"), ("finish", "Finishing the frame"), ("present", "On the screen"),
         ("CPU: draw", "of it, the CPU drawing"), ("CPU: send", "the CPU sending"),
         ("GPU: draw", "the GPU drawing"), ("GPU: swap", "the GPU's swap")]


def profile_lines(results):
    """(the frame profiler's spans: each scene's medians of the spans' averages, ms)"""
    def span(scene, name):
        v = [r["profile"]["spans"][name]["avgMs"] for r in results[scene]
             if "profile" in r and name in r["profile"]["spans"]]
        return statistics.median(v) if v else None
    cols = [(k, t) for k, t in SPANS if any(span(s, k) is not None for s in BUSY)]
    out = ["## Where a frame's time goes",
           "",
           "The same scenes with the frame profiler on (`--profile`, `retroui/frameprof`):",
           "a frame's time in its parts, averages of the last 120 frames, ms.",
           "",
           "| Scene | A frame | " + " | ".join(t for _, t in cols) + " |",
           "|---" * (len(cols) + 2) + "|"]
    for s in BUSY:
        f = span(s, "frame")
        cells = ["%.3f" % v if v is not None else "" for v in (span(s, k) for k, _ in cols)]
        out.append("| %s | %s | %s |" % (NAMES[s].split(":")[0], "%.3f" % f if f is not None else "",
                                        " | ".join(cells)))
    out.append("")
    return out


if __name__ == "__main__":
    main()
