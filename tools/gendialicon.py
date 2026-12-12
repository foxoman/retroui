#!/usr/bin/env python3
"""Draws Dial's app icon: a rounded tile in a deep night blue holding a dial
-- its minutes ticked round its rim, an orange arc of the time left, a hand
and its pin. Writes examples/assets/dial-icon.png (192 x 192, the
launcher's) and dial-icon-512.png (for stores, docs, desktops).

    python3 tools/gendialicon.py

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""

import math
import os
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, '..', 'examples', 'assets')

ORANGE = (255, 90, 31)        # (Dial's own: examples/dial.nim's Orange)
WHITE = (255, 255, 255)


def icon(size):
    S = 4                       # (drawn bigger, then made smaller: soft edges)
    big = size * S
    canvas = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    inset = int(big * 0.045)
    rad = int(big * 0.22)
    box = (inset, inset, big - inset, big - inset)
    # the shadow
    sh = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((box[0], box[1] + big // 40, box[2], box[3] + big // 40), rad,
                                         fill=(0, 6, 20, 130))
    sh = sh.filter(ImageFilter.GaussianBlur(big / 70))
    canvas.alpha_composite(sh)
    # the tile: a night blue, lighter at the top
    grad = Image.new('RGBA', (big, big))
    gp = grad.load()
    top, bot = (44, 52, 86), (14, 16, 32)
    for y in range(big):
        t = y / (big - 1)
        c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(big):
            gp[x, y] = c
    mask = Image.new('L', (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, rad, fill=255)
    tile = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    tile.paste(grad, (0, 0), mask)
    canvas.alpha_composite(tile)
    d = ImageDraw.Draw(canvas)
    cx = cy = big / 2
    r = big * 0.31
    # the face: a darker disc
    d.ellipse((cx - r * 1.12, cy - r * 1.12, cx + r * 1.12, cy + r * 1.12), fill=(8, 10, 22, 255))
    # the minutes round the rim, every fifth longer
    for i in range(60):
        a = i / 60 * 2 * math.pi
        long_ = i % 5 == 0
        r0 = r * (0.80 if long_ else 0.88)
        w = int(big * (0.016 if long_ else 0.008))
        col = WHITE + ((235 if long_ else 120),)
        d.line((cx + r0 * math.sin(a), cy - r0 * math.cos(a), cx + r * 0.96 * math.sin(a),
                cy - r * 0.96 * math.cos(a)), fill=col, width=w)
    # the time left: an orange arc from the top, two thirds round
    aw = int(big * 0.05)
    ar = r * 1.06
    d.arc((cx - ar, cy - ar, cx + ar, cy + ar), -90, 150, fill=ORANGE + (255,), width=aw)
    for deg in (-90, 150):      # (its ends rounded)
        a = math.radians(deg)
        ex, ey = cx + (ar - aw / 2) * math.cos(a), cy + (ar - aw / 2) * math.sin(a)
        d.ellipse((ex - aw / 2, ey - aw / 2, ex + aw / 2, ey + aw / 2), fill=ORANGE + (255,))
    # the hand where the arc ends, and its pin
    a = math.radians(150)
    hx, hy = cx + r * 0.74 * math.cos(a), cy + r * 0.74 * math.sin(a)
    d.line((cx, cy, hx, hy), fill=WHITE + (255,), width=int(big * 0.022))
    pin = big * 0.035
    d.ellipse((cx - pin, cy - pin, cx + pin, cy + pin), fill=ORANGE + (255,))
    d.ellipse((cx - pin * 0.4, cy - pin * 0.4, cx + pin * 0.4, cy + pin * 0.4), fill=WHITE + (255,))
    return canvas.resize((size, size), Image.LANCZOS)


if __name__ == '__main__':
    icon(192).save(os.path.join(ASSETS, 'dial-icon.png'))
    icon(512).save(os.path.join(ASSETS, 'dial-icon-512.png'))
    print('dial-icon.png, dial-icon-512.png')
