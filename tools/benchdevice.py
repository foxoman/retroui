#!/usr/bin/env python3
"""tools/bench.nim on a phone and in a browser, this tree against git's REF,
as tools/bench.py --compare does on a desktop (0.97): every scene one after
another in one run (an app on a phone or in a page is given no environment),
each tree's run twice, in turn, the medians side by side.

    python3 tools/benchdevice.py android --compare REF [--check]
        (adb's emulator or phone: APKs for x86_64 -- --abi:arm64-v8a for a
        phone -- built by each tree's retroapk, installed, started, their
        numbers read from the log)
    python3 tools/benchdevice.py web --compare REF [--check]
    python3 tools/benchdevice.py android --gpu vulkan,gl [--abi:arm64-v8a]
        (0.99.5: this tree's bench on the phone, every scene drawn by each API
        in turn -- given at its start, as a debuggable APK takes RETRO_
        settings --, the frame profiler on: the table tools/bench.py --gpu
        writes, on the standard output)
        (headless Chromium through Playwright -- npm install playwright --:
        each tree's page built by its retroweb, served on localhost)

--check: 1 when a scene got more than 10% slower, bigger or allocates more a
frame (the gates of tools/bench.py). Developed by Sultan Al Isaiee @foxoman
-- www.foxoman.net -- sultan@foxoman.net
"""
import json, os, re, shutil, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench  # noqa: E402

ROOT = bench.ROOT
OUT = os.path.join(ROOT, "build", "benchdevice")


def sh(cmd, **kw):
    print("+ " + " ".join(cmd), flush=True)
    return subprocess.run(cmd, check=True, **kw)


def trees(ref):
    """(this tree, and `ref`'s checked out beside it -- when its bench runs every scene in one run,
    as a phone's or a page's must: before 0.97 it did not, and this tree's numbers stand alone)"""
    base = os.path.join(OUT, "base")
    if os.path.isdir(base):
        subprocess.run(["git", "worktree", "remove", "--force", base], cwd=ROOT)
        shutil.rmtree(base, ignore_errors=True)
    sh(["git", "worktree", "add", "-q", "--detach", base, ref], cwd=ROOT)
    if "AllScenes" not in open(os.path.join(base, "tools", "bench.nim")).read():
        print("benchdevice: %s's bench cannot run here; this tree's numbers alone" % ref)
        return [("head", ROOT)]
    return [("head", ROOT), ("base", base)]


def lines_of(text):
    """(the scenes' JSON lines in a log)"""
    out = []
    for l in text.splitlines():
        i = l.find('{"scene"')
        if i >= 0:
            try:
                out.append(json.loads(l[i:]))
            except ValueError:
                pass
    return out


