#!/usr/bin/env python3
"""A country's regions for retroui's map view (0.99.43): the first-level parts of each country --
states, provinces, governorates -- from Natural Earth's 1:10m admin-1 (public domain), simplified
with their shared borders kept (mapshaper), one small file a country:

    src/retroui/regions/<alpha-2>.bin    (as retroui/mapview's `regionShapes` reads it)

Maintainers only: the outputs are checked in. Needs node's mapshaper (npm install mapshaper) and
Natural Earth's ne_10m_admin_1_states_provinces.geojson (github.com/nvkelso/natural-earth-vector,
geojson/):

    python3 tools/genregions.py ne_10m_admin_1_states_provinces.geojson [path/to/mapshaper]

The file: "RRG1", the scale (u16: points in 1/scale degree), the count of regions and of rings
(u16, u32); then each region: its name and its ISO 3166-2 code (a byte's length, UTF-8), its
label's longitude and latitude (i32) and its first ring (u32) -- a country across the date line
on one side of it (its longitudes past -180 or 180); the rings' first bytes (u32 each,
one more at the end); then the points: per ring its count, then the steps from the point before
(from 0, 0), zigzag varints -- as worlddata's.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import json, os, struct, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "src", "retroui", "regions")


def zig(v):
    return (v << 1) ^ (v >> 63) if v < 0 else v << 1


def varint(v, out):
    v = zig(v)
    while v >= 0x80:
        out.append((v & 0x7F) | 0x80)
        v >>= 7
    out.append(v)


def rings_of(geom):
    if geom is None:
        return []
    if geom["type"] == "Polygon":
        return geom["coordinates"]
    if geom["type"] == "MultiPolygon":
        return [r for p in geom["coordinates"] for r in p]
    return []


def unwrap(features):
    """(a country across the date line -- Alaska's Aleutians, Russia's east, Fiji --: its points on
    one side of it, so it is drawn whole, not round the world)"""
    xs = [pt[0] for f in features for r in rings_of(f["geometry"]) for pt in r]
    if not xs or max(xs) - min(xs) <= 180:
        return
    west = sum(1 for x in xs if x < 0) >= len(xs) / 2
    def fix(r):
        for pt in r:
            if west and pt[0] > 0:
                pt[0] -= 360
            elif not west and pt[0] < 0:
                pt[0] += 360
    for f in features:
        for r in rings_of(f["geometry"]):
            fix(r)
        p = f["properties"]
        lon = p.get("longitude") or 0.0
        if west and lon > 0:
            p["longitude"] = lon - 360
        elif not west and lon < 0:
            p["longitude"] = lon + 360


def encode(features):
    # (the scale: 1/1000 degree for a small country -- Bahrain, Singapore --, else 1/100)
    xs = [pt[0] for f in features for r in rings_of(f["geometry"]) for pt in r]
    ys = [pt[1] for f in features for r in rings_of(f["geometry"]) for pt in r]
    if not xs:
        return None
    span = max(max(xs) - min(xs), max(ys) - min(ys))
    scale = 1000 if span < 6 else 100
    head = bytearray(b"RRG1")
    regs = bytearray()
    starts = []
    pts = bytearray()
    ring_offs = []
    feats = sorted(features, key=lambda f: (f["properties"].get("iso_3166_2") or "", f["properties"].get("name") or ""))
    for f in feats:
        p = f["properties"]
        name = (p.get("name_en") or p.get("name") or "").encode("utf-8")[:255]
        code = (p.get("iso_3166_2") or "").encode("utf-8")[:255]
        lon = p.get("longitude") or 0.0
        lat = p.get("latitude") or 0.0
        regs += bytes([len(name)]) + name + bytes([len(code)]) + code
        regs += struct.pack("<iiI", int(round(lon * scale)), int(round(lat * scale)), len(ring_offs))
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
    head += struct.pack("<HHI", scale, len(feats), len(ring_offs))
    tail = bytearray()
    for o in ring_offs + [len(pts)]:
        tail += struct.pack("<I", o)
    return bytes(head + regs + tail + struct.pack("<I", len(pts)) + pts)


def main():
    src = sys.argv[1]
    ms = sys.argv[2] if len(sys.argv) > 2 else "mapshaper"
    work = tempfile.mkdtemp(prefix="regions-")
    split = os.path.join(work, "split")
    os.makedirs(split)
    subprocess.run([ms, src, "-filter-fields", "name,name_en,iso_3166_2,iso_a2,latitude,longitude",
                    "-split", "iso_a2", "-o", split + "/", "format=geojson"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for fn in sorted(os.listdir(split)):
        cc = fn[:-5]
        if len(cc) != 2 or not cc.isalpha():
            continue
        simp = os.path.join(work, cc + ".s.json")
        # (the shared borders kept: neighbours meet; a few hundred points a region at most)
        subprocess.run([ms, os.path.join(split, fn), "-simplify", "12%", "weighted", "keep-shapes",
                        "-filter-islands", "min-vertices=4", "-o", simp, "format=geojson"], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        feats = json.load(open(simp, encoding="utf-8"))["features"]
        unwrap(feats)
        data = encode(feats)
        if data is None:
            continue
        with open(os.path.join(OUT, cc.lower() + ".bin"), "wb") as f:
            f.write(data)
        total += len(data)
    print("regions:", total // 1024, "KB in", OUT)


if __name__ == "__main__":
    main()
