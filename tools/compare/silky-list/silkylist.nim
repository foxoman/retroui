## The kit's `list` bench scene (tools/bench.nim) written with treeform's silky: 100,000 rows of three
## texts, scrolled 8 pixels a frame, 600 frames; the process's processor time a frame and its most
## memory, as a JSON line (docs/benchmarks.md, "Beside other kits"). Its font: FONT (a .ttf).

import std/[monotimes, times, os, algorithm, strformat, posix]
import vmath, chroma, windy, silky

proc cpuSeconds(): float =
  var u: Rusage
  discard getrusage(RUSAGE_SELF, addr u)
  float(u.ru_utime.tv_sec) + float(u.ru_utime.tv_usec) / 1e6 + float(u.ru_stime.tv_sec) +
    float(u.ru_stime.tv_usec) / 1e6

proc maxRssMb(): float =
  var u: Rusage
  discard getrusage(RUSAGE_SELF, addr u)
  float(u.ru_maxrss) / 1024

let started = getMonoTime()
createDir("dist")
let builder = newAtlasBuilder(1024, 4)
builder.addFont(getEnv("FONT"), "Default", 14.0)
builder.write("dist/atlas.png")
let window = newWindow("silky list", ivec2(640, 480), vsync = false)
makeContextCurrent(window)
loadExtensions()
let sk = newSilky(window, "dist/atlas.png")

const Frames = 600
const RowH = 20.0
var frame = 0
var offset = 0.0
var cpu0 = -1.0
var gaps: seq[float]
var last = MonoTime()
var firstMs = -1.0
while not window.closeRequested:
  pollEvents()
  sk.beginUi(window, window.size)
  let h = float(window.size.y)
  let first = int(offset / RowH)
  for r in first .. min(99_999, first + int(h / RowH) + 1):
    let y = float32(float(r) * RowH - offset)
    discard sk.drawText("Default", "Row " & $r, vec2(8, y), rgbx(220, 220, 220, 255))
    discard sk.drawText("Default", "Item " & $(r * 7 mod 1000), vec2(140, y), rgbx(220, 220, 220, 255))
    discard sk.drawText("Default", &"{float(r) * 0.37:.2f}", vec2(320, y), rgbx(220, 220, 220, 255))
  sk.endUi()
  window.swapBuffers()
  if firstMs < 0: firstMs = float((getMonoTime() - started).inMicroseconds) / 1000
  # (two seconds at rest first, as the kit's scenes)
  if cpu0 < 0 and (getMonoTime() - started).inMilliseconds > 2000: cpu0 = cpuSeconds()
  if cpu0 >= 0:
    offset += 8
    let now = getMonoTime()
    if last != MonoTime(): gaps.add float((now - last).inMicroseconds) / 1000
    last = now
    inc frame
    if frame >= Frames:
      gaps.sort()
      echo &"""{{"kit":"silky","scene":"list","cpuMsPerFrame":{(cpuSeconds() - cpu0) * 1000 / Frames:.3f},""" &
           &""""medianMs":{gaps[gaps.len div 2]:.2f},"p99Ms":{gaps[int(gaps.len.float * 0.99)]:.2f},""" &
           &""""maxRssMb":{maxRssMb():.1f},"firstFrameMs":{firstMs:.0f}}}"""
      quit 0
