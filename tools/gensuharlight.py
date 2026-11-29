#!/usr/bin/env python3
"""Build Suhar App Light: Suhar App's light cut, for large numbers and short
words drawn big (`TextStyle.light`; the glass material's values). Suhar is
Sultan Al Isaiee's own typeface, under the SIL Open Font License 1.1
(src/retroui/fonts/LICENSE-Suhar.txt).

Maintainers only: users of the library never run this, the outputs are
checked in. Needs Python 3 with fontTools (`pip install fonttools`) and
Suhar's variable font (its weight 400 .. 700 and optical size 8 .. 72 axes):

    python3 tools/gensuharlight.py Suhar-opsz-wght.ttf

The light cut lies beyond the variable font's lightest weight, so it is
drawn from it: every point of the regular (weight 400) moved away from the
bold (700) by half of the way between them, at the optical size of text
(14), and the advances and the composites' offsets with them (a weight of
about 250). The OpenType layout (GSUB, GPOS, GDEF) is the regular's: the
Arabic forms, kerning and marks.

Writes src/retroui/fonts/SuharAppLight.ttf (the source of record) and
SuharAppLight.ttf.z (packed: LZMA, unpacked when first used), as
tools/gensuharfont.py makes the others: the hinting, `gasp` and the glyph
names dropped, the kit's symbols drawn in its own weight.
"""
import os, sys, tempfile
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gensuharfont

OPSZ = 14          # (the optical size of text)
BEYOND = 0.5       # (how far past the regular, away from the bold: half the way)


def instance(path, wght):
    return instancer.instantiateVariableFont(TTFont(path), {"wght": wght, "opsz": OPSZ},
                                             updateFontNames=False)


def light(path):
    reg = instance(path, 400)
    bold = instance(path, 700)
    rg, bg = reg["glyf"], bold["glyf"]
    rh, bh = reg["hmtx"].metrics, bold["hmtx"].metrics
    for name in reg.getGlyphOrder():
        a, _ = rg._getCoordinatesAndControls(name, rh)
        b, _ = bg._getCoordinatesAndControls(name, bh)
        if len(a) != len(b):
            continue
        for i, ((x0, y0), (x1, y1)) in enumerate(zip(a, b)):
            a[i] = (round(x0 - BEYOND * (x1 - x0)), round(y0 - BEYOND * (y1 - y0)))
        rg._setCoordinates(name, a, rh)
    for name in reg.getGlyphOrder():
        g = rg[name]
        if g.numberOfContours != 0:
            g.recalcBounds(rg)
    reg["OS/2"].usWeightClass = 300
    names = reg["name"]
    for rec in names.names:
        if rec.nameID in (1, 16):
            rec.string = "Suhar App Light"
        elif rec.nameID in (2, 17):
            rec.string = "Regular"
        elif rec.nameID == 4:
            rec.string = "Suhar App Light"
        elif rec.nameID == 6:
            rec.string = "SuharApp-Light"
    return reg


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    f = light(sys.argv[1])
    with tempfile.TemporaryDirectory() as tmp:
        p = os.path.join(tmp, "SuharApp-Light.ttf")
        f.save(p)
        gensuharfont.build(p, "SuharAppLight")


if __name__ == "__main__":
    main()
