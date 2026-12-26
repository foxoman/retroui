#!/usr/bin/env python3
"""Finds a width scaled twice, and one not scaled at all.

A row's columns, a dialog's width and a form's label column are design
pixels: the kit scales them, as it scales the letters. `row([dp(80), -1])`
scales them again: right on a screen of 100 %, four times too wide on a
tablet of 200 %, where the words beside the column are cut or go down one
letter a line -- and seen only there. A control's own `w =` and `h =` are
the screen's: `button("Clear", w = 60)` is 60 on the tablet too, half as
wide as its letters want. An avatar's size too: `avatar(name, 22)` is 22 of
the screen's pixels. Write

    row([80, -1]):               not  row([dp(80), -1]):
    dialog open, "Find", 520:    not  dialog open, "Find", dp(520):
    form 110:                    not  form dp(110):
    button("Clear", w = dp(60))  not  button("Clear", w = 60)
    avatar(name, dp(22))         not  avatar(name, 22)

(`rowPx` takes widths measured on the screen.) It lists each and ends with
1 when it found one; `--fix` puts right those that are a plain number.

    python3 tools/scalecheck.py            (the kit, its examples and its documents)
    python3 tools/scalecheck.py app.nim src/   (your own files and folders)
    python3 tools/scalecheck.py --fix app.nim src/

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os
import re
import sys

START = re.compile(r'(?<![\w.`])(row|dialog|beginDialog|form|wizard)\b(\s*\(|\s+(?=\S))')
# (the controls whose `w`, `h`, `width` and `height` are the screen's pixels)
SCREENS = re.compile(r'\b(button|toolButton|glassButton|edit|combo|comboEdit|comboBox|numberEdit|intEdit|floatEdit|'
                     r'spin|searchBox|datePicker|timePicker|dateEdit|timeEdit|slider|passwordEdit|maskEdit|fileEdit|'
                     r'folderEdit|propertyGrid|chart|emptyState|scannerView|cameraView|videoView|exoView|'
                     r'picture|wheelPicker|dial|gauge|progress|progressBar|webView|mapView|memo|image)\(')
# (0.99.51: these one's `size`, at this place without its name)
SIZED = re.compile(r'(?<![\w.`])(avatar|avatarGroup)\(')
SIZE_AT = {'avatar': 1, 'avatarGroup': 2}
PLAIN = re.compile(r'\b(w|h|width|height) = ([1-9]\d+)\b(?![.\d])')
DP = re.compile(r'\bdpf?\(')
WRONG = re.compile(r'not at all|scaled twice|scales twice|, not `|not  |ckNotScaled')


def argument(line, at):
    """What stands in the brackets opened before `at` (or to the end)."""
    depth = 1
    for i in range(at, len(line)):
        if line[i] in '([{':
            depth += 1
        elif line[i] in ')]}':
            depth -= 1
            if depth == 0:
                return line[at:i]
    return line[at:]


def last(arg):
    """Its last part, at the top level's commas."""
    depth, cut = 0, 0
    for i, c in enumerate(arg):
        if c in '([{':
            depth += 1
        elif c in ')]}':
            depth -= 1
        elif c == ',' and depth == 0:
            cut = i + 1
    return arg[cut:]


def look(line):
    if WRONG.search(line):
        return None
    code = line.split('##')[0] if line.lstrip().startswith('##') is False else line
    for m in START.finditer(code):
        call, how = m.group(1), m.group(2)
        opened = how.strip() == '('
        arg = argument(code, m.end()) if opened else code[m.end():]
        if call == 'row':
            if opened and arg.lstrip()[:1] in '[(@' and DP.search(arg):
                return call
        elif call == 'form':
            body = arg if opened else arg.split(':')[0]
            if re.match(r'\s*\(?\s*(if .*)?dpf?\(', body):
                return call
        else:
            if not opened and not code.rstrip().endswith(':'):
                continue
            tail = last(arg.rstrip().rstrip(':'))
            if ',' in arg and re.match(r'\s*\(?(if .*)?dpf?\(', tail):
                return call
    return None


