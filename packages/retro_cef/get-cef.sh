#!/bin/sh
# get-cef.sh [DIR]: the newest stable CEF for Linux x64 -- its "minimal" distribution, what an app
# needs -- from cef-builds.spotifycdn.com (its sha1 checked against the site's index), unpacked
# into DIR (build/cef). The CEF folder is printed last: build with -d:cefRoot=THAT, and copy its
# Release/* and Resources/* beside the program.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -eu
dir=${1:-build/cef}
mkdir -p "$dir"
python3 - "$dir" <<'PY'
import hashlib, json, os, sys, tarfile, urllib.parse, urllib.request
dir = sys.argv[1]
base = "https://cef-builds.spotifycdn.com/"
idx = json.load(urllib.request.urlopen(base + "index.json"))
pick = None
for v in idx["linux64"]["versions"]:
    if v.get("channel") != "stable":
        continue
    pick = next((f for f in v["files"] if f["type"] == "minimal"), None)
    if pick:
        break
if not pick:
    sys.exit("get-cef: no stable minimal distribution in the index")
name = pick["name"]
path = os.path.join(dir, name)
if not os.path.exists(path):
    data = urllib.request.urlopen(base + urllib.parse.quote(name)).read()
    if hashlib.sha1(data).hexdigest() != pick["sha1"]:
        sys.exit("get-cef: %s is not what the index says (sha1)" % name)
    with open(path, "wb") as f:
        f.write(data)
# (0.99.35: the archives are .tar.xz now, .tar.bz2 before -- the folder is the name before ".tar.")
root = os.path.join(dir, name.rsplit(".tar.", 1)[0])
if not os.path.isdir(root):
    with tarfile.open(path) as t:
        t.extractall(dir, filter="data")
print(os.path.abspath(root))
PY
