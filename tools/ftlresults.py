#!/usr/bin/env python3
"""The device check's lines from Firebase Test Lab (0.99.4, .github/workflows/devices.yml): each
Game Loop scenario's results file (game_loop_results/results_scenario_N.json -- the lines the
app wrote, PASS, FAIL and INFO) found under DIR, said with its device and scenario. Fails when a
line is a FAIL, when a scenario wrote nothing, or when Test Lab's run failed (STATUS not 0: a
crash, a timeout).

    python3 tools/ftlresults.py DIR STATUS [NAME]

(0.99.17) NAME: the check's (javacheck's scenarios said by number; devicecheck's 1 OpenGL ES, 2
Vulkan).

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
"""
import os, re, sys

root, status = sys.argv[1], int(sys.argv[2])
name = sys.argv[3] if len(sys.argv) > 3 else "devicecheck"
found = failed = 0
for dirpath, _, files in sorted(os.walk(root)):
    for f in sorted(files):
        m = re.match(r"results_scenario_(\d+)\.json$", f)
        if not m:
            continue
        found += 1
        device = os.path.relpath(dirpath, root).split(os.sep)
        device = device[1] if len(device) > 1 else device[0]
        scenario = ("scenario " + m.group(1) if name != "devicecheck"
                    else "OpenGL ES" if m.group(1) == "1" else "Vulkan" if m.group(1) == "2" else m.group(1))
        lines = open(os.path.join(dirpath, f), errors="replace").read().splitlines()
        print("== %s, %s: %d lines" % (device, scenario, len(lines)))
        if not lines:
            print("FAIL no lines written")
            failed += 1
        for line in lines:
            print("  " + line)
            if line.startswith("FAIL"):
                failed += 1
if found == 0:
    print("FAIL no results came back from Test Lab")
    failed += 1
if status != 0:
    print("FAIL Test Lab's run ended with %d (a crash or a timeout: see ftl.log)" % status)
    failed += 1
print("%s on real devices: %d failed" % (name, failed))
sys.exit(1 if failed else 0)
