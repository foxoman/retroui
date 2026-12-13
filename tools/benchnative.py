#!/usr/bin/env python3
"""The kit beside the systems' own toolkits: the same list -- 100,000 rows of three texts,
scrolled 8 pixels a frame for 600 frames after a second at rest -- made with each kit this
machine can build (bench/native/), and with Retro Nim UI (tools/bench.nim's "list" scene), each
run 3 times; the medians of the time to the first frame, the processor's time a frame and the
memory held at most, side by side.

    python3 tools/benchnative.py                 # the table on the standard output
    python3 tools/benchnative.py --runs 5 --json build/bench/native.json

Which kits: GTK 4 and Qt 6 where pkg-config finds them (Linux), Win32 on Windows (MinGW's gcc
or cl), SwiftUI on macOS (swiftc), Flutter where `flutter` is on the PATH (its Linux desktop
build). (0.99.25) The immediate-mode kits too, on Linux: Dear ImGui (tools/compare/imgui-list,
its library fetched at IMGUI_TAG into build/bench/native/imgui-src, drawn by OpenGL in an X11
window) where git, c++, X11's and EGL's headers are, egui (tools/compare/egui-list, eframe's
OpenGL) where cargo is -- and the kit drawn by OpenGL too (RETRO_GPU=1) beside its own drawing,
as those two have no drawing on the processor. On
Linux with no screen, on Xvfb -- software drawing for every kit alike (Mesa's llvmpipe for those
drawn by OpenGL). In a GitHub run the table goes to the run's summary too. Developed by Sultan
Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import json, os, platform, shutil, statistics, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "bench", "native")
OUT = os.path.join(ROOT, "build", "bench", "native")
IMGUI_TAG = "v1.91.5"
sys.path.insert(0, os.path.join(ROOT, "tools"))
import bench  # (the kit's own: its build and its screen)


def have(cmd):
    return shutil.which(cmd) is not None


def pkg(name):
    try:
        return subprocess.run(["pkg-config", "--cflags", "--libs", name], capture_output=True,
                              text=True, check=True).stdout.split()
    except (OSError, subprocess.CalledProcessError):
        return None


def builds():
    """[(kit, [command to run])] of those that built here."""
    os.makedirs(OUT, exist_ok=True)
    made = []
    system = platform.system()

    def cc(kit, args, exe):
        try:
            subprocess.run(args, check=True, cwd=SRC)
            made.append((kit, [exe]))
        except (OSError, subprocess.CalledProcessError) as e:
            print("%s: not built (%s)" % (kit, e), file=sys.stderr)

    if system == "Linux":
        g = pkg("gtk4")
        if g:
            cc("GTK 4", ["cc", "gtk4.c", "-O2", "-o", os.path.join(OUT, "gtk4")] + g, os.path.join(OUT, "gtk4"))
        q = pkg("Qt6Widgets")
        if q:
            cc("Qt 6", ["c++", "-std=c++17", "-fPIC", "qt6.cpp", "-O2", "-o", os.path.join(OUT, "qt6")] + q,
               os.path.join(OUT, "qt6"))
        if have("flutter"):
            proj = os.path.join(OUT, "flutter_list")
            try:
                if not os.path.isdir(proj):
                    subprocess.run(["flutter", "create", "--platforms=linux", "--project-name",
                                    "flutter_list", proj], check=True, capture_output=True)
                shutil.copy(os.path.join(SRC, "flutter_main.dart"), os.path.join(proj, "lib", "main.dart"))
                subprocess.run(["flutter", "build", "linux", "--release"], cwd=proj, check=True)
                exe = os.path.join(proj, "build", "linux", "x64", "release", "bundle", "flutter_list")
                made.append(("Flutter", [exe]))
            except (OSError, subprocess.CalledProcessError) as e:
                print("Flutter: not built (%s)" % e, file=sys.stderr)
        # (0.99.25: the immediate-mode kits)
        if have("git") and have("c++"):
            src = os.path.join(OUT, "imgui-src")
            try:
                if not os.path.isdir(src):
                    subprocess.run(["git", "clone", "-q", "--depth", "1", "--branch", IMGUI_TAG,
                                    "https://github.com/ocornut/imgui.git", src], check=True)
                parts = [os.path.join(src, f) for f in ("imgui.cpp", "imgui_draw.cpp", "imgui_tables.cpp",
                                                         "imgui_widgets.cpp")]
                parts.append(os.path.join(src, "backends", "imgui_impl_opengl3.cpp"))
                exe = os.path.join(OUT, "imgui")
                cc("Dear ImGui (OpenGL)", ["c++", "-std=c++17", "-O2",
                                           os.path.join(ROOT, "tools", "compare", "imgui-list", "imgui_list.cpp")] +
                   parts + ["-I" + src, "-I" + os.path.join(src, "backends"), "-I" + SRC, "-lX11", "-lEGL",
                            "-lGL", "-ldl", "-o", exe], exe)
            except (OSError, subprocess.CalledProcessError) as e:
                print("Dear ImGui: not built (%s)" % e, file=sys.stderr)
        if have("cargo"):
            target = os.path.join(OUT, "egui-target")
            try:
                subprocess.run(["cargo", "build", "--release", "--manifest-path",
                                os.path.join(ROOT, "tools", "compare", "egui-list", "Cargo.toml"),
                                "--target-dir", target], check=True)
                made.append(("egui (OpenGL)", [os.path.join(target, "release", "egui-list")]))
            except (OSError, subprocess.CalledProcessError) as e:
                print("egui: not built (%s)" % e, file=sys.stderr)
    elif system == "Windows":
        exe = os.path.join(OUT, "win32.exe")
        if have("gcc"):
            cc("Win32", ["gcc", "win32.c", "-O2", "-mwindows", "-lcomctl32", "-lpsapi", "-o", exe], exe)
        elif have("cl"):
            cc("Win32", ["cl", "/O2", "/nologo", "win32.c", "/Fe:" + exe, "user32.lib", "comctl32.lib",
                         "psapi.lib", "/link", "/SUBSYSTEM:WINDOWS"], exe)
    elif system == "Darwin" and have("swiftc"):
        exe = os.path.join(OUT, "swiftui")
        cc("SwiftUI", ["swiftc", "-O", "-parse-as-library", "swiftui.swift", "-o", exe], exe)
    return made


def runOne(cmd, env):
    try:
        p = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=180)
    except subprocess.TimeoutExpired:
        return None
    line = [l for l in p.stdout.splitlines() if l.startswith("{")]
    return json.loads(line[-1]) if line else None


def main():
    runs = 3
    out_json = None
    args = sys.argv[1:]
    for i, a in enumerate(args):
        if a == "--runs": runs = int(args[i + 1])
        if a == "--json": out_json = args[i + 1]
    kits = builds()
    ours = bench.exe_name("bench")
    bench.build(ROOT, ours)
    env = dict(os.environ)
    xvfb = bench.screen(env)
    res = {}
    try:
        for _ in range(runs):
            r = bench.run(ours, "list", env, False)
            if r: res.setdefault("Retro Nim UI", []).append(r)
            if platform.system() == "Linux":
                # (0.99.25: drawn by OpenGL too -- Mesa's, as the immediate-mode kits are)
                r = bench.run(ours, "list", dict(env, RETRO_GPU="1", RETRO_GPU_API="gl"), False)
                if r: res.setdefault("Retro Nim UI (OpenGL)", []).append(r)
            for kit, cmd in kits:
                r = runOne(cmd, env)
                if r: res.setdefault(kit, []).append(r)
    finally:
        if xvfb: xvfb.terminate()
    def m(kit, key):
        v = [r[key] for r in res.get(kit, []) if key in r]
        return statistics.median(v) if v else float("nan")
    lines = ["| Kit (%s) | Start to the first frame | A frame scrolling (processor) | Memory at most |"
             % platform.system(), "|---|---|---|---|"]
    for kit in res:
        lines.append("| %s | %.0f ms | %.2f ms | %.1f MB |" % (kit, m(kit, "startupMs"),
                     m(kit, "cpuMsPerFrame"), m(kit, "peakKb") / 1024))
    table = "\n".join(lines)
    print(table)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write("### The same list in each kit\n\n" + table + "\n\n")
    if out_json:
        with open(out_json, "w") as f:
            json.dump({k: {"startupMs": m(k, "startupMs"), "cpuMsPerFrame": m(k, "cpuMsPerFrame"),
                           "peakKb": m(k, "peakKb")} for k in res}, f, indent=1)


if __name__ == "__main__":
    main()
