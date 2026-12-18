#!/bin/sh
# The terminal driver in a terminal that draws pictures (0.99.35): kitty under Xvfb, the app
# (tests/term/termapp.nim) told it is over a line (SSH_CONNECTION) -- its frames in the stream:
# the first whole, then only the changed part, kitty's picture edited in place, zlib --; a
# screenshot of the screen after each and their colours counted. Needs kitty, xvfb and
# ImageMagick's import (Python's PIL counts the colours):
#
#   apt install kitty xvfb imagemagick python3-pil
#   sh tests/term/kittycheck.sh
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
cd "$(dirname "$0")/../.."
out=${RETRO_KITTY_OUT:-build/kittycheck}
mkdir -p "$out"
nim c -d:release --hints:off --path:src -o:"$out/termapp" tests/term/termapp.nim || exit 1
count() {   # count FILE RRGGBB: its pixels of that colour
  python3 -c "
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB')
c = tuple(int(sys.argv[2][i:i+2], 16) for i in (0, 2, 4))
px = im.get_flattened_data() if hasattr(im, 'get_flattened_data') else im.getdata()
print(sum(1 for p in px if p == c))" "$1" "$2"
}
rm -f "$out/go" "$out/stop" "$out/first.png" "$out/after.png"
# (0.99.36: the screen looked at until the first frame is there -- a runner's kitty took more than
# the two and a half seconds it was given --, then the app told to change a part (`go`), the
# screen looked at until it shows; each for half a minute at most)
xvfb-run -a -s "-screen 0 1024x700x24 +extension GLX" sh -c "
  LIBGL_ALWAYS_SOFTWARE=1 kitty --config NONE -o background=#000000 -o remember_window_size=no \
    -o initial_window_width=900 -o initial_window_height=600 \
    env RETRO_DRIVER=term SSH_CONNECTION='1 2 3 4' $out/termapp > $out/kitty.log 2>&1 &
  n=0
  while [ \$n -lt 60 ]; do
    import -window root $out/shot.png
    [ \$(python3 -W ignore -c \"from PIL import Image; im = Image.open('$out/shot.png').convert('RGB'); print(sum(1 for p in im.getdata() if p == (255, 0, 255)))\") -gt 20000 ] && break
    sleep 0.5; n=\$((n + 1))
  done
  cp $out/shot.png $out/first.png
  touch $out/go
  n=0
  while [ \$n -lt 60 ]; do
    sleep 0.5; n=\$((n + 1))
    import -window root $out/shot.png
    [ \$(python3 -W ignore -c \"from PIL import Image; im = Image.open('$out/shot.png').convert('RGB'); print(sum(1 for p in im.getdata() if p == (0, 255, 0)))\") -gt 2000 ] && break
  done
  cp $out/shot.png $out/after.png
  touch $out/stop
  sleep 2"
m1=$(count "$out/first.png" ff00ff)
g1=$(count "$out/first.png" 00ff00)
m2=$(count "$out/after.png" ff00ff)
g2=$(count "$out/after.png" 00ff00)
failed=0
if [ "${m1:-0}" -gt 20000 ]; then echo "PASS the first frame drawn by kitty: $m1 magenta pixels"
else echo "FAIL the first frame: $m1 magenta pixels"; failed=1; fi
if [ "${g2:-0}" -gt 2000 ] && [ "${m2:-0}" -gt 10000 ] && [ "${g1:-0}" -lt 100 ]; then
  echo "PASS the changed part alone, kitty's picture edited: $g2 green pixels, $m2 magenta kept"
else echo "FAIL the changed part: $g2 green, $m2 magenta (before: $g1 green)"; failed=1; fi
[ $failed -eq 0 ] || { echo "-- kitty said:"; tail -20 "$out/kitty.log"; }
exit $failed
