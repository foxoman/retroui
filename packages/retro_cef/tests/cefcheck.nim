## The CEF engine checked for real (in CI, on Xvfb): a page drawn by Chromium off the screen and
## painted in the app's frame -- its colors where they should be --, `retro.post` coming back, a
## press given to it through the kit, `webRun`'s answer. "PASS"/"FAIL" a line; the exit code 1 when
## one failed.
##
##   sh packages/retro_cef/get-cef.sh build/cef          (its folder printed last: CEF below)
##   nim c -d:cefRoot=$CEF --path:src --path:packages/retro_cef/src -o:build/cefcheck/cefcheck \
##     packages/retro_cef/tests/cefcheck.nim
##   cp -r $CEF/Release/* $CEF/Resources/* build/cefcheck/
##   xvfb-run -a -s "-screen 0 1280x800x24" build/cefcheck/cefcheck
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[times, strutils]
import retroui, retroui/htmlview, retro_cef
import retroui/uirelays/input except sleep

const Page = "html:<!doctype html><html><body style=\"margin:0;background:#2050c0\">" &
  "<button id=\"b\" style=\"width:100%;height:160px;font-size:24px;background:#f0c020;border:0\">" &
  "Press me</button><script>document.getElementById('b').onclick=function(){retro.post('clicked')};" &
  "retro.post('ready');</script></body></html>"

var
  failed = 0
  ready, clicked, fed, colorsOk, answered = false
  asked = -1
  started = epochTime()
  done = false

proc note(ok: bool; what: string) =
  echo (if ok: "PASS " else: "FAIL "), what
  if not ok: inc failed

if not cefAvailable():
  echo "FAIL Chromium did not start (cefAvailable)"
  quit(1)

app "CEF check", 640, 420:
  let ev = webView(Page, key = "cef", height = 300, engineName = "cef", inFrame = true)
  let r = ui.lastRect
  for m in ev.messages:
    if m == "ready": ready = true
    elif m == "clicked": clicked = true
  for res in ev.results:
    if res.id == asked and "6" in res.value: answered = true
  let shown = epochTime() - started
  if ready and asked < 0: asked = webRun("cef", "2 * 3")
  if ready and not colorsOk and shown > 1.0:
    # (the button's yellow at its middle, the page's blue under it: Chromium's pixels in the frame)
    let pic = framePicture()
    if pic != nil:
      let s = max(1, pic.w div ui.w)
      proc at(x, y: int): uint32 = pic.px[(y * s) * pic.w + x * s]
      let top = at(r.x + r.w div 2, r.y + 60)
      let low = at(r.x + r.w div 2, r.y + 240)
      let yellow = ((top shr 16) and 0xFF) > 200 and ((top shr 8) and 0xFF) > 160 and (top and 0xFF) < 80
      let blue = (low and 0xFF) > 150 and ((low shr 16) and 0xFF) < 80
      colorsOk = yellow and blue
  if ready and colorsOk and not fed:
    let x = r.x + r.w div 2
    let y = r.y + 60
    feedEvent(Event(kind: MouseMoveEvent, x: x, y: y))
    feedEvent(Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton, clicks: 1))
    feedEvent(Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton))
    fed = true
  if not done and ((clicked and answered) or shown > 30.0):
    done = true
    note(ready, "the page loaded and retro.post came back")
    note(colorsOk, "its pixels painted in the app's frame (the button's yellow over the page's blue)")
    note(clicked, "a press given to it through the kit")
    note(answered, "webRun's answer")
    webClose("cef")
    closeApp()
  wakeIn(16)

echo "cefcheck: ", (if failed == 0: "all passed" else: $failed & " failed")
quit(if failed == 0: 0 else: 1)
