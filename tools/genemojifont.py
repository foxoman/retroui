#!/usr/bin/env python3
"""Makes the tests' font of emoji (retroui/emojifont): a grinning face (a red square under a blue
diamond), a man (red) and a woman (blue) that a joiner makes one green couple, a thumb (red) that a tone
of skin makes blue, the two halves of a flag that are one green flag -- each in layers of color (COLR and
CPAL), joined by the font's own table (GSUB), as every font of emoji is made.

  python3 tools/genemojifont.py tests/data/fonts/EmojiTest.ttf

Needs: pip install fonttools (the font is in the repository: this is only to make it again).

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.colorLib.builder import buildCOLR, buildCPAL
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from gencolorfont import square, diamond


def main(out):
    signs = {0x1F600: "face", 0x1F468: "man", 0x1F469: "woman", 0x1F44D: "thumb", 0x1F3FD: "tone",
             0x1F1F4: "riO", 0x1F1F2: "riM", 0x200D: "zwj"}
    order = [".notdef"] + list(signs.values()) + ["couple", "thumbtone", "flag", "sq", "dia"]
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(signs)
    empty = TTGlyphPen(None).glyph()
    box = square(0, -200, 1000, 800)
    fb.setupGlyf({g: empty if g in (".notdef", "zwj") else diamond(500, 300, 300) if g == "dia" else box
                  for g in order})
    fb.setupHorizontalMetrics({g: (0 if g == "zwj" else 1000, 0) for g in order})
    fb.setupHorizontalHeader(ascent=800, descent=-200)
    fb.setupNameTable({"familyName": "Emoji Test", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
    fb.setupPost()
    font = fb.font
    red, blue, green = 0, 1, 2
    font["COLR"] = buildCOLR({"face": [("sq", red), ("dia", blue)], "man": [("sq", red)], "woman": [("sq", blue)],
                              "thumb": [("sq", red)], "tone": [("sq", blue)], "couple": [("sq", green)],
                              "thumbtone": [("sq", blue)], "flag": [("sq", green)]}, version=0)
    font["CPAL"] = buildCPAL([[(1.0, 0.0, 0.0, 1.0), (0.0, 0.0, 1.0, 1.0), (0.0, 0.8, 0.0, 1.0)]])
    addOpenTypeFeaturesFromString(font, """
      feature ccmp {
        sub man zwj woman by couple;
        sub thumb tone by thumbtone;
        sub riO riM by flag;
      } ccmp;""")
    font.save(out)


if __name__ == "__main__":
    main(sys.argv[1])
