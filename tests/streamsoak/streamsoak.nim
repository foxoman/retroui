## A live stream watched in a `videoView` for minutes, the program's memory every 10 seconds
## (issue #12: Retro Music's TV grew to gigabytes). `tests/streamsoak/run.sh` makes the stream
## (ffmpeg's HLS, served on 127.0.0.1) and judges the growth.
##
##   streamsoak URL SECONDS       (a line "S s: MB MB" every 10 seconds, then the facts)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import retroui, retroui/[media, memwatch]

let url = paramStr(1)
let secs = parseInt(paramStr(2))
let t0 = epochTime()
var lastAt = 0.0

proc rssMb(): float =
  for l in lines("/proc/self/status"):
    if l.startsWith("VmRSS:"): return parseFloat(l.splitWhitespace()[1]) / 1024

app "streamsoak", 640, 400:
  discard videoView(url, height = 360, w = 640, autoplay = true, controls = false, key = "tv")
  let now = epochTime() - t0
  if now - lastAt >= 10:
    lastAt = now
    echo int(now), " s: ", formatFloat(rssMb(), ffDecimal, 1), " MB"
  if now > secs.float:
    for (k, v) in memoryFacts(): echo "  ", k, ": ", v
    quit(0)
  wakeIn(16)
