## The Android audit's "not tried here" tried in the emulator (0.99.34, docs/android-audit.md), and the
## WebView's keys and its telling the app: each a phase the script (tests/android/auditcheck.sh)
## answers with adb, as a person would --
##
##   webview    a page's field tapped and typed into: the letters reach the page (it posts them),
##              and Android's WebView told the app the page changed (`systemRelays.webChanged`)
##   names      (0.99.61, from Rate Monitor) a page scrolled off the screen that a script is run in, with
##              `webDesktopMode`: it loads and answers all the same, and its requests -- a small server of the
##              app's own hears them -- have a computer's name, nothing of the app's package or of a web view
##   back       Back pressed over a dialog: the dialog closes, the app stays (Android 16: Back
##              through its listener, not a key)
##   text       Android's font size set larger: the kit's text grows -- less than the setting from
##              Android 14 on, as Android's own does
##   sideways   a camera's cutout put on the emulator and the phone turned: the window's safe margins
##              keep the cutout's side clear
##   mouse      a mouse's click in a text field: it comes as a mouse's, and the text's pointer is asked
##              of Android
##   full       `fullScreenWindow` (0.99.52): the system's bars away, nothing of the window's kept for
##              them, and back
##   finer      the screen's density changed while the app runs, as a folding phone's other screen: the
##              app's sizes go with it
##   swipe      a finger's swipe up that begins on a slider: the page scrolls, the slider keeps its value;
##              one across it sets it
##   home       (0.99.54) `setBackPreview` on the app's first page: Android's Back leaves the app in the
##              background when its icon opened it, ends it when it was opened another way, as here (Android 14 on)
##
## Its lines -- PASS, FAIL, SKIP, INFO -- go to results.txt in its data folder; phase.txt says what it
## shows now, and it waits for ack-PHASE there before going on.
##
##   retroapk tests/android/auditcheck.nim --debuggable --abi:x86_64 --cleartext --permission:INTERNET \
##     -o:build/auditcheck.apk
##   sh tests/android/auditcheck.sh build/auditcheck.apk live/audit
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils, net]
import retroui
import retroui/[htmlview, native]
import retroui/uirelays/[services, screen]

type Phase = enum phWebview = "webview", phNames = "names", phBack = "back", phText = "text", phSideways = "sideways",
                  phMouse = "mouse", phFull = "full", phFiner = "finer", phSwipe = "swipe",
                  phAcross = "across", phHome = "home", phDone = "done"

var
  outDir = getEnv("RETRO_LIVE_OUT")
  lines: seq[string]
  phase = phWebview
  phaseAt = 0
  toldBefore = -1
  posted = ""
  pageSaw: seq[string]              # (0.99.40: what the page said it saw: presses, focus, keys)
  dialogOpen = false
  textBefore = 0.0
  safeBefore: ScreenLayout
  typedIn = ""
  ackAt = 0
  fullStep, fullAt = 0
  fineBefore = 0
  loud = 30
  slideAt, slideWas: Rect
  backCame = false                  # (a Back that should have been Android's came to the app)
  cursors: seq[CursorKind]
if outDir.len == 0: outDir = dataDir("auditcheck")
createDir(outDir)

proc say(line: string) =
  echo line
  lines.add line

proc enter(p: Phase) =
  phase = p
  phaseAt = ui.now
  try: writeFile(outDir / "phase.txt", $p)
  except IOError: discard
  ui.redraw = true

proc acked(p: Phase): bool = fileExists(outDir / ("ack-" & $p))

proc spot(what: string; r: Rect) =
  ## (where the script taps: the middle of `r`, device pixels)
  try: writeFile(outDir / (what & ".txt"), $((r.x + r.w div 2) * pxScale) & " " & $((r.y + r.h div 2) * pxScale))
  except IOError: discard

proc textScaleNow(): float = systemPrefs().textScale   # (asked again 10 seconds after the last)

proc finish() =
  enter phDone
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\nDONE\n")
  except IOError: discard

