## The web view measured (0.99.33): how much memory each live page takes with the system's engine
## (WebKitGTK here: the app and its web processes together), and how long a frame takes with the
## command palette, the sidebar or a peek window over a page.
##
##   nim c -r -d:release tools/webmeasure.nim           (an X display; RETRO_WEB_TABS=8)
##
## It writes a table of markdown to standard output. A page each is a local page of text and a
## picture; the numbers are each process's share of the memory it uses (Pss: a library they all
## map counted once), every process of the app together.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times, posix]
import retroui

let tabs = max(1, (try: parseInt(getEnv("RETRO_WEB_TABS", "8")) except ValueError: 8))
let page = getTempDir() / "retro-webmeasure.html"
var body = "<!doctype html><title>A page</title><body style='font: 16px sans-serif'>"
for i in 0 ..< 60: body.add "<p>Paragraph " & $i & " of a page of text, to be laid out and drawn.</p>"
body.add "<div style='width:300px;height:200px;background:linear-gradient(red,blue)'></div></body>"
writeFile(page, body)

proc pssKb(pid: int): int =
  ## (a process's share of the memory it uses, KB -- a library several of them map counted once
  ## among them, not in each; 0 when it is gone)
  # (line by line: a /proc file says it is empty, read whole by its size)
  try:
    for line in lines("/proc/" & $pid & "/smaps_rollup"):
      if line.startsWith("Pss:"): return parseInt(line.splitWhitespace()[1])
  except CatchableError: discard

proc parentOf(pid: int): int =
  try:
    for s in lines("/proc/" & $pid & "/stat"):
      return parseInt(s[s.rfind(')') + 2 .. ^1].split(' ')[1])
    -1
  except CatchableError: -1

proc treeKb(): int =
  ## (the app's and every process under it, KB)
  let me = getCurrentProcessId()
  var mine = @[me]
  var changed = true
  var all: seq[int]
  for kind, d in walkDir("/proc"):
    let n = d.extractFilename
    if n.len > 0 and n[0] in Digits: all.add parseInt(n)
  while changed:
    changed = false
    for p in all:
      if p notin mine and parentOf(p) in mine:
        mine.add p
        changed = true
  for p in mine: result += pssKb(p)

proc cpuMs(): float =
  var u: Rusage
  discard getrusage(RUSAGE_SELF, addr u)
  float(int(u.ru_utime.tv_sec) + int(u.ru_stime.tv_sec)) * 1000 +
    float(int(u.ru_utime.tv_usec) + int(u.ru_stime.tv_usec)) / 1000

var
  step = 0              # (the tab being opened; then the overlays)
  since = 0             # (when this step began, ms)
  lastKb = 0
  rows: seq[string]
  overlay = 0           # 0 none, 1 palette, 2 sidebar, 3 peek
  frames = 0
  t0: MonoTime
  c0 = 0.0
  palOpen, sideOpen, peekOpen, peekWide = false
  query = ""
  sideW = 260
  items = @[PaletteItem(title: "New Tab"), PaletteItem(title: "History"), PaletteItem(title: "Settings")]

echo "| Pages open | Memory, all the app's processes | This page |"
echo "|---|---|---|"

app "Web measure", 1024, 700:
  if step < tabs:
    if since == 0:
      since = ui.now
      if step == 0: lastKb = treeKb()
    discard webView("file://" & page, key = "t" & $step)
    if ui.now - since > 2500:
      let kb = treeKb()
      echo "| ", step + 1, " | ", kb div 1024, " MB | ", (kb - lastKb) div 1024, " MB |"
      lastKb = kb
      flushFile(stdout)
      inc step
      since = 0
    wakeIn(100)
  elif step == tabs:
    # (all but the last asleep: their views and processes let go, their history kept)
    discard webView("file://" & page, key = "t" & $(tabs - 1))
    if since == 0:
      since = ui.now
      for i in 0 ..< tabs - 1: webSuspend("t" & $i)
    if ui.now - since > 3000:
      echo "| ", tabs, ", ", tabs - 1, " of them asleep (`webSuspend`) | ", treeKb() div 1024, " MB | |"
      flushFile(stdout)
      inc step
    wakeIn(100)
  else:
    if overlay == 0 and frames == 0:
      echo ""
      echo "| Over the page (a part of it changed each frame) | Frame, wall | Frame, processor |"
      echo "|---|---|---|"
      overlay = 1
    palOpen = overlay == 1
    sideOpen = overlay == 2
    peekOpen = overlay == 3
    # (0.99.34: a frame as one is made in use -- one small part changed, a count in the overlay --
    # not the whole window drawn again: `invalidate` timed that, and what is under an overlay is
    # not drawn again when it did not change)
    if sideOpen:
      sidebar(sideOpen, sideW):
        label "Frame " & $frames
        for i in 0 ..< 12: label "Tab " & $i
    discard webView("file://" & page, key = "t" & $(tabs - 1))
    if palOpen:
      query = $(frames mod 10)
      discard commandPalette(palOpen, query, items)
    if peekOpen:
      peekWindow(peekOpen, peekWide, "A link " & $frames):
        discard webView("file://" & page, key = "peek")
    if frames == 30:
      t0 = getMonoTime()
      c0 = cpuMs()
    if frames == 150:
      let wall = float((getMonoTime() - t0).inMicroseconds) / 1000 / 120
      let cpu = (cpuMs() - c0) / 120
      echo "| ", ["", "the command palette", "the sidebar", "a peek window"][overlay], " | ",
           formatFloat(wall, ffDecimal, 2), " ms | ", formatFloat(cpu, ffDecimal, 2), " ms |"
      flushFile(stdout)
      inc overlay
      frames = 0
      if overlay > 3: quitApp()
    else:
      inc frames
    wakeIn(1)
