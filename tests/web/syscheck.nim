## What a page asks of the browser (0.99.59, tests/web/sys.js): the world's time zones, how the device is
## held and shaken, the device's own lock, a notification's buttons, a camera's zoom and a photo at its
## whole size, the ring on the tab's icon. (0.99.60) Anything of the browser's by its name (`retroui/anyapi`).
##
##   sh tests/web/run.sh sys
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times, sequtils]
import retroui, retroui/[device, timezones, notify, capture, system, anyapi]

var
  ready, photoAsked = false
  said, capsSaid, motionSaid = ""
  ring = -1.0
  ticked = 0.0
  ticks = 0

proc say(key, now: string; last: var string) =
  if now != last:
    last = now
    echo key, " ", now

app "syscheck", 640, 720:
  label "What the page asks of the browser"
  if button("Unlock"): echo "ASKED ", askUnlock("To show what is private")
  let bUnlock = ui.lastRect
  if button("Notify"): echo "NOTIFIED ", notify("A title", "Its words", tag = "one", actions = ["Read", "Later"])
  let bNotify = ui.lastRect
  if button("Ring"):
    ring = if ring < 0: 0.4 else: -1.0
    echo "RING ", iconProgress(ring)
  let bRing = ui.lastRect
  if button("Photo"):
    cameraPhoto("cam", "/tmp/still.jpg")
    photoAsked = true
  let bPhoto = ui.lastRect
  if button("Zoom"): cameraZoom("cam", 2.0)
  let bZoom = ui.lastRect
  if button("Small"): echo "SMALL ", pictureInPicture(16, 9)
  let bSmall = ui.lastRect
  let came = sharedIn()
  if came.text.len > 0: echo "SHARED ", came.text.replace("\n", " / ")
  for f in came.files: echo "FILE ", f.extractFilename, " ", readFile(f).len, " ", readFile(f)[0 ..< 5]
  if pipChanged(): echo "PIP ", inPictureInPicture()
  if inPictureInPicture():
    # (a clock that goes on in the small window)
    if epochTime() - ticked > 0.2:
      ticked = epochTime()
      inc ticks
      echo "TICK ", ticks
    wakeIn(100)
  let ev = cameraView("cam", height = 200)
  if ev.photo.len > 0: echo "PHOTO ", ev.photo, " ", (try: getFileSize(ev.photo) except OSError: -1)
  let c = cameraCaps("cam")
  say "CAPS", [c.zoomMin, c.zoomMax].join(" ") & " " & $c.flash & " " & $c.focus & " " & $c.photoW & " " & $c.photoH, capsSaid
  say "UNLOCK", $unlockAnswer() & " " & $canUnlock(), said
  for (tag, action) in notificationActions(): echo "ACTION ", tag, " ", action
  if startMotion():
    let m = motion()
    if m.ok:
      say "MOTION", [m.tiltX, m.tiltY, m.jolt[0]].mapIt(it.formatFloat(ffDecimal, 2)).join(" "), motionSaid
    if shaken(): echo "SHAKEN"
  if ui.key == KeyF9: discard                    # (a key makes a frame: the check reads the motion with it)
  if not ready:
    ready = true
    # (0.99.60: retroui/anyapi)
    echo "ANY cores ", jsGet("navigator.hardwareConcurrency")
    echo "ANY screen ", jsGet("screen"){"width"}, " ", jsGet("screen.width")
    echo "ANY none ", jsGet("navigator.noSuchThing"), " [", apiError(), "] ", jsGet("no.such.thing"), " [", apiError(), "]"
    echo "ANY set ", jsSet("document.title", %"Said \"by\" Nim\ttab"), " ", jsGet("document.title")
    echo "ANY call ", jsCall("Math.max", 3, 7.5, -2), " ", jsCall("document.title.slice", 0, 4), " ",
         jsCall("document.querySelectorAll", "canvas").len
    echo "ANY wrong ", jsCall("document.title"), " [", apiError(), "] ", jsCall("decodeURIComponent", "%"), " [", apiError(), "]"
    echo "ANY list ", jsCall("Array.of", 1, "two", [3, 4], %*{"five": 5})
    jsAsk("navigator.storage.estimate", proc (r: JsonNode) = echo "ANY estimate ", r{"quota"}.getBiggestInt > 0)
    jsAsk("fetch", %"nowhere://x", proc (r: JsonNode) = echo "ANY failed ", r, " ", apiError().len > 0)
    jsAsk("Math.min", %*[4, 2], proc (r: JsonNode) = echo "ANY atonce ", r)
    jsListen("window", "retro-test", proc (e: JsonNode) = echo "ANY heard ", e{"detail"}, " ", e{"type"})
    for (n, r) in [("unlock", bUnlock), ("notify", bNotify), ("ring", bRing), ("photo", bPhoto), ("zoom", bZoom), ("small", bSmall)]:
      echo "AT ", n, " ", int(r.x), " ", int(r.y), " ", int(r.w), " ", int(r.h)
    let summer = fromUnix(1_784_000_000)          # (July 2026)
    let winter = fromUnix(1_768_000_000)          # (January 2026)
    for z in ["Asia/Muscat", "Europe/Paris", "America/New_York", "Australia/Lord_Howe", "Asia/Kolkata", "Etc/Nowhere"]:
      echo "ZONE ", z, " ", zoneKnown(z), " ", utcOffsetAt(z, summer), " ", utcOffsetAt(z, winter), " ",
           summerTimeAt(z, summer), " ", summerTimeAt(z, winter), " ", zoneAbbrev(z, winter)
    echo "ZONES ", zoneNames().len
    # (the hour before and after Paris's clocks go forward: March 29, 2026, 01:00 UTC)
    echo "TURN ", utcOffsetAt("Europe/Paris", fromUnix(1_774_745_999)), " ", utcOffsetAt("Europe/Paris", fromUnix(1_774_746_000))
    echo "READY"