# (0.99.35: the field the page's whole height -- the script taps the view's middle, and the field of
# 0.99.34, at its top, was missed: the letters went nowhere. 0.99.41: as wide as the view and as
# high -- without a viewport the WebView laid the page out 980 wide and showed it whole, the field
# 260 of its 968 at the top, and Android 11's and 15's small emulators' tap at the middle went to
# the body under it: what the page saw said so, "down touch BODY 490,483")
const Page = "html:<html><head><meta name=viewport content='width=device-width,initial-scale=1'>" &
             "</head><body style='margin:0'><textarea id=f autofocus style='font-size:40px;" &
             "box-sizing:border-box;width:90%;height:calc(100vh - 40px);margin:20px 5%' " &
             "oninput='retro.post(this.value)'></textarea>" &
             # (0.99.40: what the page saw -- a press, where and on what, the focus, a key --, said
             # when the letters do not come: Android 11's and 15's emulators, the WebView served the
             # keyboard, the keys given to it, nothing typed)
             "<script>function n(s){retro.post('~'+s)}" &
             "addEventListener('pointerdown',function(e){n('down '+e.pointerType+' '+e.target.tagName+' '+e.clientX+','+e.clientY)},true);" &
             "addEventListener('focusin',function(e){n('focus '+e.target.tagName)},true);" &
             "addEventListener('keydown',function(e){n('key '+e.key)},true);" &
             "addEventListener('load',function(){n('loaded, focus on '+(document.activeElement||{}).tagName+', '+" &
             "innerWidth+'x'+innerHeight+' at '+devicePixelRatio)})</script></body></html>"

# (0.99.61: a server of the app's own, which answers each page with what it was asked with)
var
  server: Socket
  serving: Thread[Socket]
  asked = 0
  heard = ""
proc serve(s: Socket) {.thread.} =
  while true:
    var c: Socket
    try:
      s.accept(c)
      var said = ""
      while true:
        let l = c.recvLine(timeout = 5000)
        if l == "\r\n" or l.len == 0: break
        said.add l.multiReplace(("&", "&amp;"), ("<", "&lt;")) & "\n"
      let body = "<!doctype html><title>names</title><pre id=h>" & said & "</pre>"
      c.send("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\nContent-Length: " & $body.len & "\r\n\r\n" & body)
      c.close()
    except CatchableError: discard

let setCursorWas = windowRelays.setCursor
windowRelays.setCursor = proc (c: CursorKind) =
  cursors.add c
  if setCursorWas != nil: setCursorWas(c)

# (0.99.56: RETRO_AUDIT_FROM=back: from that phase on -- an emulator with no KVM is too slow for a WebView, whose own
# watch ends the app)
block:
  let first = getEnv("RETRO_AUDIT_FROM")
  for p in Phase:
    if $p == first: phase = p
  dialogOpen = phase == phBack
