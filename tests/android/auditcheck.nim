## The Android audit's "not tried here" tried in the emulator (0.99.34, docs/android-audit.md), and the
## WebView's keys and its telling the app: each a phase the script (tests/android/auditcheck.sh)
## answers with adb, as a person would --
##
##   webview    a page's field tapped and typed into: the letters reach the page (it posts them),
##              and Android's WebView told the app the page changed (`systemRelays.webChanged`)
##   back       Back pressed over a dialog: the dialog closes, the app stays (Android 16: Back
##              through its listener, not a key)
##   text       Android's font size set larger: the kit's text grows -- less than the setting from
##              Android 14 on, as Android's own does
##   sideways   a camera's cutout put on the emulator and the phone turned: the window's safe margins
##              keep the cutout's side clear
##   mouse      a mouse's click in a text field: it comes as a mouse's, and the text's pointer is asked
##              of Android
##
## Its lines -- PASS, FAIL, SKIP, INFO -- go to results.txt in its data folder; phase.txt says what it
## shows now, and it waits for ack-PHASE there before going on.
##
##   retroapk tests/android/auditcheck.nim --debuggable --abi:x86_64 -o:build/auditcheck.apk
##   sh tests/android/auditcheck.sh build/auditcheck.apk live/audit
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils]
import retroui
import retroui/[htmlview, native]
import retroui/uirelays/[services, screen]

type Phase = enum phWebview = "webview", phBack = "back", phText = "text", phSideways = "sideways",
                  phMouse = "mouse", phDone = "done"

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

let setCursorWas = windowRelays.setCursor
windowRelays.setCursor = proc (c: CursorKind) =
  cursors.add c
  if setCursorWas != nil: setCursorWas(c)

enter phWebview
app "Auditcheck", 400, 600:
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
      if posted == "abc" or since > 20_000:
        if posted == "abc": say "PASS the WebView: a field tapped and typed into, the letters in the page"
        else: say "FAIL the WebView: the letters typed did not reach the page (" & posted.escape &
                  "; the keys with " & (if underHasKeys().len > 0: underHasKeys() else: "the app") &
                  "; the page saw: " & (if pageSaw.len > 0: pageSaw.join(" | ") else: "nothing") & ")"
        let told = if systemRelays.webChanged != nil: systemRelays.webChanged() else: -1
        if told < 0: say "FAIL the WebView: the glue does not tell the app when a page changes"
        elif told > toldBefore: say "PASS the WebView told the app the page changed (" & $(told - toldBefore) & " times)"
        else: say "FAIL the WebView never told the app the page changed"
        dialogOpen = true
        enter phBack
    wakeIn(200)
  of phBack:
    label "Back closes the dialog, not the app."
    dialog(dialogOpen, "Back", 300):
      label "Press Back"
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
      finish()
    wakeIn(200)
  of phDone:
    label "Done."
