#!/usr/bin/env python3
"""Every name the skill (skills/retroui) tells an app to call is one the kit exports: each call in
its code spans -- `name(` -- and each `module.name` is looked up in docs/api.txt (what
tools/apicheck.py writes). Lists those it cannot find and ends with 1 when there are any. Each
file SKILL.md points at (`references/x.md`) is there and not empty (0.99.40: 0.99.37 emptied one).

  python3 tools/skillnames.py

Names of Nim and its standard library, and of other packages the skill names, are in NOT_KIT.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# (Nim's and its standard library's, the system's, and the packages' that are not the kit's)
NOT_KIT = set("""
echo len add del delete insert high low inc dec ord chr min max abs sqrt sin cos tan floor ceil
round toInt toFloat float int string seq newSeq newSeqOfCap setLen contains find split strip join
int8 int16 int32 int64 uint uint8 uint16 uint32 uint64 float32 float64 byte char bool
startsWith endsWith replace format fmt parseInt parseFloat readFile writeFile fileExists dirExists
createDir removeFile getEnv putEnv existsEnv sleep epochTime now cpuTime getTime toUnix fromUnix
newTable initTable toTable hasKey getOrDefault mgetOrPut pairs items mitems mpairs keys values
quit assert doAssert discard result move sink lent copyMem zeroMem alloc dealloc cast addr unsafeAddr
compiles defined declared when typeof sizeof spawn sync newThread joinThread createThread
withLock initLock acquire release open close readLine lines write flush newException raise
parseJson to toJson percent encode decode sort sorted reversed filterIt mapIt anyIt allIt countIt
keepItIf toSeq zip count sum product isNil repr toLowerAscii toUpperAscii isDigit isAlphaAscii
splitWhitespace splitLines repeat align alignLeft formatFloat intToStr toHex parseHexInt
extractFilename changeFileExt splitFile parentDir absolutePath getAppDir getCurrentDir
getHomeDir getTempDir getConfigDir walkDir walkFiles execCmd execCmdEx execProcess startProcess
osproc staticRead staticExec gorge gorgeEx exec mkDir cpFile thisDir paramStr paramCount
commandLineParams newStringOfCap substr runes toRunes rune utf8 validateUtf8 hash rand randomize
initRand sample shuffle gauss clamp lerp ln log log10 exp pow hypot arctan2 degToRad radToDeg
inMilliseconds milliseconds seconds minutes hours days initDuration getMonoTime ticks
newChannel send recv tryRecv peek trySend async await waitFor asyncCheck newFuture complete
fail finished readAll get put getOrDefault withValue mget take hasKeyOrPut
GC_fullCollect GC_ref GC_unref getOccupiedMem getTotalMem getFreeMem
nimble nim requires task switch setCommand onThreadDestruction compileOption cmp
""".split()) | set(
  # (an app's own, in a page's example: what the app does there)
  "loadMore jump saveDoc editPerson canX xAllowed askX".split())


def kitNames():
    names, modules = set(), set()
    for l in open(os.path.join(ROOT, "docs", "api.txt"), encoding="utf-8"):
        if l.startswith("module "):
            modules.add(l.split()[1].split("/")[-1])
            continue
        m = re.match(r"\s+(?:proc|func|template|macro|iterator|method|converter|type|const|var|let)\s+`?([A-Za-z_]\w*)", l)
        if m:
            names.add(m.group(1))
        # (fields, enum values: "name: type" and "a, b, c" after a type)
        for f in re.findall(r"\b([A-Za-z_]\w*)\s*:", l):
            names.add(f)
        m = re.match(r"\s+type\s+\w+\s*=\s*enum\s+(.*)", l)
        if m:
            for v in re.findall(r"[A-Za-z_]\w*", m.group(1)):
                names.add(v)
    return names, modules


def otherNames():
    ## (the packages' exports, the examples' own helpers a skill page shows as theirs)
    names = set()
    for top in ("packages", "examples", "tests"):
        for d, _, fs in os.walk(os.path.join(ROOT, top)):
            for f in fs:
                if f.endswith(".nim"):
                    for m in re.finditer(r"^\s*(?:proc|func|template|macro|iterator)\s+`?([A-Za-z_]\w*)",
                                         open(os.path.join(d, f), encoding="utf-8",
                                              errors="replace").read(), re.M):
                        names.add(m.group(1))
    return names


def skillFiles():
    base = os.path.join(ROOT, "skills", "retroui")
    for d, _, fs in os.walk(base):
        for f in sorted(fs):
            if f.endswith(".md"):
                yield os.path.join(d, f)


def main():
    names, modules = kitNames()
    others = otherNames()
    missing = []
    for p in skillFiles():
        text = open(p, encoding="utf-8").read()
        # (a proc the page writes itself)
        own = set(re.findall(r"\bproc\s+([A-Za-z_]\w*)", text))
        spans = re.findall(r"`([^`\n]+)`", text) + re.findall(r"```nim\n(.*?)```", text, re.S)
        for span in spans:
            for m in re.finditer(r"(?<![\w.\"'])([a-z][A-Za-z0-9_]*)\(", span):
                n = m.group(1)
                if n in names or n in NOT_KIT or n in modules or n in own or n in others:
                    continue
                missing.append((os.path.relpath(p, ROOT), n))
    seen = set()
    for f, n in missing:
        if (f, n) in seen:
            continue
        seen.add((f, n))
        print("%s: %s" % (f, n))
    print("skillnames: %d names the skill calls that the kit does not export" % len(seen))
    base = os.path.join(ROOT, "skills", "retroui")
    gone = []
    for r in sorted(set(re.findall(r"references/[\w.-]+\.md", open(os.path.join(base, "SKILL.md"), encoding="utf-8").read()))):
        f = os.path.join(base, r)
        if not os.path.isfile(f) or os.path.getsize(f) < 200:
            gone.append(r)
            print("skills/retroui/%s: SKILL.md points at it, and it is missing or empty" % r)
    sys.exit(1 if seen or gone else 0)


if __name__ == "__main__":
    main()
