#!/usr/bin/env python3
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""The kit's own profile, src/retroui/kit.profile.z (0.99.49): which of its functions run often, so
that Clang makes those fast in every release build of an app (`retroapk`; retroui/pgolearn).

    python3 tools/kitprofile.py            # before a release: 20 minutes on two cores
    python3 tools/kitprofile.py gallery    # from these examples only

Examples are built with Clang's counters and run as people use them (RETRO_SMOKE), in a computer's
window and in a phone's, in every look, with a home of their own. What they counted is merged, the
functions that never ran and the examples' own left out, the kit's folder in the names a {K} that
the build puts back (Nim writes a module's path into its C names). It takes Clang, llvm-profdata and
a screen (or xvfb-run). An old profile does no harm: a function that changed is compiled as without
one.
"""
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import zlib

root = pathlib.Path(__file__).resolve().parent.parent
APPS = ["gallery", "ledger", "notepad", "sevenguis", "charts", "tasks", "filemanager", "dial", "invoice"]
LOOKS = ["classic", "glass", "gloss", "harmony", "web", "lumen"]
KIT = "OOZsrcZretrouiZ"          # (src/retroui/ as Nim writes it from examples/)

apps = sys.argv[1:] or APPS
own = {p.stem for p in (root / "examples").iterdir()}
tmp = pathlib.Path(tempfile.mkdtemp(prefix="kitprofile"))
screen = [] if os.environ.get("DISPLAY") else ["xvfb-run", "-a", "-s", "-screen 0 1280x1024x24"]
raws = []
try:
    for app in apps:
        exe = tmp / app
        subprocess.run(["nim", "c", "-d:release", "-d:useMalloc", "--cc:clang", "--hints:off", "--warnings:off",
                        # (the counters are put in before anything is optimized: built quickly)
                        "--clang.options.speed:-O1", "--passC:-fprofile-instr-generate",
                        "--passL:-fprofile-instr-generate", f"--nimcache:{tmp}/nc", f"-o:{exe}",
                        f"examples/{app}.nim"], cwd=root, check=True)
        for i, look in enumerate(LOOKS):
            home = tmp / "home"
            shutil.rmtree(home, ignore_errors=True)
            home.mkdir()
            env = dict(os.environ, HOME=str(home), RETRO_LOOK=look, RETRO_SMOKE="6", RETRO_SMOKE_STAY="1",
                       RETRO_SMOKE_SEED=str(i + 1), LLVM_PROFILE_FILE=str(tmp / f"{app}-{look}.profraw"))
            for k in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
                env[k] = str(home / k.lower())
            if i % 2: env.update(RETRO_SIZE="412x892", RETRO_TOUCH="1")
            try: subprocess.run(screen + [str(exe)], env=env, cwd=home, timeout=60, capture_output=True)
            except subprocess.TimeoutExpired: pass
            raw = tmp / f"{app}-{look}.profraw"
            if raw.exists() and raw.stat().st_size: raws.append(str(raw))
            else: print(f"{app} in {look}: said nothing")
        shutil.rmtree(tmp / "nc", ignore_errors=True)
        exe.unlink()
        print(f"{app}: run")
    text = tmp / "kit.proftext"
    subprocess.run(["llvm-profdata", "merge", "-sparse", "--text", "-o", str(text)] + raws, check=True)
    kept = []
    blocks = [b.strip("\n") for b in re.split(r"\n\s*\n", text.read_text())]
    for b in blocks:
        if not b.strip(): continue
        lines = [l for l in b.split("\n") if not l.startswith("#") and not l.startswith(":")]
        name = lines[0]
        file, _, func = name.rpartition(":")
        module = func.rpartition("__")[2] if "__" in func else ""
        if file.startswith("@m") or module.split("Z")[0] in own: continue      # (the example's own)
        lines[0] = name.replace("__" + KIT, "__{K}")
        kept.append("\n".join(lines))
    out = ":fe\n" + "\n\n".join(kept) + "\n"
    packed = zlib.compress(out.encode(), 9)
    (root / "src/retroui/kit.profile.z").write_bytes(packed)
    print(f"kit.profile.z: {len(kept)} functions, {len(packed)} bytes")
finally:
    shutil.rmtree(tmp, ignore_errors=True)
