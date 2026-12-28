#!/usr/bin/env python3
"""The kit's API reference as HTML: every module the docs name (as tools/apicheck.py reads them),
each exported proc, template, macro, iterator, type, constant and variable with its signature and
its doc comment -- a page a module and an index that filters as you type. Nim's `jsondoc` reads
them (its `doc` stops at a `*` in a doc comment's prose).

  python3 tools/apihtml.py OUTDIR          (the Pages workflow: site/api)

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import glob, html, json, os, re, shutil, subprocess, sys, tempfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import namescheck  # noqa: E402  (the modules the docs name)
import apicheck  # noqa: E402  (the kit's own calls: docs/api-own.txt)

KINDS = {"skProc": "proc", "skFunc": "func", "skTemplate": "template", "skMacro": "macro",
         "skIterator": "iterator", "skMethod": "method", "skConverter": "converter",
         "skType": "type", "skConst": "const", "skVar": "var", "skLet": "let"}

STYLE = """
:root { color-scheme: light dark; --fg: #1d1d1f; --bg: #fff; --dim: #6e6e73; --line: #d2d2d7;
        --code: #f5f5f7; --link: #0a5bd3; }
@media (prefers-color-scheme: dark) { :root { --fg: #f5f5f7; --bg: #1c1c1e; --dim: #a1a1a6;
        --line: #3a3a3c; --code: #2c2c2e; --link: #6aa8ff; } }
body { font: 15px/1.5 system-ui, sans-serif; color: var(--fg); background: var(--bg);
       margin: 0 auto; max-width: 980px; padding: 16px; }
a { color: var(--link); text-decoration: none; } a:hover { text-decoration: underline; }
h1 { font-size: 24px; } h2 { font-size: 17px; margin: 28px 0 4px; }
pre { background: var(--code); padding: 10px; overflow-x: auto; border-radius: 6px; font-size: 13px; }
.kind { color: var(--dim); font-size: 13px; font-weight: normal; }
.entry { border-top: 1px solid var(--line); }
input { width: 100%; font-size: 16px; padding: 8px; box-sizing: border-box; margin: 8px 0 16px; }
li { margin: 2px 0; }
"""


def build(outdir):
    mods = namescheck.modules()
    prog = os.path.join(ROOT, "src", "zz_apihtml.nim")
    with open(prog, "w") as f:
        f.write("import retroui\nimport retroui/[%s]\n" % ", ".join(mods))
    tmp = tempfile.mkdtemp(prefix="apihtml-")
    try:
        r = subprocess.run(["nim", "jsondoc", "--hints:off", "--warnings:off", "-d:ssl", "--project",
                            "--outdir:" + tmp, prog], cwd=ROOT, capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit("apihtml: the modules did not build for their docs:\n" +
                     "\n".join((r.stdout + r.stderr).splitlines()[-20:]))
        pages = {}
        for p in glob.glob(os.path.join(tmp, "**", "*.json"), recursive=True):
            m = os.path.relpath(p, tmp)[:-5].replace(os.sep, "/")
            if not (m == "retroui" or m.startswith("retroui/")) or "/private/" in m:
                continue
            with open(p, encoding="utf-8", errors="replace") as f:
                pages[m] = json.load(f)
    finally:
        os.remove(prog)
        shutil.rmtree(tmp, ignore_errors=True)
    if os.path.isdir(outdir):
        shutil.rmtree(outdir)
    os.makedirs(outdir)
    index = []
    total = 0
    own = apicheck.read_names(apicheck.OWN)
    for m in sorted(pages):
        d = pages[m]
        entries = [e for e in d.get("entries", []) if e.get("type") in KINDS]
        entries.sort(key=lambda e: (e["name"].lower(), e.get("line", 0)))
        total += len(entries)
        fname = m.replace("/", "_") + ".html"
        body = ["<p><a href='index.html'>All modules</a></p><h1>%s</h1>" % html.escape(m),
                d.get("moduleDescription", "")]
        for e in entries:
            code = re.sub(r"\s*\{\.[^}]*raises:.*?\.\}", "", e.get("code", ""), flags=re.S)
            body.append("<div class='entry' id='%s'><h2>%s <span class='kind'>%s</span></h2>"
                        "<pre>%s</pre>%s</div>" % (
                            html.escape(e["name"]), html.escape(e["name"]), KINDS[e["type"]] +
                            (" -- the kit's own: nothing is promised of it"
                             if (m, apicheck.nim_key(e["name"].strip("`"))) in own else ""),
                            html.escape(code.strip()), e.get("description", "")))
            index.append((e["name"], m, fname))
        page(os.path.join(outdir, fname), m + " -- Retro Nim UI", "\n".join(body))
    rows = "\n".join("<li data-n='%s'><a href='%s#%s'>%s</a> <span class='kind'>%s</span></li>" % (
        html.escape(n.lower()), f, html.escape(n), html.escape(n), html.escape(m))
        for n, m, f in sorted(set(index), key=lambda t: (t[0].lower(), t[1])))  # (overloads: once)
    mods_list = "\n".join("<li><a href='%s'>%s</a></li>" % (m.replace("/", "_") + ".html", m)
                          for m in sorted(pages))
    page(os.path.join(outdir, "index.html"), "API reference -- Retro Nim UI",
         "<h1>Retro Nim UI's API</h1><p>%d names in %d modules.</p>"
         "<input id='q' placeholder='Filter: a name' autofocus>"
         "<ul id='names'>%s</ul><h2>Modules</h2><ul>%s</ul>"
         "<script>const q=document.getElementById('q'),ls=[...document.querySelectorAll('#names li')];"
         "function f(){const v=q.value.toLowerCase();ls.forEach(l=>l.style.display="
         "(v&&l.dataset.n.includes(v))?'':'none')}q.oninput=f;f()</script>" % (
             total, len(pages), rows, mods_list))
    print("apihtml: %d names in %d modules, %s" % (total, len(pages), outdir))


def page(path, title, body):
    with open(path, "w", encoding="utf-8") as f:
        f.write("<!doctype html><meta charset='utf-8'><meta name='viewport' "
                "content='width=device-width, initial-scale=1'><title>%s</title><style>%s</style>%s"
                % (html.escape(title), STYLE, body))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: apihtml.py OUTDIR")
    build(sys.argv[1])
