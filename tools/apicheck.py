#!/usr/bin/env python3
"""Keeps the kit's API: what an app can call stays callable from one release to the next.

Every module the docs tell an app to import (as tools/namescheck.py finds them), with
`import retroui`, is put in one program; `nim jsondoc --project` lists what each exports. The
list is written to docs/api.txt, one line a name: a proc, a template, a macro or an iterator with
its parameters and what it gives, a type with its exported fields or an enum's values, a
constant, a variable. `check` compares what the kit exports now with that list (the last
release's) and names what an app that used it would no longer build with:

  - a proc gone, or one whose parameters changed: one of the same name must take the same
    parameters, in their order, with the same types, and give the same -- parameters added
    after them, each with a default, are fine;
  - a type, a constant, a variable gone; an object's exported field gone; an enum's value gone;
  - (0.99.20) one name spelled two ways: Nim reads `checkBox` and `checkbox` as one name (all but
    its first letter, without `_`, in any case), so the kit spells each one way. A name spelled
    again another way is not missed: an app's call still finds it.

Something taken out on purpose is named in docs/api-breaks.txt (its module, its name, why),
and stays out of the next list.

    python3 tools/apicheck.py check      what an app would miss (exit 1 when anything)
    python3 tools/apicheck.py write      docs/api.txt made again from what is exported now

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import collections
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import namescheck  # noqa: E402  (the modules an app imports, as the docs name them)

LIST = os.path.join(ROOT, "docs", "api.txt")
BREAKS = os.path.join(ROOT, "docs", "api-breaks.txt")
CALLS = {"skProc": "proc", "skFunc": "proc", "skMethod": "proc", "skTemplate": "template",
         "skMacro": "macro", "skIterator": "iterator", "skConverter": "converter"}
NAMES = {"skType": "type", "skConst": "const", "skVar": "var", "skLet": "let"}


def squeeze(s):
    return re.sub(r"\s+", " ", s or "").strip()


def exported():
    """{module: [line, ...]} of what the kit exports now."""
    mods = namescheck.modules()
    prog = os.path.join(ROOT, "src", "zz_apicheck.nim")
    with open(prog, "w") as f:
        f.write("import retroui\nimport retroui/[%s]\n" % ", ".join(mods))
    out = tempfile.mkdtemp(prefix="apicheck-")
    try:
        r = subprocess.run(["nim", "jsondoc", "--hints:off", "--warnings:off", "-d:ssl", "--project",
                            "--outdir:" + out, prog], cwd=ROOT, capture_output=True, text=True)
    finally:
        os.remove(prog)
    if r.returncode != 0:
        # (0.99.16: a module the doc build cannot read is said, not passed over -- its exports
        # were missing from the list without a word)
        errs = [l for l in (r.stdout + r.stderr).splitlines() if "Error:" in l]
        sys.exit("apicheck: the kit's modules did not build for their docs:\n  " +
                 "\n  ".join(errs[:20] or (r.stdout + r.stderr).splitlines()[-20:]))
    result = collections.defaultdict(set)
    for p in glob.glob(os.path.join(out, "**", "*.json"), recursive=True):
        m = os.path.relpath(p, out)[:-5].replace(os.sep, "/")
        if m in ("theindex", "zz_apicheck") or "/private/" in "/" + m:
            continue
        # (the kit's own modules: retroui, retroui/x, retroui/uirelays/x)
        if not (m == "retroui" or m.startswith("retroui/")):
            continue
        try:
            with open(p, encoding="utf-8", errors="replace") as f:
                d = json.load(f)
        except ValueError:
            continue
        for e in d.get("entries", []):
            t = e.get("type")
            name = e.get("name", "")
            if t in CALLS:
                sig = e.get("signature") or {}
                # (0.99.42: a generic parameter of one type -- `[S: TextStyle]`, made generic so
                # that a call naming every argument finds one overload -- is that type to a caller:
                # listed both ways)
                one = {g.get("name"): squeeze(g.get("types", "")) for g in sig.get("genericParams", [])
                       if re.fullmatch(r"[A-Z]\w*", squeeze(g.get("types", "")))
                       and not squeeze(g.get("types", "")).startswith("Some")}
                args = []
                plain = []
                for a in sig.get("arguments", []):
                    typ = squeeze(a.get("type", ""))
                    s0 = a["name"] + (": " + one.get(typ, typ) if typ else "")
                    if "default" in a:
                        s0 += " = " + squeeze(a["default"])
                    plain.append(s0)
                    s = a["name"] + (": " + typ if typ else "")
                    if "default" in a:
                        s += " = " + squeeze(a["default"])
                    args.append(s)
                ret = squeeze(sig.get("return", ""))
                result[m].add("%s %s(%s)%s" % (CALLS[t], name, "; ".join(args),
                                                ": " + ret if ret else ""))
                if plain != args:
                    result[m].add("%s %s(%s)%s" % (CALLS[t], name, "; ".join(plain),
                                                    ": " + one.get(ret, ret) if ret else ""))
            elif t in NAMES:
                line = "%s %s" % (NAMES[t], name)
                if t == "skType":
                    code = re.sub(r"##.*", "", e.get("code", ""))
                    em = re.search(r"=\s*(?:\{\.[^}]*\.\}\s*)?enum\b", code)
                    if em:
                        body = re.sub(r"\{\.[^}]*\.\}", "", code[em.end():])
                        body = re.sub(r'"[^"]*"', "", body)
                        vals = re.findall(r"(?:^|[,\n])\s*([A-Za-z_][A-Za-z0-9_]*)", body)
                        if vals:
                            line += " enum: " + " ".join(dict.fromkeys(vals))
                    else:
                        fields = re.findall(r"([A-Za-z_][A-Za-z0-9_]*)\*", code.split("=", 1)[-1])
                        if fields:
                            line += " fields: " + " ".join(dict.fromkeys(fields))
                result[m].add(line)
    shutil.rmtree(out, ignore_errors=True)
    return {m: sorted(v) for m, v in result.items()}


def read_list(path):
    have = collections.defaultdict(list)
    if not os.path.exists(path):
        return have
    mod = None
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            if line.startswith("module "):
                mod = line[7:].strip()
            elif mod and line.startswith("  "):
                have[mod].append(line.strip())
    return have


def write_list(api):
    with open(LIST, "w", encoding="utf-8") as f:
        f.write("# The kit's API as an app sees it: every module the docs name, what it exports\n"
                "# (tools/apicheck.py write). A release keeps all of it callable: tools/apicheck.py\n"
                "# check names what it would miss; what goes on purpose is in docs/api-breaks.txt.\n")
        for m in sorted(api):
            f.write("\nmodule %s\n" % m)
            for line in api[m]:
                f.write("  %s\n" % line)


def parse_call(line):
    """('proc', name, [(argname, type, has default)], return) of a call's line."""
    m = re.match(r"(\w+) (`[^`]+`|[^\s(]+)\((.*)\)(?:: (.*))?$", line)
    if not m:
        return None
    kind, name, args, ret = m.group(1), m.group(2), m.group(3), m.group(4) or ""
    # (a result given as it is kept -- `lent T` -- is a T to the caller: its calls build as before)
    if ret.startswith("lent "):
        ret = ret[5:]
    parts = []
    depth = 0
    cur = ""
    for ch in args:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == ";" and depth == 0:
            parts.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur.strip())
    out = []
    for p in parts:
        head, eq, dflt = p.partition(" = ")
        nm, _, typ = head.partition(": ")
        typ = typ.strip()
        # (0.99.21: a parameter taken over -- `sink T` -- takes what a T took: its calls build as before)
        if typ.startswith("sink "):
            typ = typ[5:]
        out.append((nm.strip(), typ, bool(eq)))
    return kind, name, out, ret


