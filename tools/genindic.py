#!/usr/bin/env python3
"""Makes src/retroui/indicdata.nim: what each letter of the scripts of India, of Khmer and of
Myanmar is in its syllable, and where a vowel sign goes, from the Unicode Character Database
(ICU's ppucd.txt: Indic_Syllabic_Category and Indic_Positional_Category) and the OpenType
specifications of these scripts.

    curl -O https://raw.githubusercontent.com/unicode-org/icu/main/icu4c/source/data/unidata/ppucd.txt
    python3 tools/genindic.py ppucd.txt

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os
import sys

RANGES = [(0x0900, 0x0D7F), (0x1000, 0x109F), (0x1780, 0x17FF), (0x1CD0, 0x1CFF), (0xA8E0, 0xA8FF),
          (0xA9E0, 0xA9FF), (0xAA60, 0xAA7F)]
CATEGORY = {
    None: '.', 'Other': '.', 'Avagraha': 's', 'Bindu': 'S', 'Brahmi_Joining_Number': 'P', 'Cantillation_Mark': 'A',
    'Consonant': 'C', 'Consonant_Dead': 'C', 'Consonant_Final': 'c', 'Consonant_Head_Letter': 'C',
    'Consonant_Initial_Postfixed': 'C', 'Consonant_Killer': 'M', 'Consonant_Medial': 'c',
    'Consonant_Placeholder': 'P', 'Consonant_Preceding_Repha': 'R', 'Consonant_Prefixed': '.',
    'Consonant_Subjoined': 'c', 'Consonant_Succeeding_Repha': 'c', 'Consonant_With_Stacker': 'K',
    'Gemination_Mark': 'S', 'Invisible_Stacker': 'H', 'Modifying_Letter': '.', 'Nukta': 'N', 'Number': 'P',
    'Number_Joiner': 'P', 'Pure_Killer': 'M', 'Register_Shifter': 'r', 'Syllable_Modifier': 'S',
    'Tone_Letter': '.', 'Tone_Mark': 'N', 'Virama': 'H', 'Visarga': 'S', 'Vowel': 'V', 'Vowel_Dependent': 'M',
    'Vowel_Independent': 'V'}
OWN = {
    # (Devanagari's signs that sit as a bindu does; Gurmukhi's II after a bindi; what acts as a consonant)
    0x0953: 'S', 0x0954: 'S', 0x0A40: 'm', 0x0A72: 'C', 0x0A73: 'C', 0x1CF5: 'C', 0x1CF6: 'C', 0x1CED: 'A',
    0x0A51: 'M', 0x0AFB: 'N', 0x0B55: 'N', 0x09FC: 'P', 0x0C80: 'P', 0x0D04: 'P'}
OWN.update({c: 'A' for c in range(0x1CE2, 0x1CE9)})
OWN.update({c: 's' for c in list(range(0xA8F2, 0xA8F8)) + list(range(0x1CE9, 0x1CED)) + list(range(0x1CEE, 0x1CF2))})
OWN.update({c: 'a' for c in (0x0930, 0x09B0, 0x09F0, 0x0A30, 0x0AB0, 0x0B30, 0x0BB0, 0x0C30, 0x0CB0, 0x0D30)})
# (Khmer: RO, the signs over a consonant, those after it)
OWN.update({0x179A: 'a', 0x17C9: 'b', 0x17CA: 'b', 0x17CC: 'b', 0x17D9: 'P'})
OWN.update({c: 'x' for c in (0x17C6, 0x17CB, 0x17CD, 0x17CE, 0x17CF, 0x17D0, 0x17D1)})
OWN.update({c: 'y' for c in (0x17C7, 0x17C8, 0x17D3, 0x17DD)})
# (Myanmar: NGA of kinzi, RA and MON NGA; anusvara and AI; asat; the medials; the tones)
OWN.update({0x104E: 'C', 0x1004: 'a', 0x101B: 'a', 0x105A: 'a', 0x1032: 'A', 0x1036: 'A', 0x103A: 'z',
            0x103E: 'h', 0x1060: 'l', 0x103C: 'e', 0x103D: 'w', 0x1082: 'w', 0x103B: 'j', 0x105E: 'j', 0x105F: 'j',
            0x1037: 'd'})
OWN.update({c: 't' for c in [0x1063, 0x1064, 0xAA7B] + list(range(0x1069, 0x106E))})
OWN.update({c: 'S' for c in [0x1038, 0x108F] + list(range(0x1087, 0x108E)) + list(range(0x109A, 0x109D))})
POS = {'Left': 'l', 'Top': 't', 'Bottom': 'b', 'Right': 'r', 'Bottom_And_Right': 'r', 'Left_And_Right': 'r',
       'Top_And_Bottom': 'b', 'Top_And_Bottom_And_Left': 'b', 'Top_And_Bottom_And_Right': 'r', 'Top_And_Left': 't',
       'Top_And_Left_And_Right': 'r', 'Top_And_Right': 'r', 'Overstruck': 'o', 'Visual_Order_Left': 'l'}
# positions, from the start of a syllable on (otshape's IndicPos)
START, REPH, PRE_M, PRE_C, BASE, AFTER_MAIN, ABOVE, BEFORE_SUB, BELOW, AFTER_SUB, BEFORE_POST, POST, AFTER_POST, \
    SMVD, END = 'abcdefghijklmno'


def matra(c, p):
    """Where a vowel sign goes: by its script (its block) and its side."""
    b = (c - 0x0900) >> 7 if 0x0900 <= c <= 0x0D7F else -1       # 0 Devanagari, Bengali, Gurmukhi, Gujarati, ...
    if p == 'l':
        return PRE_M
    if p == 'r':
        if b in (0,) or b < 0:
            return AFTER_SUB
        if b == 6:
            return BEFORE_SUB if c <= 0x0C42 else AFTER_SUB
        if b == 7:
            return BEFORE_SUB if c < 0x0CC3 or c > 0x0CD6 else AFTER_SUB
        return AFTER_POST
    if p == 't':
        return {2: AFTER_POST, 4: AFTER_MAIN, 6: BEFORE_SUB, 7: BEFORE_SUB}.get(b, AFTER_SUB)
    if p == 'b':
        return {2: AFTER_POST, 3: AFTER_POST, 5: AFTER_POST, 8: AFTER_POST, 6: BEFORE_SUB, 7: BEFORE_SUB}.get(b, AFTER_SUB)
    return AFTER_MAIN


def main():
    blocks, cps = [], {}
    for line in open(sys.argv[1], encoding='utf-8'):
        f = line.rstrip('\n').split(';')
        if f[0] not in ('block', 'cp'):
            continue
        r = [int(x, 16) for x in f[1].split('..')]
        d = {}
        for q in f[2:]:
            if q.startswith('-'):
                d[q[1:]] = None
            elif '=' in q:
                k, v = q.split('=', 1)
                d[k] = v
        if f[0] == 'block':
            blocks.append((r[0], r[1], d))
        else:
            for c in range(r[0], r[-1] + 1):
                cps[c] = d

    def prop(c, k):
        if c not in cps:
            return None
        if k in cps[c]:
            return cps[c][k]
        for a, b, d in blocks:
            if a <= c <= b:
                return d.get(k)
        return None

    def of(c):
        cat = OWN.get(c) or CATEGORY[prop(c, 'InSC')]
        side = POS.get(prop(c, 'InPC'))
        if 0x1780 <= c <= 0x17FF and cat == 'M' or (0x1000 <= c <= 0x109F or 0xA9E0 <= c <= 0xAA7F) and cat == 'M':
            cat = {'l': '<', 't': '^', 'b': 'v', 'r': '>'}.get(side, 'M')
        if cat in 'CKacVPD':
            pos = BASE
        elif cat in 'Mm':
            pos = matra(c, side)
        elif cat in 'SAs':
            pos = SMVD
        else:
            pos = END
        if c == 0x0A51:
            pos = BELOW
        if c == 0x0B01:
            pos = BEFORE_SUB
        return cat, pos

    out = ['## What each letter of the scripts of India, of Khmer and of Myanmar is in its syllable, and where a',
           '## vowel sign goes: made by tools/genindic.py from the Unicode Character Database, for',
           '## `retroui/otshape`. Two letters a character: its kind (C a consonant, a Ra, V a vowel, M a vowel',
           '## sign, H the virama, N a nukta, S a bindu, A an accent...), its place (a the start .. o the end).',
           '##', '## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net', '',
           'const', '  indicRanges* = [' + ', '.join('(0x%04X, 0x%04X)' % r for r in RANGES) + ']',
           '    ## The characters told of, first and last of each part.', '  indicTable* =']
    rows = []
    for a, b in RANGES:
        for at in range(a, b + 1, 0x20):
            rows.append('    "' + ''.join(''.join(of(c)) for c in range(at, min(at + 0x20, b + 1))) + '"')
    out.append(' &\n'.join(rows))
    out.append('    ## Their kinds and places, the parts one after the other.')
    p = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src', 'retroui', 'indicdata.nim')
    with open(p, 'w', encoding='utf-8') as h:
        h.write('\n'.join(out) + '\n')
    print(p, sum(b - a + 1 for a, b in RANGES), 'characters')


if __name__ == '__main__':
    main()
