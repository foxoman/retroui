#!/usr/bin/env python3
"""The test fonts of tests/test_sansarabic.nim, cut from the kit's FreeSans --
its Arabic RetroSans's (src/retroui/fonts; GPL 3 with the font exception,
src/retroui/fonts/LICENSE-FreeFont.txt):

  SansNoForms-Test.ttf        FreeSans: Latin and a few Arabic letters with
                              their marks, GSUB's joining forms and GPOS, no
                              presentation forms
  SansMarks-Test.ttf          FreeSans Bold with the presentation forms, its
                              damma and fathatan moved down across the
                              baseline, its kasra up across it (their GPOS
                              anchors with them: placed by GPOS, they are
                              where they were)
  SansMarksNoLayout-Test.ttf  the same without GSUB, GPOS and GDEF
  SansVar-Test.ttf            a variable font of FreeSans's Latin: wght
                              400-700 (wider), opsz 8-72 points (narrower
                              at large sizes, as a font drawn for them)

    python3 tools/gensanstestfonts.py src/retroui/fonts tests/data/fonts

Maintainers only: the outputs are checked in. Needs fontTools.
"""
import sys, os, io, unicodedata
from fontTools.ttLib import TTFont
from fontTools import subset
from fontTools.pens.boundsPen import BoundsPen

src, out = sys.argv[1], sys.argv[2]
LATIN = list(range(0x20, 0x7F))
LETTERS = [ord(c) for c in "اأبتحرصفكلمنهوي"]
MARKS = list(range(0x064B, 0x0653))
ARABIC = LETTERS + MARKS + [0x0640, 0x060C, 0x061F]
FORMS = []
for cp in list(range(0xFB50, 0xFE00)) + list(range(0xFE70, 0xFF00)):
    d = unicodedata.decomposition(chr(cp)).split()
    if d and d[0] in ('<initial>', '<medial>', '<final>', '<isolated>') and \
       all(int(x, 16) in LETTERS or int(x, 16) in MARKS for x in d[1:]):
        FORMS.append(cp)


def bounds(f, name):
    gs = f.getGlyphSet()
    p = BoundsPen(gs)
    gs[name].draw(p)
    return p.bounds


def move_anchors(f, glyph, dy):
    """The mark anchors of `glyph` moved by `dy`, as its outline was: GPOS
    places it where it was placed before."""
    if 'GPOS' not in f:
        return
    for lk in f['GPOS'].table.LookupList.Lookup:
        for st in lk.SubTable:
            if lk.LookupType == 9:
                st = st.ExtSubTable
            t = st.LookupType if hasattr(st, 'LookupType') else lk.LookupType
            if t in (4, 5):
                if glyph in st.MarkCoverage.glyphs:
                    st.MarkArray.MarkRecord[st.MarkCoverage.glyphs.index(glyph)].MarkAnchor.YCoordinate += dy
            elif t == 6:
                if glyph in st.Mark1Coverage.glyphs:
                    st.Mark1Array.MarkRecord[st.Mark1Coverage.glyphs.index(glyph)].MarkAnchor.YCoordinate += dy
                if glyph in st.Mark2Coverage.glyphs:
                    for a in st.Mark2Array.Mark2Record[st.Mark2Coverage.glyphs.index(glyph)].Mark2Anchor:
                        if a is not None:
                            a.YCoordinate += dy


