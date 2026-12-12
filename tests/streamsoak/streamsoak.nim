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

var playedFrom, playedTo = -1         # (0.99.20) the stream's position, first and last: played
var error = ""

app "streamsoak", 640, 400:
  let ev = videoView(url, height = 360, w = 640, autoplay = true, controls = false, key = "tv")
  if ev.error.len > 0: error = ev.error
  if ev.playing:
    if playedFrom < 0: playedFrom = ev.positionMs
    playedTo = ev.positionMs
  let now = epochTime() - t0
  if now - lastAt >= 10:
    lastAt = now
    echo int(now), " s: ", formatFloat(rssMb(), ffDecimal, 1), " MB (at ", ev.positionMs div 1000, " s)"
  if now > secs.float:
    for (k, v) in memoryFacts(): echo "  ", k, ": ", v
    # (a player that never played grows nothing: the stream played for most of the time)
    let played = (playedTo - playedFrom) div 1000
    echo "played: ", played, " s of the stream", (if error.len > 0: " (" & error & ")" else: "")
    quit(if played >= secs div 2: 0 else: 3)
  wakeIn(16)
