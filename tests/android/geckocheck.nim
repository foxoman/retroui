## GeckoView pages (packages/retro_geckoview, 0.99.52) checked in Android's emulator: a page of
## tests/android/geckosite, served by the script, pressed and typed in as a person would -- with adb, where
## the page says its controls are --, and what comes of it looked at here:
##
##   text        a text box pressed: the keyboard comes to the page, what is typed is in it
##   list, date  what the page asks is there and stays there (it was once taken away as it came), the
##               answer reaches the page
##   confirm, prompt, a window that knows what opened it, a file downloaded twice, a scroll; a bar of the
##   app's over the page's foot, down as one reads on and back
##   a page that does not open says why; Back; its video alone; its history kept and brought back;
##   a request of the block list kept out
##
## Then once more (the file again.txt there), the engine begun with the app's process: the page comes.
##
## Its lines -- PASS, FAIL -- go to results.txt in its data folder; phase.txt says what it waits for,
## `N tap X Y`, `N text WORDS`, `N swipe`, and the script does it once.
##
##   sh packages/retro_geckoview/src/android/build-dex.sh
##   retroapk tests/android/geckocheck.nim --debuggable --cleartext --permission:INTERNET --abi:x86_64 \
##     --maven-repo:https://maven.mozilla.org/maven2 --maven:org.mozilla.geckoview:geckoview-x86_64:VERSION \
##     --min-sdk:26 --nim:--path:packages/retro_geckoview/src --id:org.retro.geckocheck -o:build/geckocheck.apk
##   sh tests/android/gecko.sh build/geckocheck.apk live/gecko
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables, sequtils]
import retroui, retro_geckoview

const site = "http://127.0.0.1:8099/"

let patience = parseInt(getEnv("GECKO_PATIENCE", "240000"))   # (a step's time, ms: an emulator with no KVM is slow)

var
  outDir = dataDir("geckocheck")
  lines: seq[string]
  at: Table[string, (int, int)]       ## (where the page's controls are)
  said: seq[string]                   ## what the page has posted since the step began
  page: Rect
  step, asks = 0
  begun, stood, tried = 0
  windowKey, windowUrl = ""
  files: seq[string]
  keptOut = 0
  alone = (w: 0, h: 0)
  state = ""
  address = site & "index.html"
  barOn = false                       ## (a bar over the page's foot)
  down = 0
createDir(outDir)
let again = fileExists(outDir / "again.txt")
useWebEngine("gecko")
geckoBlockList(["keptout.invalid"])
webInject([WebInjection(site: "127.0.0.1", js: "retro.post('injected')")])

proc say(line: string) =
  echo "GECKO ", line
  lines.add line
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: discard

proc ask(what: string) =
  ## (the script does it, once)
  inc asks
  try: writeFile(outDir / "phase.txt", $asks & " " & what & "\n")
  except IOError: discard

proc tap(id: string) =
  let p = at.getOrDefault(id, (0, 0))
  ask "tap " & $(page.x + p[0]) & " " & $(page.y + p[1])

proc swipe(back = false) =
  ## A finger up the page (down it: `back`), beside the window's card, whatever the screen's size. (0.99.54: at fixed places
  ## before -- on Android 15's small emulator that was the card's page, not this one.)
  let x = page.x + page.w div 8
  let (low, high) = (page.y + page.h * 11 div 20, page.y + page.h * 3 div 20)
  tried = ui.now
  ask "swipe " & $x & " " & $(if back: high else: low) & " " & $(if back: low else: high)

proc heard(what: string): bool = said.anyIt(it == what)

proc stays(kind: GeckoPromptKind; ids: openArray[string] = []; value = ""): bool =
  ## (a prompt of `kind` up for two seconds, then answered)
  let ps = geckoPrompts()
  if ps.len == 0 or ps[0].kind != kind:
    if stood > 0 and not heard("answered"): stood = 0
    return heard("answered")
  if stood == 0: stood = ui.now
  if ui.now - stood > 2000:
    var pick = @ids
    if kind == gpChoice:
      for c in ps[0].choices:
        if c.label == value: pick = @[c.id]
    geckoAnswer(ps[0].id, value = value, ids = pick)
    said.add "answered"
  heard("answered")

