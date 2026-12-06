## How many pixels of a PNG are a color, near enough (each channel within `tol`): the device
## check's script counts what the emulator's screen shows (tests/android/devicecheck.sh).
##
##   colorcount SCREEN.png RRGGBB [TOL]       prints the count

import std/[os, strutils]
import retroui/imaging

let args = commandLineParams()
if args.len < 2:
  quit "colorcount SCREEN.png RRGGBB [TOL]"
let b = decodePng(readFile(args[0]))
let want = parseHexInt(args[1])
let tol = if args.len > 2: parseInt(args[2]) else: 24
var n = 0
for p in b.px:
  var near = true
  for sh in [0, 8, 16]:
    if abs(int((p shr sh) and 255) - ((want shr sh) and 255)) > tol:
      near = false
      break
  if near: inc n
echo n
