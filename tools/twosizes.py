#!/usr/bin/env python3
"""Is an app the same at 200 % as at 100 %, only finer?

The app is run twice, headless as its tests are: at 100 % in a window of
900 x 640, and at 200 % in one twice as large (a tablet, a 4K screen). The
second picture, halved, is laid beside the first: what is not at the same
place in both is a size the app gave in the screen's pixels, or scaled
twice (`tools/scalecheck.py` finds most of them in the source).

    python3 tools/twosizes.py ./app
    python3 tools/twosizes.py ./app --size:420x840 --out:both.png --script:"wait:1.5"

It says how much of the window differs and writes the two side by side
(twosizes.png). Under 5 % is text falling a little otherwise; over 10 % is
worth a look. It needs Pillow, numpy and a display (Xvfb does).

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import os
import subprocess
import sys
import tempfile


def shot(app, w, h, scale, script, folder):
    out = os.path.join(folder, f'{scale}.png')
    env = dict(os.environ, HOME=folder, RETRO_TEST='1', RETRO_SCALE=str(scale),
               RETRO_SIZE=f'{w * scale // 100}x{h * scale // 100}', RETRO_SCRIPT=script,
               RETRO_SNAPSHOT=out)
    subprocess.run([app], env=env, timeout=60, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if not os.path.exists(out):
        sys.exit(f'twosizes: {app} gave no picture at {scale} %')
    return out


def main():
    app, size, out, script = '', '900x640', 'twosizes.png', 'wait:1.2'
    for a in sys.argv[1:]:
        if a.startswith('--size:'):
            size = a[7:]
        elif a.startswith('--out:'):
            out = a[6:]
        elif a.startswith('--script:'):
            script = a[9:]
        else:
            app = os.path.abspath(a)
    if not app:
        sys.exit(__doc__)
    import numpy as np
    from PIL import Image, ImageFilter
    w, h = (int(v) for v in size.split('x'))
    with tempfile.TemporaryDirectory() as folder:
        one = Image.open(shot(app, w, h, 100, script, folder)).convert('RGB')
        two = Image.open(shot(app, w, h, 200, script, folder)).convert('RGB').resize(one.size, Image.BOX)
    soft = [np.asarray(p.convert('L').filter(ImageFilter.GaussianBlur(4)), int) for p in (one, two)]
    differ = float((abs(soft[0] - soft[1]) > 24).mean()) * 100
    both = Image.new('RGB', (one.width * 2 + 6, one.height), (255, 0, 255))
    both.paste(one, (0, 0))
    both.paste(two, (one.width + 6, 0))
    both.save(out)
    print(f'twosizes: {os.path.basename(app)}: {differ:.1f} % of the window differs ({out})')


if __name__ == '__main__':
    main()
