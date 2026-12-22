#!/usr/bin/env python3
"""A country's finer outline for retroui's land map (0.99.44): each country of Natural Earth's
1:10m admin-0 (public domain) -- its coast and borders as the 1:10m map has them, not simplified --
one small file a country:
    src/retroui/coast/<alpha-2>.bin    (as retroui/tilemap's `landTiles(fine = "OM")` reads it)
Maintainers only: the outputs are checked in. Needs Natural Earth's
ne_10m_admin_0_countries.geojson (github.com/nvkelso/natural-earth-vector, geojson/):
    python3 tools/gencoast.py ne_10m_admin_0_countries.geojson
The file is genregions.py's ("RRG1"), the country its one region: points in 1/10,000 degree for a
small country (about 11 m), 1/2,000 for the rest (about 55 m).

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""

import json, os, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from genregions import rings_of, unwrap, varint  # noqa: E402

OUT = os.path.join(HERE, "..", "src", "retroui", "coast")


def encode(code, features):
    xs = [pt[0] for f in features for r in rings_of(f["geometry"]) for pt in r]
    ys = [pt[1] for f in features for r in rings_of(f["geometry"]) for pt in r]
    if not xs:
        return None
    span = max(max(xs) - min(xs), max(ys) - min(ys))
    scale = 10000 if span < 3 else 2000
    p = features[0]["properties"]
    name = (p.get("NAME_EN") or p.get("NAME") or code).encode("utf-8")[:255]
    lon = p.get("longitude") or 0.0
    lat = p.get("latitude") or 0.0
    pts = bytearray()
    ring_offs = []
    for f in features:
        for r in rings_of(f["geometry"]):
            q = []
            for x, y in r:
                t = (int(round(x * scale)), int(round(y * scale)))
                if not q or q[-1] != t:
                    q.append(t)
            if len(q) < 4:
                continue
            ring_offs.append(len(pts))
            varint(len(q), pts)
            px = py = 0
            for x, y in q:
                varint(x - px, pts)
                varint(y - py, pts)
                px, py = x, y
    if not ring_offs:
        return None
    out = bytearray(b"RRG1")
    out += struct.pack("<HHI", scale, 1, len(ring_offs))
    cc = code.encode("utf-8")
    out += bytes([len(name)]) + name + bytes([len(cc)]) + cc
    out += struct.pack("<iiI", int(round(lon * scale)), int(round(lat * scale)), 0)
    for o in ring_offs + [len(pts)]:
        out += struct.pack("<I", o)
    out += struct.pack("<I", len(pts)) + pts
    return bytes(out)


def main():
    feats = json.load(open(sys.argv[1], encoding="utf-8"))["features"]
    by = {}
    for f in feats:
        p = f["properties"]
        code = p.get("ISO_A2_EH") or p.get("ISO_A2") or ""
        if len(code) != 2 or not code.isalpha():
            continue
        p["longitude"] = p.get("LABEL_X") or 0.0
        p["latitude"] = p.get("LABEL_Y") or 0.0
        by.setdefault(code.upper(), []).append(f)
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for code in sorted(by):
        fs = by[code]
        unwrap(fs)
        data = encode(code, fs)
        if data is None:
            continue
        with open(os.path.join(OUT, code.lower() + ".bin"), "wb") as f:
            f.write(data)
        total += len(data)
    print("coast:", len(by), "countries,", total // 1024, "KB in", OUT)


if __name__ == "__main__":
    main()