def cut(srcfile, unicodes, keep_layout, dst, cross=None):
    f = TTFont(srcfile)
    opts = subset.Options()
    opts.layout_features = ['init', 'medi', 'fina', 'isol', 'rlig', 'calt', 'kern', 'mark', 'mkmk'] \
        if keep_layout else []
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    opts.notdef_outline = True
    opts.glyph_names = False
    opts.hinting = False
    s = subset.Subsetter(opts)
    s.populate(unicodes=unicodes)
    s.subset(f)
    if not keep_layout:
        for t in ['GSUB', 'GPOS', 'GDEF']:
            if t in f:
                del f[t]
    if cross:
        # (each mark's outline moved to cross the baseline by `by`: an above mark's foot under
        # it, a below mark's top over it)
        cm = f.getBestCmap()
        glyf = f['glyf']
        for cp, (above, by) in cross.items():
            name = cm[cp]
            x0, y0, x1, y1 = bounds(f, name)
            dy = round((-by - y0) if above else (by - y1))
            g = glyf[name]
            assert g.numberOfContours > 0, name
            for i, (x, y) in enumerate(g.coordinates):
                g.coordinates[i] = (x, y + dy)
            g.recalcBounds(glyf)
            move_anchors(f, name, dy)
    f.save(dst)
    t = TTFont(dst)
    cm = t.getBestCmap()
    for cp in (cross or {}):
        print(os.path.basename(dst), hex(cp), bounds(t, cm[cp]))
    print(os.path.basename(dst), os.path.getsize(dst), 'bytes',
          'forms' if 0xFE91 in cm else 'no forms', sorted(t.keys()))


def master(srcfile, sx):
    """FreeSans's Latin, its outlines and advances `sx` times as wide."""
    f = TTFont(srcfile)
    opts = subset.Options()
    opts.layout_features = []
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    opts.notdef_outline = True
    opts.glyph_names = True
    opts.hinting = False
    s = subset.Subsetter(opts)
    s.populate(unicodes=LATIN)
    s.subset(f)
    for t in ['GSUB', 'GPOS', 'GDEF', 'kern']:
        if t in f:
            del f[t]
    glyf, hmtx = f['glyf'], f['hmtx']
    for name in f.getGlyphOrder():
        g = glyf[name]
        if g.isComposite():
            for c in g.components:
                c.x = round(c.x * sx)
        elif g.numberOfContours > 0:
            for i, (x, y) in enumerate(g.coordinates):
                g.coordinates[i] = (round(x * sx), y)
        g.recalcBounds(glyf)
        adv, _ = hmtx[name]
        hmtx[name] = (round(adv * sx), getattr(g, 'xMin', 0))
    buf = io.BytesIO()
    f.save(buf)
    buf.seek(0)
    return TTFont(buf)


def variable(srcfile, dst):
    from fontTools.designspaceLib import DesignSpaceDocument, AxisDescriptor, SourceDescriptor
    from fontTools import varLib
    ds = DesignSpaceDocument()
    for tag, name, lo, default, hi in [('wght', 'Weight', 400, 400, 700), ('opsz', 'Optical size', 8, 12, 72)]:
        a = AxisDescriptor()
        a.tag, a.name, a.minimum, a.default, a.maximum = tag, name, lo, default, hi
        ds.addAxis(a)
    for (w, o, sx) in [(400, 12, 1.0), (700, 12, 1.12), (400, 72, 0.85)]:
        sd = SourceDescriptor()
        sd.font = master(srcfile, sx)
        sd.location = {'Weight': w, 'Optical size': o}
        sd.name = 'w%d-o%d' % (w, o)
        ds.addSource(sd)
    vf, _, _ = varLib.build(ds)
    vf.save(dst)
    t = TTFont(dst)
    print(os.path.basename(dst), os.path.getsize(dst), 'bytes',
          [a.axisTag for a in t['fvar'].axes], sorted(t.keys()))


reg = os.path.join(src, 'FreeSans.ttf')
bold = os.path.join(src, 'FreeSansBold.ttf')
# 1. no presentation forms, GSUB's joining kept (FreeSans)
cut(reg, LATIN + ARABIC, True, os.path.join(out, 'SansNoForms-Test.ttf'))
# 2. marks crossing the baseline (FreeSans Bold): the damma's foot and the fathatan's under it by
# 40 and 35 units, the kasra's top over it by 40
cross = {0x064F: (True, 40), 0x064B: (True, 35), 0x0650: (False, 40)}
cut(bold, LATIN + ARABIC + FORMS, True, os.path.join(out, 'SansMarks-Test.ttf'), cross)
# 3. ... without the layout tables: the kit places the marks itself
cut(bold, LATIN + ARABIC + FORMS, False, os.path.join(out, 'SansMarksNoLayout-Test.ttf'), cross)
# 4. the variable font: its weights and optical sizes
variable(reg, os.path.join(out, 'SansVar-Test.ttf'))
