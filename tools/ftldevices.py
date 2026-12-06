#!/usr/bin/env python3
"""The devices the device check runs on in Firebase Test Lab (0.99.4,
.github/workflows/devices.yml), from its catalog (`gcloud firebase test android models list
--format=json`): the physical phone, tablet and TV with arm64 and the newest Android each --
written as the workflow's output `devices=model=X,version=Y;...`. A kind the catalog has none
of is left out, and said on stderr.

    python3 tools/ftldevices.py models.json

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
"""
import json, sys


def kind(m):
    f = (m.get("formFactor") or "").upper()
    name = ((m.get("name") or "") + " " + (m.get("codename") or "")).lower()
    if f in ("TV", "TELEVISION") or " tv" in " " + name or "google tv" in name:
        return "tv"
    if f == "TABLET":
        return "tablet"
    if f == "PHONE":
        return "phone"
    return ""


def newest(m):
    vs = [int(v) for v in m.get("supportedVersionIds", []) if str(v).isdigit()]
    return max(vs) if vs else 0


models = json.load(open(sys.argv[1]))
best = {}
for m in models:
    if (m.get("form") or "").upper() != "PHYSICAL":
        continue
    if "arm64-v8a" not in (m.get("supportedAbis") or []):
        continue
    k = kind(m)
    if not k:
        continue
    if k not in best or newest(m) > newest(best[k]):
        best[k] = m
picked = []
for k in ("phone", "tablet", "tv"):
    if k in best:
        m = best[k]
        picked.append("model=%s,version=%d" % (m["id"], newest(m)))
        print("%s: %s %s, Android API %d" % (k, m.get("manufacturer", ""), m.get("name", m["id"]), newest(m)),
              file=sys.stderr)
    else:
        print("%s: none in the catalog" % k, file=sys.stderr)
if not picked:
    sys.exit("ftldevices: no physical arm64 device in the catalog")
print("devices=" + ";".join(picked))
