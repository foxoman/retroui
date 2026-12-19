#!/usr/bin/env python3
"""What tools/heldblocks.c wrote, read (0.99.39): the big blocks an app still held, grouped by
where they were made -- the app's and the kit's calls, not the allocator's --, the most memory
first; with several dumps, each place's memory in the first and the last, so what grows shows.

  python3 tools/heldblocks.py build/app build/big.*          (the last dump; growth since the first)
  python3 tools/heldblocks.py build/app build/big.* --top 40

Needs addr2line (binutils) and an app built with --debugger:native and without PIE (see
tools/heldblocks.c).

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import subprocess
import sys

# (frames that say nothing of who asked: the allocator's, Nim's seq and string runtime)
SKIP = ("system::", "nimCopy", "eqdup", "eqcopy", "eqsink", "eqwasMoved", "newSeq", "setLen",
        "alloc", "rawAlloc", "prepareSeqAdd", "nimNewObj", "nimPrepareStrMutation", "??")


def read_dump(path):
    """{stack: (bytes, blocks)} of one dump"""
    held = {}
    with open(path, "rb") as f:
        for raw in f:
            line = raw.decode("ascii", "replace").split()
            if not line or line[0] == "total" or not line[0].isdigit():
                continue
            size, stack = int(line[0]), tuple(line[1:])
            b, n = held.get(stack, (0, 0))
            held[stack] = (b + size, n + 1)
    return held


def resolve(binary, addrs):
    """{address: [function (file:line), ...]} -- inlined calls each as its own frame"""
    out = {}
    addrs = sorted(addrs)
    for i in range(0, len(addrs), 500):
        part = addrs[i:i + 500]
        # (a marker after each address: inlined frames make the count of lines vary)
        args = []
        for a in part:
            args += [a, "0x0"]
        r = subprocess.run(["addr2line", "-f", "-C", "-i", "-e", binary] + args,
                           capture_output=True, text=True)
        lines = r.stdout.splitlines()
        k = 0
        for a in part:
            frames = []
            while k + 1 < len(lines) and not (lines[k] == "??" and lines[k + 1].startswith("??:0")
                                              and len(frames) > 0):
                fn, at = lines[k], lines[k + 1]
                k += 2
                frames.append("%s (%s)" % (fn.split("(")[0], at.rsplit("/", 1)[-1].split(" ")[0]))
            k += 2      # (the marker's two lines)
            out[a] = frames
    return out


def place_of(stack, names, depth):
    """the first `depth` frames of a stack that are not the allocator's"""
    got = []
    for a in stack:
        for fr in names.get(a, []):
            if fr.startswith(SKIP) or "/lib/system" in fr:
                continue
            got.append(fr)
            if len(got) == depth:
                return got
    return got or ["(unknown)"]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    top = 25
    if "--top" in sys.argv:
        top = int(sys.argv[sys.argv.index("--top") + 1])
        args = [a for a in args if a != str(top)]
    if len(args) < 2:
        print(__doc__.strip())
        sys.exit(2)
    binary, dumps = args[0], sorted(args[1:])
    first, last = read_dump(dumps[0]), read_dump(dumps[-1])
    addrs = {a for st in list(first) + list(last) for a in st}
    names = resolve(binary, addrs)
    # (grouped by the place: the same three frames, whatever the allocator's calls under them)
    def grouped(held):
        g = {}
        for st, (b, n) in held.items():
            key = tuple(place_of(st, names, 3))
            ob, on = g.get(key, (0, 0))
            g[key] = (ob + b, on + n)
        return g
    g0, g1 = grouped(first), grouped(last)
    total = sum(b for b, _ in g1.values())
    print("%s: %.1f MB held in %d big blocks (%d places)" %
          (dumps[-1], total / 1e6, sum(n for _, n in g1.values()), len(g1)))
    if len(dumps) > 1:
        print("  (since %s: %+.1f MB)" % (dumps[0], (total - sum(b for b, _ in g0.values())) / 1e6))
    print()
    for key, (b, n) in sorted(g1.items(), key=lambda kv: -kv[1][0])[:top]:
        grew = ""
        if len(dumps) > 1:
            grew = "  %+.1f MB" % ((b - g0.get(key, (0, 0))[0]) / 1e6)
        print("%8.1f MB  %4d blocks%s" % (b / 1e6, n, grew))
        for fr in key:
            print("            " + fr)


if __name__ == "__main__":
    main()
