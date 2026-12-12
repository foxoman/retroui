## etc2pack: pictures made ETC2 for an app to ship -- each PNG, JPEG, BMP, GIF or WebP given written
## beside it as a .ktx file the GPU reads as it is (`retroui/etc2`): a poster, a backdrop, an icon
## a quarter or an eighth of its memory on the GPU, and sent there without being unpacked.
##
##   nim r -d:release tools/etc2pack.nim assets/poster.png assets/backdrop.jpg
##   nim r -d:release tools/etc2pack.nim --alpha assets/icon.png       (with its alpha, always)
##   nim r -d:release tools/etc2pack.nim --opaque assets/photo.png     (without: half the size)
##
## The app reads one as any picture: `loadPicture("poster.ktx")`, or built in --
## `pictureFromBytes(staticRead("assets/poster.ktx"))`. Drawn by the processor, or on a GPU without
## ETC2, it is unpacked first.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math, strutils]
import retroui/[etc2, gfx, imaging]

var alpha = -1
var files: seq[string]
for a in commandLineParams():
  case a
  of "--alpha": alpha = 1
  of "--opaque": alpha = 0
  of "-h", "--help":
    echo "etc2pack [--alpha | --opaque] PICTURE...  (each written as PICTURE.ktx beside it)"
    quit 0
  else: files.add a
if files.len == 0:
  echo "etc2pack [--alpha | --opaque] PICTURE...  (each written as PICTURE.ktx beside it)"
  quit 1
var failed = 0
for f in files:
  let src = loadPicture(f, 16384, 16384)
  if src == nil:
    echo f, ": not a picture read here"
    inc failed
    continue
  let pic = etc2Of(src, alpha)
  let back = etc2Pixels(pic)
  let full = toFormat(src, bfArgb32)
  var se = 0.0
  for i in 0 ..< full.px.len:
    for sh in [16, 8, 0]:
      let d = float(int((full.px[i] shr sh) and 255) - int((back[i] shr sh) and 255))
      se += d * d
  let psnr = 10 * log10(255.0 * 255.0 / max(se / float(max(1, full.px.len * 3)), 1e-9))
  let dest = f.changeFileExt("ktx")
  writeFile(dest, ktxBytes(pic))
  echo dest, ": ", pic.w, " x ", pic.h, (if pic.format == bfEtc2Alpha: ", with alpha" else: ""),
       ", ", pic.packed.len, " bytes on the GPU (", pic.w * pic.h * 4, " as pixels), ",
       formatFloat(psnr, ffDecimal, 1), " dB"
quit(if failed > 0: 1 else: 0)
