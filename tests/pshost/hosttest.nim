## retroui/pshost on Windows: the test plug-in (testplugin.c) found by its PiPL and run --
## its two bands, its setting kept. Built and run by tests/pshost/run.sh.

import std/os
import retroui/[pshost, photofx, photo, gfx]

let dir = paramStr(1)
let ps = scanPsPlugins(dir)
doAssert ps.len == 1, "the plug-in found: " & $ps.len
doAssert ps[0].name == "Test Invert" and ps[0].category == "Retro Tests" and ps[0].entry == "PluginMain",
         "its name, category and entry: " & ps[0].name & " / " & ps[0].category & " / " & ps[0].entry
doAssert ps[0].runsHere, "it runs here"
var im = newImg(40, 30)
for i in 0 ..< im.px.len: im.px[i] = argb(200, i mod 200, 50, 100)
let o = runPsPlugin(ps[0], im, rect(0, 0, 40, 30), showDialog = false)
for i in 0 ..< o.px.len:
  let p = o.px[i]
  doAssert rOf(p) == min(255, 255 - (i mod 200) + 10) and gOf(p) == 215 and bOf(p) == 165 and (p shr 24) == 200,
           "pixel " & $i & ": " & $rOf(p) & " " & $gOf(p) & " " & $bOf(p)
doAssert ps[0].params.len == 4, "its setting kept: " & $ps[0].params.len
# (a part of the picture: only that part changed)
let o2 = runPsPlugin(ps[0], im, rect(10, 5, 20, 10), showDialog = false)
doAssert o2.px[0] == im.px[0] and rOf(o2.px[5 * 40 + 10]) == 255 - ((5 * 40 + 10) mod 200) + 10, "a part of it"
echo "pshost ok"