type Step = tuple[name: string; start: proc (); done: proc (): bool]
let steps: seq[Step] = @[
  ("the page is there and says where its controls are", proc () = discard,
   proc (): bool = at.len == 7 and webEvents("p").progress == 100),
  ("a request of the block list kept out, the app's own script run in the page", proc () = webReload("p"),
   proc (): bool =
     # (the extension that counts begins with the engine, a while after the first page on a slow emulator)
     if ui.now - tried > 25_000:
       tried = ui.now
       said.setLen(0)
       webReload("p")
     # (0.99.58: and loaded whole, its controls told again: a box pressed while the page is still coming is pressed
     # for nothing, and what is typed goes nowhere)
     keptOut > 0 and heard("injected") and said.anyIt(it.startsWith("at file "))),
  ("its text box pressed: the keyboard is the page's, what is typed is in it", proc () = tap("text"),
   proc (): bool =
     if underHasKeys().len > 0 and ui.now - max(begun, tried) > 4000 and said.countIt(it == "asked") < 5:
       tried = ui.now + 10_000
       if said.countIt(it == "asked") == 2 and "pressed again" notin said:
         # (0.99.58: as a person would; what the page says has the keys goes in the failure's line)
         said.add "pressed again"
         discard webRun("p", "retro.post('keys: ' + (document.activeElement ? document.activeElement.id || document.activeElement.tagName : 'none') + ' ' + document.hasFocus())")
         say "INFO typed twice and nothing came: the box pressed again"
         tap "text"
       else:
         said.add "asked"
         ask "text hello"
     said.anyIt(it.startsWith("typed ") and "hello" in it)),
  ("the keyboard put away", proc () = ask("key 4"), proc (): bool = ui.now - begun > 2500),
  ("a list pressed: asked, still asked two seconds later, the answer in the page", proc () = tap("list"),
   proc (): bool = stays(gpChoice, value = "Two") and heard("chose Two")),
  ("a date's own picture pressed: the same", proc () = tap("date"),
   proc (): bool = stays(gpDate, value = "2026-12-31") and heard("date 2026-12-31")),
  ("confirm()", proc () = tap("ask"), proc (): bool = stays(gpConfirm) and heard("confirm true")),
  ("prompt()", proc () = tap("name"), proc (): bool = stays(gpText, value = "Ada") and heard("prompt Ada")),
  ("a window the page opens knows the page that opened it", proc () = tap("win"),
   proc (): bool = windowKey.len > 0 and heard("message from two")),
  ("the same file downloaded twice: two files", proc () = tap("file"),
   proc (): bool =
     if files.len == 1 and not heard("again"):
       said.add "again"
       tap "file"
     files.len == 2 and files[0] != files[1] and files.allIt(fileExists(it))),
  ("a finger scrolls it", proc () = swipe(),
   proc (): bool =
     if ui.now - max(begun, tried) > 8000: swipe()
     said.anyIt(it.startsWith("scroll ") and it != "scroll 0")),
  ("a bar over its foot goes down as one reads on", proc () = (barOn = true; swipe()),
   proc (): bool =
     if ui.now - max(begun, tried) > 8000: swipe()
     down == dp(56)),
  ("... and comes back as the page is drawn back", proc () = swipe(back = true), proc (): bool = down == 0),
  ("its video alone in it", proc () = (discard webRun("p", "v.play()"); webVideoAlone("p", true)), proc (): bool = alone.w > 0),
  ("and the page again", proc () = webVideoAlone("p", false), proc (): bool = alone.w == 0),
  ("its history and place, for the app to keep", proc () = discard,
   proc (): bool =
     state = geckoState("p")
     state.len > 20),
  ("an address that answers nothing: why it did not open", proc () = address = "http://127.0.0.1:8098/none",
   proc (): bool = geckoPage("p").error == "refused"),
  ("Back: the page before", proc () = discard,
   proc (): bool =
     # (the error's own page is in the history a moment after it is told)
     if not heard("went") and webGoBack("p"): said.add "went"
     webEvents("p").title == "Page" and geckoPage("p").error == ""),
  ("put to sleep, and woken where it was", proc () = webSuspend("p"), proc (): bool = heard("at win") or at.len == 7 and ui.now - begun > 4000)]

app "Geckocheck", 900, 600:
  label "Step " & $step
  let ev {.cursor.} = webView(address, max(dp(200), ui.h - dp(170)), key = "p", under = true, engine = weSystem)
  page = ui.lastRect
  down = geckoFootBar("p", if barOn: dp(56) else: 0)
  if barOn and down < dp(56):
    fill(rect(page.x, page.y + page.h - dp(56) + down, page.w, dp(56) - down), accentColor())
  for m in ev.messages:
    let w = m.splitWhitespace
    if w.len == 4 and w[0] == "at": at[w[1]] = (parseInt(w[2]), parseInt(w[3]))
    said.add m
  keptOut += ev.kept
  if ev.windows.len > 0:
    (windowKey, windowUrl) = (ev.windowKeys[0], ev.windows[0])
    say "INFO a window: " & windowKey & " " & windowUrl
  alone = ev.alone
  for f in ev.downloads:
    if f.done and f.file notin files: files.add f.file
  if windowKey.len > 0:
    # (a card on the page: the later one lies over it)
    pushFrame(rect(page.x + page.w - dp(260), page.y + page.h - dp(130), dp(240), 0))
    discard webView(windowUrl, dp(110), key = windowKey, under = true, engine = weSystem)
    discard popFrame()
  geckoOwnPrompts = true                      # (looked at and answered here, not in the kit's dialogs)
  if again:
    if at.len == 7 and step == 0:
      step = steps.len
      say "INFO Confirm at " & $(page.x + at["ask"][0]) & " " & $(page.y + at["ask"][1])
      say "PASS the engine begun with the app's process: the page is there"
      say "DONE 1 of 1"
  elif step < steps.len:
    if begun == 0:
      begun = ui.now
      stood = 0
      said.setLen(0)
      steps[step].start()
    if steps[step].done():
      say "PASS " & steps[step].name
      inc step
      begun = 0
    elif ui.now - begun > patience:
      say "FAIL " & steps[step].name & " (heard: " & said.join("; ") & "; asked: " &
          geckoPrompts().mapIt($it.kind).join(", ") & "; error: " & geckoPage("p").error & ")"
      inc step
      begun = 0
    if step == steps.len: say "DONE " & $lines.countIt(it.startsWith("PASS")) & " of " & $steps.len
    wakeIn(100)
