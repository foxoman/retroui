#!/usr/bin/env python3
"""Draws the icon of the kit's site (examples/site.nim): a rounded tile of 3.1's teal desktop, a
window on it -- its navy title bar with the control-menu box and two buttons, a white page with a
blue heading and lines of text -- and a soft shadow. Writes examples/assets/site-icon.png
(192 x 192) and site-icon-512.png.

    python3 tools/gensiteicon.py

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
"""

import os
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, '..', 'examples', 'assets')


def tile(size):
    k = size / 512
    o = lambda v: int(round(v * k))
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    grad = Image.new('RGBA', (size, size))
    px = grad.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * size)
            px[x, y] = (int(20 - 10 * t), int(150 - 40 * t), int(150 - 40 * t), 255)
    mask = Image.new('L', (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([o(24), o(24), size - o(24), size - o(24)], radius=o(110), fill=255)
    img.paste(grad, (0, 0), mask)
    sheen = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse([o(-60), o(-260), size + o(60), o(250)], fill=(255, 255, 255, 40))
    img = Image.alpha_composite(img, Image.composite(sheen, Image.new('RGBA', (size, size)), mask))
    # the window's shadow
    sh = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rectangle([o(108), o(124), o(420), o(420)], fill=(0, 30, 30, 130))
    sh = sh.filter(ImageFilter.GaussianBlur(o(12) or 1))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)
    # the frame, the title bar, its boxes
    d.rectangle([o(96), o(104), o(408), o(404)], fill=(192, 192, 192, 255), outline=(0, 0, 0, 255), width=max(1, o(5)))
    d.rectangle([o(104), o(112), o(400), o(160)], fill=(0, 0, 128, 255))
    for x0 in (o(108), o(312), o(356)):
        d.rectangle([x0, o(116), x0 + o(40), o(156)], fill=(192, 192, 192, 255), outline=(0, 0, 0, 255),
                    width=max(1, o(3)))
    d.rectangle([o(116), o(132), o(140), o(140)], fill=(255, 255, 255, 255), outline=(0, 0, 0, 255),
                width=max(1, o(2)))
    d.polygon([(o(320), o(128)), (o(344), o(128)), (o(332), o(144))], fill=(0, 0, 0, 255))
    d.polygon([(o(364), o(144)), (o(388), o(144)), (o(376), o(128))], fill=(0, 0, 0, 255))
    # the page: a heading, a rule, lines of text
    d.rectangle([o(112), o(172), o(392), o(392)], fill=(255, 255, 255, 255), outline=(128, 128, 128, 255),
                width=max(1, o(3)))
    d.rectangle([o(132), o(194), o(300), o(222)], fill=(0, 0, 160, 255))
    d.rectangle([o(132), o(234), o(372), o(238)], fill=(150, 150, 150, 255))
    for i, w in enumerate((236, 210, 228, 180, 220)):
        y = o(256 + i * 26)
        d.rectangle([o(132), y, o(132 + w), y + o(10)], fill=(70, 70, 70, 255))
    return img


if __name__ == '__main__':
    for size, name in ((192, 'site-icon.png'), (512, 'site-icon-512.png')):
        tile(size).save(os.path.join(ASSETS, name), optimize=True)
        print('wrote', name)