def android(ref, abi):
    adb = ["adb"]
    built = {}
    for which, tree in trees(ref):
        tool = os.path.join(OUT, "retroapk-" + which)
        sh(["nim", "c", "-d:release", "--hints:off", "--warnings:off", "-o:" + tool,
            os.path.join(tree, "src", "retroapk.nim")], cwd=tree)
        apk = os.path.join(OUT, "bench-%s.apk" % which)
        pkg = "org.retro.bench" + which
        sh([tool, os.path.join(tree, "tools", "bench.nim"), "--abi:" + abi, "--debuggable",
            "--id:" + pkg, "--name:Bench" + which, "--nim:--path:" + os.path.join(tree, "src"),
            "--nim:-d:nimAllocStats", "-o:" + apk], cwd=tree)
        sh(adb + ["install", "-r", apk], stdin=subprocess.DEVNULL)
        built[which] = pkg
    res = {"head": {}, "base": {}}

    def once():
        for which in [w for w in ("base", "head") if w in built]:
            pkg = built[which]
            subprocess.run(adb + ["logcat", "-c"], stdin=subprocess.DEVNULL)
            subprocess.run(adb + ["shell", "am", "force-stop", pkg], stdin=subprocess.DEVNULL)
            subprocess.run(adb + ["shell", "input", "keyevent", "KEYCODE_WAKEUP"], stdin=subprocess.DEVNULL)
            subprocess.run(adb + ["shell", "monkey", "-p", pkg, "-c", "android.intent.category.LAUNCHER", "1"],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
            got = []
            for _ in range(300):
                time.sleep(2)
                log = subprocess.run(adb + ["logcat", "-d"], capture_output=True, text=True,
                                     stdin=subprocess.DEVNULL).stdout
                got = lines_of(log)
                if "bench: done" in log:
                    break
            for r in got:
                res[which].setdefault(r["scene"], []).append(r)
    for _ in range(2):
        once()
    return res, once


def android_gpu(apis, abi, runs=2):
    """(0.99.5) This tree's bench on the phone, every scene drawn by each of `apis` in turn."""
    adb = ["adb"]
    tool = os.path.join(OUT, "retroapk-head")
    sh(["nim", "c", "-d:release", "--hints:off", "--warnings:off", "-o:" + tool,
        os.path.join(ROOT, "src", "retroapk.nim")], cwd=ROOT)
    apk = os.path.join(OUT, "bench-gpu.apk")
    pkg = "org.retro.benchgpu"
    sh([tool, os.path.join(ROOT, "tools", "bench.nim"), "--abi:" + abi, "--debuggable", "--id:" + pkg,
        "--name:BenchGpu", "--nim:--path:" + os.path.join(ROOT, "src"), "--nim:-d:nimAllocStats",
        "-o:" + apk], cwd=ROOT)
    sh(adb + ["install", "-r", apk], stdin=subprocess.DEVNULL)
    res = {a: {} for a in apis}
    for _ in range(runs):
        for a in apis:
            subprocess.run(adb + ["logcat", "-c"], stdin=subprocess.DEVNULL)
            subprocess.run(adb + ["shell", "am", "force-stop", pkg], stdin=subprocess.DEVNULL)
            subprocess.run(adb + ["shell", "input", "keyevent", "KEYCODE_WAKEUP"], stdin=subprocess.DEVNULL)
            sh(adb + ["shell", "am", "start", "-n", pkg + "/org.retro.RetroActivity", "--es", "RETRO_GPU", "1",
                      "--es", "RETRO_GPU_API", a, "--es", "RETRO_BENCH_PROFILE", "1"], stdin=subprocess.DEVNULL)
            for _ in range(450):
                time.sleep(2)
                log = subprocess.run(adb + ["logcat", "-d"], capture_output=True, text=True,
                                     stdin=subprocess.DEVNULL).stdout
                if "bench: done" in log:
                    break
            for r in lines_of(log):
                res[a].setdefault(r["scene"], []).append(r)
    return res


SERVE_JS = r"""
const { chromium } = require("playwright");
(async () => {
  const browser = await chromium.launch({ args: ["--enable-unsafe-swiftshader"] });
  const page = await (await browser.newContext({ viewport: { width: 800, height: 600 } })).newPage();
  let done;
  const finished = new Promise((ok) => { done = ok; });
  page.on("console", (m) => { const t = m.text(); if (t.startsWith('{"scene"')) console.log(t);
                              if (t.startsWith("bench: done")) done(); });
  await page.goto(process.argv[2]);
  await Promise.race([finished, new Promise((ok) => setTimeout(ok, 600000))]);
  await browser.close();
})();
"""


def web(ref):
    js = os.path.join(OUT, "benchweb.js")
    os.makedirs(OUT, exist_ok=True)
    with open(js, "w") as f:
        f.write(SERVE_JS)
    pages = {}
    for which, tree in trees(ref):
        tool = os.path.join(OUT, "retroweb-" + which)
        sh(["nim", "c", "-d:release", "--hints:off", "--warnings:off", "-o:" + tool,
            os.path.join(tree, "src", "retroweb.nim")], cwd=tree)
        out = os.path.join(OUT, "page-" + which)
        sh([tool, os.path.join(tree, "tools", "bench.nim"), "--no-threads", "--out:" + out,
            "--path:" + os.path.join(tree, "src"), "-d:nimAllocStats"], cwd=tree)
        pages[which] = out
    res = {"head": {}, "base": {}}
    port = [8790]

    def once():
        for which in [w for w in ("base", "head") if w in pages]:
            srv = subprocess.Popen([sys.executable, "-m", "http.server", str(port[0]), "--bind", "127.0.0.1"],
                                   cwd=pages[which], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(1)
            try:
                p = subprocess.run(["node", js, "http://127.0.0.1:%d/" % port[0]], capture_output=True,
                                   text=True, cwd=ROOT, timeout=900)
                for r in lines_of(p.stdout):
                    res[which].setdefault(r["scene"], []).append(r)
            finally:
                srv.terminate()
            port[0] += 1
    for _ in range(2):
        once()
    return res, once


def main():
    abi = "x86_64"
    for a in sys.argv:
        if a.startswith("--abi:"):
            abi = a[6:]
    if len(sys.argv) >= 4 and sys.argv[1] == "android" and "--gpu" in sys.argv:
        apis = sys.argv[sys.argv.index("--gpu") + 1].split(",")
        res = android_gpu(apis, abi)
        print("\n".join(bench.gpu_lines(apis, res, 2, "`python3 tools/benchdevice.py android --gpu %s "
                                                       "--abi:%s` on the phone" % (",".join(apis), abi))))
        return
    if len(sys.argv) < 4 or sys.argv[1] not in ("android", "web") or "--compare" not in sys.argv:
        sys.exit(__doc__)
    ref = sys.argv[sys.argv.index("--compare") + 1]
    try:
        res, once = android(ref, abi) if sys.argv[1] == "android" else web(ref)
    finally:
        subprocess.run(["git", "worktree", "remove", "--force", os.path.join(OUT, "base")], cwd=ROOT)
    # (an emulator's and a browser's frame times move by a tenth from one run to the next, their
    # slowest frames by a beat of the screen; 0.99.31: anything worse, each tree run once more
    # before it fails)
    if "--check" in sys.argv and bench.report(res, ref, sys.argv[1], time_noise=0.25,
                                              frame_floor=True, say=False):
        print("benchdevice: worse once; each run again, to be sure", flush=True)
        once()
    worse = bench.report(res, ref, sys.argv[1], time_noise=0.25, frame_floor=True)
    if worse and "--check" in sys.argv:
        sys.exit(1)


if __name__ == "__main__":
    main()
