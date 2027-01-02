## A page's two fingers, the clipboard's HTML and the microphone as it comes (0.99.63, tests/web/hands.js).
##
##   sh tests/web/run.sh hands
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/strutils
import retroui, retroui/[soundstream, livevideo]

var
  ready = false
  words, was = ""
  mic = SoundStream(nil)
  heard, loud = 0
  told = -1
  zoom = 1.0
  far: LiveVideo
  farTold = 0'i64
  farError = ""

app "handscheck", 640, 720:
  label "Two fingers, a paste, a microphone"
  if button("Put"): echo "PUT ", putClipboardHtml("<b>Bold</b> & <i>more</i>", "Bold & more"), " ", getClipboardHtml()
  let bPut = ui.lastRect
  if button("Listen"):
    mic = openMicrophone()
    echo "MIC ", mic.device, " waiting ", mic.waiting, " ", mic.error
  let bListen = ui.lastRect
  if button("Deaf") and mic != nil:
    mic.close()
    echo "CLOSED"
    mic = nil
  let bDeaf = ui.lastRect
  if button("Far"):
    # (the tests' own small stream: a packet with the sets and a key picture, then those after it)
    echo "FAR ready ", liveVideoReady()
    far = openLiveVideo()
    const stream = staticRead("../data/media/live.h264")
    var i = 0
    for s in livePackets(lcH264, stream):
      if i < 8: discard far.feed(stream[s], tag = 100 + i)
      inc i
  let bFar = ui.lastRect
  if far != nil:
    let r = liveView(far, height = 120)
    if far.shownTag != farTold:
      farTold = far.shownTag
      let b = far.picture
      echo "SHOWN ", farTold, " ", b.w, " ", b.h, " ", toHex(b.px[20 * b.w + 120]), " ", toHex(b.px[20 * b.w + 300]), " in ", r.w, " ", r.h,
           " by ", far.decoder
    if far.error != farError:
      farError = far.error
      echo "FARERROR ", farError
  discard edit(words)
  let bWords = ui.lastRect
  if words != was:
    was = words
    echo "PASTED [", words, "] [", getClipboardHtml(), "]"
  let field = place(600, 300)
  fill(field, color(230, 235, 240))
  if interact(makeId(77), field).clicked:
    echo "CLICK"
  # (two fingers: where they are, and what they did to a picture's size)
  if ui.turn != 0: echo "TURNED ", ui.turn.formatFloat(ffDecimal, 2)
  if ui.pinch != 1 or ui.panDX != 0 or ui.panDY != 0:
    zoom *= ui.pinch
    echo "TWO ", zoom.formatFloat(ffDecimal, 2), " at ", int(ui.fingers[0].x), " ", int(ui.fingers[0].y), " ",
         int(ui.fingers[1].x), " ", int(ui.fingers[1].y), " from ", ui.pinchFrom.x, " ", ui.pinchFrom.y
  if mic != nil:
    var piece: array[480, int16]
    while (let n = mic.read(piece); n > 0):
      heard += n
      for x in piece: loud = max(loud, abs(int(x)))
    if mic.error.len > 0 and told != -2:
      told = -2
      echo "MICERROR ", mic.error
    if heard div 12000 > told and told != -2:
      told = heard div 12000
      echo "HEARD ", heard, " loud ", loud, " ready ", mic.ready, " lost ", mic.lost
    wakeIn(20)
  if not ready:
    ready = true
    for (n, r) in [("put", bPut), ("listen", bListen), ("deaf", bDeaf), ("words", bWords), ("field", field), ("far", bFar)]:
      echo "AT ", n, " ", r.x + r.w div 2, " ", r.y + r.h div 2
    echo "READY"