def call_kept(old, news):
    """Whether one of `news` (the same name's lines now) takes what `old` took."""
    o = parse_call(old)
    if o is None:
        return old in news
    for n in news:
        p = parse_call(n)
        if p is None or p[0] != o[0] or p[3] != o[3]:
            continue
        oa, na = o[2], p[2]
        if len(na) < len(oa):
            continue
        ok = True
        for i, (nm, typ, dflt) in enumerate(oa):
            n_nm, n_typ, n_dflt = na[i]
            # (a type written out now for one it took from its default is the same)
            if nm != n_nm or (typ and n_typ and typ != n_typ) or (dflt and not n_dflt):
                ok = False
                break
        if ok and all(d for (_, _, d) in na[len(oa):]):
            return True
    return False


def nim_key(name):
    """A name as Nim reads it: its first letter as written, the rest without `_`, in any case."""
    return name[:1] + name[1:].replace("_", "").lower()


def spellings(api):
    """The names the kit exports spelled two ways (Nim's one name)."""
    seen = collections.defaultdict(set)
    for m, lines in api.items():
        for l in lines:
            parts = l.split(" ", 1)
            if len(parts) == 2:
                name = re.split(r"[(\s]", parts[1], maxsplit=1)[0].strip("`").rstrip(":*=")
                seen[nim_key(name)].add((name, m))
    out = []
    for k, v in sorted(seen.items()):
        if len({n for n, _ in v}) > 1:
            out.append(", ".join("%s (%s)" % (n, m) for n, m in sorted(v)))
    return out


