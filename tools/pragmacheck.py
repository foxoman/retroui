#!/usr/bin/env python3
"""Finds a pragma written once for a list of names, which Nim gives to the last name alone.

    var left, right {.threadvar.}: seq[Vec]      # `right` is each thread's own; `left` is shared by all

Nothing is said of it: two threads then write one seq, lines go missing and now and then the heap
breaks (0.99.48: a stroke drawn on two PDF pages at once). `{.global.}` in a proc is the same: the first
names start again at each call. Write it for each name:

    var left {.threadvar.}, right {.threadvar.}: seq[Vec]

This lists every such `var` and `let`. It ends with 1 when it found one.

    python3 tools/pragmacheck.py            (from the repository's root)
    python3 tools/pragmacheck.py app.nim src/   (your own files and folders)

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os
import re
import sys

NAME = r'(?:`[^`]+`|[A-Za-z_]\w*)\*?'
PRAGMA = r'\{\.[^{}]*?\.?\}'
# (names with commas between, over as many lines as they take, up to the type or the value)
DECL = re.compile(r'^[ \t]*(?:var|let)?[ \t]*(' + NAME + r'\s*(?:' + PRAGMA + r')?(?:\s*,\s*' + NAME +
                  r'\s*(?:' + PRAGMA + r')?)+)\s*[:=]', re.M)
PART = re.compile(r'(' + NAME + r')\s*(' + PRAGMA + r')?')
EACH = ('threadvar', 'global')          # (what a name has or has not by itself)


def blank(text):
    """The code with its strings and remarks blanked, each line where it was."""
    def out(m):
        return re.sub(r'[^\n]', ' ', m.group(0))
    text = re.sub(r'"""(?:.|\n)*?"""|"(?:[^"\\\n]|\\.)*"', out, text)
    text = re.sub(r'#\[(?:.|\n)*?\]#', out, text)
    return re.sub(r'#[^\n]*', out, text)


def files(args):
    for a in args:
        if os.path.isdir(a):
            for dp, dn, fn in os.walk(a):
                dn[:] = [d for d in dn if d not in ('build', 'nimcache', '.git', 'oe6')]
                for f in sorted(fn):
                    if f.endswith('.nim'):
                        yield os.path.join(dp, f)
        elif a.endswith('.nim'):
            yield a


def main():
    found = n = 0
    for path in files(sys.argv[1:] or ['src', 'examples', 'tests', 'tools', 'packages', 'tutorials']):
        n += 1
        text = blank(open(path, encoding='utf-8', errors='replace').read())
        for m in DECL.finditer(text):
            parts = PART.findall(m.group(1))
            for kind in EACH:
                has = [re.search(r'\b' + kind + r'\b', p) is not None for _, p in parts]
                if any(has) and not all(has):
                    found += 1
                    line = text.count('\n', 0, m.start(1)) + 1
                    bare = ', '.join(name for (name, _), h in zip(parts, has) if not h)
                    print(f'{path}:{line}: {{.{kind}.}} is not {bare}\'s: write it for each name')
    print(f'pragmacheck: {n} files, {found} pragmas that miss a name')
    sys.exit(1 if found else 0)


main()