enter phase
app "Auditcheck", 400, 600:
  if phaseAt == 0: phaseAt = ui.now             # (begun before the window: the first frame's time)
  let since = ui.now - phaseAt
  case phase
  of phWebview:
    if toldBefore < 0 and systemRelays.webChanged != nil: toldBefore = systemRelays.webChanged()
    let ev = webView(Page, height = 300, key = "audit")
    spot("webview", ui.lastRect)
    for m in ev.messages:
      if m.startsWith("~"):
        if pageSaw.len < 12: pageSaw.add m[1 .. ^1]
      else: posted = m
    # (0.99.37: the page loaded -- it told the app it changed --: the script taps it now)
    if systemRelays.webChanged != nil and systemRelays.webChanged() > toldBefore and
       not fileExists(outDir / "webready"):
      try: writeFile(outDir / "webready", "") except IOError: discard
    if acked(phWebview):
      # (0.99.52: 20 seconds from the typing, not from the start: an emulator with no KVM loads its first page in that)
      if ackAt == 0: ackAt = ui.now
      if posted == "abc" or ui.now - ackAt > 20_000:
        if posted == "abc": say "PASS the WebView: a field tapped and typed into, the letters in the page"
        else: say "FAIL the WebView: the letters typed did not reach the page (" & posted.escape &
                  "; the keys with " & (if underHasKeys().len > 0: underHasKeys() else: "the app") &
                  "; the page saw: " & (if pageSaw.len > 0: pageSaw.join(" | ") else: "nothing") & ")"
        let told = if systemRelays.webChanged != nil: systemRelays.webChanged() else: -1
        if told < 0: say "FAIL the WebView: the glue does not tell the app when a page changes"
        elif told > toldBefore: say "PASS the WebView told the app the page changed (" & $(told - toldBefore) & " times)"
        else: say "FAIL the WebView never told the app the page changed"
        enter phNames
    wakeIn(200)
  of phNames:
    label "A page out of sight, asked."
    if server == nil:
      server = newSocket()
      server.setSockOpt(OptReuseAddr, true)
      server.bindAddr(Port(0), "127.0.0.1")
      server.listen()
      createThread(serving, serve, server)
      webDesktopMode("names", true)
    pushFrame(rect(0, -4000, 300, 5000))
    let ev {.cursor.} = webView("http://127.0.0.1:" & $int(server.getLocalAddr()[1]) & "/", height = 200, key = "names")
    discard popFrame()
    if asked == 0 or since div 1000 > asked:
      asked = max(1, since div 1000)
      webRun("names", "(document.getElementById('h')||{}).textContent")
    for r in ev.results:
      if r.error.len == 0 and r.value.len > 4: heard = r.value.multiReplace(("\\n", "\n"), ("\\\"", "'"))
    if heard.len > 0 or since > 90_000:
      if heard.len == 0: say "FAIL a page scrolled off the screen did not answer a script in 90 seconds"
      else:
        say "PASS a page scrolled off the screen loads, and a script run in it answers"
        let own = webDefaultAgent()
        var agent, with, hints = ""
        for l in heard.splitLines:
          let low = l.toLowerAscii
          if low.contains("user-agent:"): agent = l[l.find(':') + 1 .. ^1].strip
          elif low.startsWith("x-requested-with:"): with = l[17 .. ^1].strip
          elif low.startsWith("sec-ch-ua"): hints.add l & "; "
        say "INFO the web view's own name: " & own
        say "INFO its name with the desktop's pages asked for: " & agent & "; " & hints
        if "wv" in own and agent.startsWith("Mozilla/5.0 (X11; Linux x86_64)") and "Version/4.0" notin agent and "Android" notin agent and
           "wv" notin agent: say "PASS a computer's pages asked for with a computer's name"
        else: say "FAIL a computer's pages: the name still says a phone's web view"
        # (what goes beside the name: web views since 2023 or so have the calls)
        let at = own.find("Chrome/")
        let made = if at < 0: 0 else: (try: parseInt(own[at + 7 .. ^1].split('.')[0]) except ValueError: 0)
        # (0.99.62: the package's name goes by the request itself, on every web view: newer ones have a call and do nothing for it)
        if with.len > 0: say "FAIL the app's package is still told to the page: " & with
        else: say "PASS no word of the app's package"
        if made < 120: say "SKIP what goes beside the name: this web view (" & $made & ") is older than the calls for it"
        elif "WebView" in hints or "Android" in hints or "?1" in hints:
          say "FAIL beside the name the app or a web view is still told: " & hints
        else: say "PASS nothing beside the name tells the app's package or a web view"
      webClose("names")
      dialogOpen = true
      enter phBack
    wakeIn(200)
  of phBack:
    label "Back closes the dialog, not the app."
    dialog(dialogOpen, "Back", 300):
      label "Press Back"
    if not dialogOpen and not fileExists(outDir / "dialogshut"):      # (the script presses Back once more only without it)
      try: writeFile(outDir / "dialogshut", "") except IOError: discard
    if acked(phBack) and since > 1500:
      if not dialogOpen: say "PASS Back closed the dialog; the app stays"
      else: say "FAIL Back did not reach the app: the dialog is still open"
      textBefore = textScaleNow()
      enter phText
    wakeIn(200)
  of phText:
    label "The text's size: " & formatFloat(textBefore, ffDecimal, 2)
    if acked(phText) and since > 12_000:
      let now = textScaleNow()
      say "INFO the kit's text at Android's font sizes 1.0 and 1.3: " & formatFloat(textBefore, ffDecimal, 3) &
          ", " & formatFloat(now, ffDecimal, 3)
      if textBefore <= 0 or now <= 0: say "FAIL Android's text size not read"
      elif now <= textBefore: say "FAIL a larger font size did not make the kit's text larger"
      elif now / textBefore > 1.31: say "FAIL the kit's text grew more than the font size asked"
      else: say "PASS a larger font size: the kit's text larger, by " &
                formatFloat((now / textBefore - 1) * 100, ffDecimal, 0) & " %"
      safeBefore = getWindowLayout()
      enter phSideways
    wakeIn(200)
  of phSideways:
    label "Sideways, a cutout at the side."
    if acked(phSideways) and since > 1500:
      let l = getWindowLayout()
      say "INFO the window's safe margins sideways (top, left, bottom, right): " & $l.safeTop & ", " &
          $l.safeLeft & ", " & $l.safeBottom & ", " & $l.safeRight
      if fileExists(outDir / "nocutout"): say "SKIP the cutout: this emulator has none to put on"
      elif l.width <= l.height: say "SKIP the cutout: the emulator did not turn"
      elif max(l.safeLeft, l.safeRight) > 0: say "PASS sideways, the cutout's side kept clear"
      elif androidVersion().sdk < 35:
        # (0.99.37: before Android 15 a window is laid beside a cutout in landscape, not under it --
        # the system keeps it clear, and the window has no margin to keep: Android 11's emulator)
        say "PASS sideways, the window laid beside the cutout by the system (Android " &
            androidVersion().release & ")"
      else: say "FAIL sideways, nothing kept clear of the cutout"
      enter phMouse
    wakeIn(200)
  of phMouse:
    edit typedIn
    spot("mouse", ui.lastRect)
    if acked(phMouse) and since > 1500:
      if curIbeam in cursors: say "PASS a mouse over a text field: the text's pointer asked of Android"
      else: say "FAIL a mouse over a text field: no text pointer asked (" & $cursors & ")"
      enter phFull
    wakeIn(200)
  of phFull:
    label "The whole screen."
    let l = getWindowLayout()
    if fullStep == 0 and acked(phFull):
      safeBefore = l
      fullScreenWindow(true)
      (fullStep, fullAt) = (1, ui.now)
    elif fullStep == 1 and ui.now - fullAt > 3000:
      say "INFO the window's margins, top and bottom, with the bars and without: " & $safeBefore.safeTop & " " &
          $safeBefore.safeBottom & ", " & $l.safeTop & " " & $l.safeBottom & "; " & $safeBefore.height & " and " & $l.height & " high"
      if l.safeTop < safeBefore.safeTop and l.safeBottom <= safeBefore.safeBottom and l.height >= safeBefore.height:
        say "PASS full screen: the system's bars away"
      else: say "FAIL full screen: the system's bars are still there"
      fullScreenWindow(false)
      (fullStep, fullAt) = (2, ui.now)
    elif fullStep == 2 and ui.now - fullAt > 3000:
      if (l.safeTop, l.safeBottom) == (safeBefore.safeTop, safeBefore.safeBottom): say "PASS ... and back"
      else: say "FAIL full screen ended: the bars did not come back (" & $l.safeTop & ", " & $l.safeBottom & ")"
      fineBefore = l.uiScale
      enter phFiner
    wakeIn(200)
  of phFiner:
    label "A finer screen."
    if acked(phFiner) and since > 3000:
      let now = getWindowLayout().uiScale
      if now > fineBefore: say "PASS a finer screen while the app runs: its sizes go with it (" & $fineBefore & " to " & $now & ")"
      else: say "FAIL the screen's density changed, the app's sizes did not (" & $fineBefore & ", " & $now & ")"
      enter phSwipe
    wakeIn(200)
  of phSwipe, phAcross:
    scrollPage("audit"):
      for i in 0 ..< 8: label "Row " & $i
      slider(loud, 0, 100)
      slideAt = ui.lastRect
      for i in 0 ..< 60: label "After " & $i
    if phase == phSwipe:
      if since > 8000 and slideWas.w == 0:
        slideWas = slideAt
        spot("swipe", slideAt)
      if acked(phSwipe) and slideWas.w > 0:
        if loud == 30 and slideAt.y < slideWas.y - dp(20): say "PASS a swipe up from a slider: the page scrolls, its value stays"
        else: say "FAIL a swipe up from a slider: its value " & $loud & ", not 30; the page went " & $(slideWas.y - slideAt.y)
        loud = 30
        spot("across", slideAt)
        enter phAcross
    elif acked(phAcross) and since > 1500:
      if loud > 40: say "PASS ... one across it sets it (" & $loud & ")"
      else: say "FAIL a swipe across a slider did not set it (" & $loud & ")"
      if androidVersion().sdk < 34:
        say "SKIP Back at the first page left to Android: Android 14 and later (this is " & androidVersion().release & ")"
        finish()
      else:
        setBackPreview()
        enter phHome
    wakeIn(200)
  of phHome:
    label "Back leaves to the home screen."
    if ui.key == KeyEsc: backCame = true
    if backPreview() and since > 1500 and not fileExists(outDir / "homeready"):
      try: writeFile(outDir / "homeready", "") except IOError: discard
    if acked(phHome) and since > 3000:
      if fileExists(outDir / "leftapp"): say "PASS Back at the first page: Android showed the home screen, the app in the background as it was"
      else: say "FAIL Back at the first page left to Android (backPreview " & $backPreview() & "): the app was still in front"
      finish()
    wakeIn(200)
  of phDone:
    label "Done."
if phase == phHome:
  # (opened by adb, not from the home screen: Android ends such an app)
  if backCame: say "FAIL Back at the first page came to the app: Android was to have it"
  else: say "PASS Back at the first page: Android's, which closed the app"
  finish()