def breaks():
    out = set()
    if os.path.exists(BREAKS):
        with open(BREAKS, encoding="utf-8") as f:
            for line in f:
                line = line.split("#", 1)[0].strip()
                if line:
                    mod, _, name = line.partition(" ")
                    out.add((mod, nim_key(name.split()[0]) if name else ""))
    return out


def check(api):
    old = read_list(LIST)
    if not old:
        print("apicheck: no docs/api.txt yet (python3 tools/apicheck.py write)")
        return 1
    meant = breaks()
    missing = []
    for m, lines in old.items():
        now = api.get(m, [])
        # (a name moved to another module the app imports through retroui: still there)
        anywhere = [l for ls in api.values() for l in ls]
        by_name = collections.defaultdict(list)
        for l in now + anywhere:
            parts = l.split(" ", 1)
            if len(parts) == 2:
                by_name[(parts[0], nim_key(re.split(r"[(\s]", parts[1], maxsplit=1)[0]))].append(l)
        for l in lines:
            kind, rest = l.split(" ", 1)
            name = nim_key(re.split(r"[(\s]", rest, maxsplit=1)[0])
            if (m, name) in meant:
                continue
            same = by_name.get((kind, name), [])
            if kind in ("proc", "template", "macro", "iterator", "converter"):
                if not call_kept(l, same):
                    missing.append((m, l, "no longer takes these" if same else "gone"))
            else:
                if not same:
                    missing.append((m, l, "gone"))
                    continue
                for tag in ("fields: ", "enum: "):
                    if tag in l:
                        had = {nim_key(x) for x in l.split(tag, 1)[1].split()}
                        has = set()
                        for s in same:
                            if tag in s:
                                has |= {nim_key(x) for x in s.split(tag, 1)[1].split()}
                        lost = sorted(had - has)
                        if lost:
                            missing.append((m, "%s %s" % (kind, name),
                                            "lost " + tag.rstrip(": ") + " " + " ".join(lost)))
    for m, l, why in missing:
        print("  %s: %s -- %s" % (m, l, why))
    twice = spellings(api)
    for t in twice:
        print("  spelled two ways: " + t)
    n = sum(len(v) for v in api.values())
    print("apicheck: %d names in %d modules; %d an app would miss; %d spelled two ways"
          % (n, len(api), len(missing), len(twice)))
    return 1 if missing or twice else 0


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "check"
    api = exported()
    if what == "write":
        write_list(api)
        print("apicheck: docs/api.txt written, %d names in %d modules"
              % (sum(len(v) for v in api.values()), len(api)))
        return 0
    return check(api)


if __name__ == "__main__":
    sys.exit(main())