def bare(line, after=''):
    """The plain numbers given to a control's own size in `line` and the lines `after` it, for a
    call that goes on there: where each stands, counted from the line's start."""
    at = []
    if WRONG.search(line):
        return at
    for m in SCREENS.finditer(line):
        arg = argument(line + after, m.end())
        depth = 0
        for i, c in enumerate(arg):
            if c in '([{':
                depth += 1
            elif c in ')]}':
                depth -= 1
            elif depth == 0 and (i == 0 or not (arg[i - 1].isalnum() or arg[i - 1] in '_.`')):
                p = PLAIN.match(arg, i)
                if p:
                    at.append((m.group(1), m.end() + p.start(2), m.end() + p.end(2)))
    for m in SIZED.finditer(line):
        arg = argument(line + after, m.end())
        depth, place, start = 0, 0, 0
        for i, c in enumerate(arg + ','):
            if c in '([{':
                depth += 1
            elif c in ')]}':
                depth -= 1
            elif c == ',' and depth == 0:
                p = re.match(r'\s*(size\s*=\s*)?([1-9]\d+)\s*$', arg[start:i])
                if p and (p.group(1) or place == SIZE_AT[m.group(1)]):
                    at.append((m.group(1), m.end() + start + p.start(2), m.end() + start + p.end(2)))
                place += 1
                start = i + 1
    return sorted(at, key=lambda x: x[1])


def files(names):
    for n in names:
        if os.path.isfile(n):
            yield n
        for folder, _, fs in os.walk(n):
            for f in sorted(fs):
                if f.endswith(('.nim', '.md')) and f != 'test_appcheck.nim':     # (it holds the faults on purpose)
                    yield os.path.join(folder, f)


def mend(line, call):
    """The line with its plain `dp(80)` a number: a row's, a dialog's, a form's."""
    if call == 'row':
        m = re.search(r'(?<![\w.`])row\b\s*\(', line)
        arg = argument(line, m.end())
        return line[:m.end()] + re.sub(r'\bdp\((\d+)\)', r'\1', arg) + line[m.end() + len(arg):] \
            if not re.search(r'[a-zA-Z_]', re.sub(r'\bdp\(|\b(if|else|elif|not|and|or)\b', '', arg)) else line
    if call == 'form':
        return re.sub(r'\b(form\s*\(?\s*)dp\((\d+)\)', r'\1\2', line, count=1)
    return re.sub(r', dp\((\d+)\)(\)?:)\s*$', r', \1\2', line)


def main():
    args = sys.argv[1:]
    fix = '--fix' in args
    names = [a for a in args if a != '--fix'] or \
        ['src/retroui', 'src/retrodesigner', 'examples', 'tests', 'tools', 'skills', 'docs', 'README.md']
    n = found = 0
    for f in files(names):
        if f.endswith(('CHANGELOG.md', 'api.txt')) or '/syntaxshots/' in f:
            continue
        n += 1
        with open(f, encoding='utf-8', errors='replace') as h:
            lines = h.read().split('\n')
        changed = False
        for i, line in enumerate(lines):
            call = look(line)
            if call and fix:
                new = mend(line, call)
                changed |= new != line
                line = lines[i] = new
                call = look(line)
            if call:
                found += 1
                print(f'{f}:{i + 1}: {call}, scaled twice: {line.strip()[:110]}')
            after = '\n' + '\n'.join(lines[i + 1:i + 6])
            for name, a, b in reversed([] if f.startswith('tests/') else bare(line, after)):
                # (which line it stands on: a call may go on over a few)
                k, at = i, 0
                while a - at > len(lines[k]):
                    at += len(lines[k]) + 1
                    k += 1
                x, y = a - at, b - at
                if fix:
                    lines[k] = lines[k][:x] + 'dp(' + lines[k][x:y] + ')' + lines[k][y:]
                    changed = True
                else:
                    found += 1
                    print(f'{f}:{k + 1}: {name}, not scaled ({lines[k][x:y]}): {lines[k].strip()[:110]}')
        if changed:
            with open(f, 'w', encoding='utf-8') as h:
                h.write('\n'.join(lines))
    print(f'scalecheck: {n} files, {found} widths scaled twice or not at all')
    sys.exit(1 if found else 0)


if __name__ == '__main__':
    main()
