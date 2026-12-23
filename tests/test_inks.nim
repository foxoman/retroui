## 0.99.46: the kit's controls in every look, light and dark -- alone, on the look's bar, in a card,
## in a pane, in a chosen row of a list, in a feed's row chosen and read, on a card in a color of the
## app's own --: their words must read on the face under them, 3 to 1 at least (WCAG's, large text and
## icons'), measured from the frame itself: each line of words drawn, and the same frame without them.
## A button's glyph white on its white face in Gloss's bar (Jamra), a gray band, a label gone on a
## chosen row fail here before a release.
##
##   nim c -r -d:retroInkCheck tests/test_inks.nim               (all of them)
##   INKS_ONLY=gloss INKS_CONTROL=searchBox build/test_inks    (one look, one control)
##   INKS_ALL=1                                                  (every fault listed, not the first 40)
##   INKS_TOUCH=1                                                (as a finger's screen draws them)
##   INKS_TOUCH=auto                                             (a finger, a desktop's sizes)
##   INKS_LANG=ar                                                (in Arabic, from right to left)
##   INKS_TEXT=150                                               (the person's text half as large again)
##
## A control new in the kit is added to `controls` below. The guide's examples are looked at whole,
## every look and scheme, by `tools/shots.nim`: SHOTS_INKS (their words, as here), SHOTS_AUDIT (a
## scheme that did not reach a control).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables]
import retroui
import retroui/[mobile, business, morecontrols, extras, parts, records, desktop, nerdicons, pixelicons]
import retroui/gfx
import retroui/[lang_ar, threadrow]
import harness, inkfaults

when not defined(retroInkCheck):
  {.error: "test_inks measures with -d:retroInkCheck (tests/runall.sh gives it)".}

fakeDriver()
startApp("looks", W, H)
smoothScrolling = false

type Control = tuple[name: string; draw: proc ()]

var
  on = true
  sel = 1
  num = 3
  vol = 60
  words = "Al Noor Trading"
  none = ""
  tags = @["invoice", "paid"]
  tagText = ""
  picks = @[0, 1]
  unpicked: seq[int]
  node = "Computer/Documents"
  day = Date(year: 2026, month: 12, day: 22)
  hh = 9
  mm = 30
  stars = 3
  page = 1
  code = "4711"
  keys = "Ctrl+S"
  phone = "+96891234567"
  opened = true
  lo = 20
  hi = 70
  well = color(30, 120, 200)
  tri = csMixed
  price = 12.5

const three = ["Day", "Week", "Month"]

let controls: seq[Control] = @[
  ("button", proc () = discard button("Save")),
  ("button, default", proc () = discard button("Save", isDefault = true)),
  ("button, accent", proc () = discard button("Save", accent = true)),
  ("button, default in the accent", proc () = discard button("Save", isDefault = true, accent = true)),
  ("button with a glyph", proc () = discard button("Print", nfPrint)),
  ("button with a glyph, default in the accent", proc () = discard button("Print", nfPrint, isDefault = true, accent = true)),
  ("composer", proc () = discard composer(words, "Message")),
  ("roundButton", proc () = discard roundButton(rkInfo)),
  ("tree", proc () =
    tree(node, 3):
      branch("Computer", opened):
        leaf("Documents")),
  ("toolButton, a glyph", proc () = discard toolButton(nfBookmark, "Save")),
  ("toolButton, words", proc () = discard toolButton("All saved", "Saved")),
  ("toolButton, on", proc () = discard toolButton(nfBookmark, "Save it", down = true)),
  ("toolButton, checked", proc () = discard toolButton(nfStar, "Star", checked = true)),
  ("toolButton, a picture", proc () = discard toolButton(pxPrint, "Print")),
  ("glassButton", proc () = discard glassButton("Cancel")),
  ("glassButton, prominent", proc () = discard glassButton("Done", prominent = true)),
  ("menuButton", proc () = discard menuButton("Sort", three)),
  ("splitButton", proc () = discard splitButton("Send", three)),
  ("buttonGroup", proc () = discard buttonGroup(three)),
  ("bigButton", proc () = discard bigButton("Start", btGreen)),
  ("bigButton, gray", proc () = discard bigButton("Lap")),
  ("label", proc () = label("A headline in two lines")),
  ("label, bold", proc () = label("Orders today", bold = true)),
  ("label, gray", proc () = label("120 points", color = secondaryText())),
  ("paragraph", proc () = paragraph("Words that wrap when there is no room for them on a line of their own")),
  ("heading", proc () = heading("Orders")),
  ("icon", proc () = discard icon(nfHome)),
  ("iconLabel", proc () = iconLabel(nfHome, "Home")),
  ("link", proc () = discard link("The source")),
  ("checkbox", proc () = discard checkbox("Paid", on)),
  ("checkbox, three states", proc () = discard checkbox("Some", tri)),
  ("radio", proc () = discard radio("Metric", sel, 1)),
  ("toggle", proc () = discard toggle("Wi-Fi", on)),
  ("segmented", proc () = discard segmented(three, sel)),
  ("combo", proc () = discard combo(three, sel)),
  ("comboEdit", proc () = discard comboEdit(words, three)),
  ("edit", proc () = discard edit(words)),
  ("edit, its hint", proc () = discard edit(none, hint = "Guest")),
  ("searchBox", proc () = discard searchBox(none)),
  ("searchBox, words", proc () = discard searchBox(words)),
  ("inputGroup", proc () = discard inputGroup(words, lead = "https://", trail = ".net", action = "Go")),
  ("otpEdit", proc () = discard otpEdit(code)),
  ("tagInput", proc () = discard tagInput(tags, tagText)),
  ("maskedEdit", proc () = discard maskedEdit(phone, "+000 00000000")),
  ("hotkeyEdit", proc () = discard hotkeyEdit(keys)),
  ("spin", proc () = discard spin(num, 1, 30)),
  ("quantity", proc () = discard quantity(num, 1, 30)),
  ("datePicker", proc () = discard datePicker(day)),
  ("timePicker", proc () = discard timePicker(hh, mm)),
  ("slider", proc () = discard slider(vol, 0, 100)),
  ("rangeSlider", proc () = discard rangeSlider(lo, hi, 0, 100)),
  ("progress", proc () = progress(0.6)),
  ("multiSelect", proc () = discard multiSelect(["Breakfast", "Pool", "Spa"], picks)),
  ("multiSelect, none", proc () = discard multiSelect(["Breakfast", "Pool", "Spa"], unpicked)),
  ("chips", proc () = discard chips(["nim", "retro"], [true, false], closable = true)),
  ("rating", proc () = discard rating(stars)),
  ("pager", proc () = discard pager(page, 9)),
  ("breadcrumb", proc () = discard breadcrumb(["Users", "Foxoman", "Documents"])),
  ("stepper", proc () = discard stepper(["Cart", "Address", "Payment"], 1)),
  ("badge", proc () = badge("3")),
  ("pill", proc () = pill("Draft")),
  ("pill, good", proc () = pill("Paid", goodColor(), nfCheck)),
  ("statusDot", proc () = statusDot("Online")),
  ("statusPill", proc () = statusPill("Released")),
  ("led", proc () = led(true, "Ready")),
  ("avatar", proc () = discard avatar("Maryam Al Balushi")),
  ("workingDots", proc () = workingDots()),
  ("colorWell", proc () = discard colorWell(well, "well")),
  ("knob", proc () = discard knob(vol, 0, 100, label = "Volume")),
  ("expander", proc () =
    expander("More", opened):
      label "Inside"),
  ("listbox", proc () = discard listbox(three, sel, rows = 3)),
  ("navMenu", proc () = discard navMenu(["Docs", "Components"])),
  # (0.99.47)
  ("threadRow", proc () =
    discard threadRow("thread", 1, 0'u32, replies = 2):
      label("Ada", bold = true)
      label("Booked for Friday")),
  ("banner", proc () = discard banner("You are offline", bkWarning, ["Retry"])),
  ("numberEdit", proc () = discard numberEdit(price)),
  ("autocomplete", proc () = discard autocomplete(words, three)),
  ("statCard", proc () = statCard(nfHome, "Orders", "1,204", "+12 %")),
  ("noticeCard", proc () = noticeCard(nfDownload, "Update ready", "Version 2.0")),
  ("tableRow", proc () = discard tableRow("Account", "Sultan", taChevron)),
  ("inputField", proc () = discard inputField("E-mail", words, error = "Not an address")),
]

type Place = enum
  plAlone = "alone", plBar = "on the bar", plCard = "in a card", plPane = "in a pane",
  plRow = "in a chosen row", plFeed = "in a chosen feed row", plRead = "in a feed row read",
  plOwn = "on a face of the app's own"

var pos = 420

proc drawIn(p: Place; c: Control) =
  case p
  of plAlone: c.draw()
  of plBar:
    appBar: c.draw()
  of plCard:
    card("Card"): c.draw()
  of plPane:
    split(pos, 300):
      c.draw()
    do:
      label "Beside"
  of plRow:
    tableGroup(""):
      discard tableItem("row", true): c.draw()
  of plFeed:
    discard feedRow("row", selected = true): c.draw()
  of plRead:
    discard feedRow("row", read = true): c.draw()
  of plOwn:
    # (a card in a color of the app's: dark in a light scheme, light in a dark one)
    let own = if lumaOfColor(ui.theme.window) > 128: color(24, 60, 92) else: color(250, 226, 160)
    let r = canvas(0, H - 20)
    fill(r, own)
    windowBox(r):
      withInk(inkOver(own), own): c.draw()

type Scheme = tuple[name: string; look: UiLook; theme: Theme]

let schemes: seq[Scheme] = @[
  ("classic", lookClassic, Classic), ("classic dark", lookClassic, Dark),
  ("glass", lookGlass, GlassLight), ("glass dark", lookGlass, GlassDark),
  ("gloss", lookGloss, GlossLight), ("gloss dark", lookGloss, GlossDark), ("gloss onyx", lookGloss, GlossOnyx),
  ("harmony", lookHarmony, HarmonyLight), ("harmony dark", lookHarmony, HarmonyDark),
  ("web", lookWeb, lookSchemes(lookWeb).light), ("web dark", lookWeb, lookSchemes(lookWeb).dark),
  ("lumen", lookLumen, LumenLight), ("lumen dark", lookLumen, LumenDark)]

let onlyLook = getEnv("INKS_ONLY")
let onlyControl = getEnv("INKS_CONTROL")
# (0.99.47: `auto`, a touch screen with a desktop's sizes, as a laptop's -- RETRO_TOUCH=1 with
# RETRO_CONTROLS=auto)
let touch = getEnv("INKS_TOUCH")
if touch == "1": setTouchScreen()
elif touch == "auto":
  setTouchScreen()
  setControlSizes(csAuto)

# (0.99.47: the same frames in Arabic, from right to left -- the controls' own words too --, and with
# the text a person asked larger: what fits in English at 100 % is not cut there)
if getEnv("INKS_LANG") == "ar":
  setUiLanguage("ar", @toolkitArabic, @{"Al Noor Trading": "\u0627\u0644\u0646\u0648\u0631 \u0644\u0644\u062A\u062C\u0627\u0631\u0629",
    "Day": "\u064A\u0648\u0645", "Week": "\u0623\u0633\u0628\u0648\u0639", "Month": "\u0634\u0647\u0631", "Paid": "\u0645\u062F\u0641\u0648\u0639",
    "Docs": "\u0627\u0644\u0645\u0633\u062A\u0646\u062F\u0627\u062A", "Send": "\u0625\u0631\u0633\u0627\u0644", "Sort": "\u062A\u0631\u062A\u064A\u0628",
    "Released": "\u0635\u062F\u0631", "Start": "\u0627\u0628\u062F\u0623"})
let bigger = getEnv("INKS_TEXT")
if bigger.len > 0: setTextScale(parseInt(bigger))

# (0.99.47, Jamra: the look's own accent, and each control alone, on the bar and in a chosen row in an
# app's own too -- an amber one, a dark one: Gloss's parts in three tones of one accent showed only so)
const accents = [("", Color()), (" amber", color(200, 81, 25)), (" navy", color(20, 34, 82))]

var frames, linesRead, bad, wordsRead, narrow = 0
var told: CountTable[string]
for own in schemes:
 for (tint, accent) in accents:
  if onlyLook.len > 0 and own.name != onlyLook: continue
  if tint.len > 0 and own.look == lookClassic: continue
  var s = own
  s.name.add tint
  uiLook = s.look
  ui.theme = s.theme
  if tint.len > 0:
    let dark = lumaOfColor(s.theme.window) < 128
    let a = if dark and lumaOfColor(accent) < 60: mixColor(accent, color(255, 255, 255), 0.45) else: accent
    ui.theme.accent = a
    ui.theme.select = a
    ui.theme.selectText = contrastInk(a, color(255, 255, 255), color(0, 0, 0))
    ui.theme.accentText = ui.theme.selectText
  if s.look == lookLumen:
    if tint.len > 0: useLumenAccent(accent) else: lumenSchemes = (LumenLight, LumenDark)
    ui.theme = if s.name.startsWith("lumen dark"): lumenSchemes.dark else: lumenSchemes.light
  for p in Place:
    if tint.len > 0 and p notin {plAlone, plBar, plFeed}: continue
    for c in controls:
      if onlyControl.len > 0 and onlyControl notin c.name: continue
      if p == plBar and c.name == "inputField": continue     # (three lines of a form: not a bar's)
      ui.focus = 0
      let (pp, cc) = (p, c)
      view = proc () = drawIn(pp, cc)
      run(2)
      inc frames
      let (n, faults) = inkFaults(pixels, W, H, proc () = (invalidate(); run(1)),
                                  onGlossBar = s.look == lookGloss and p == plBar)
      linesRead += n
      let (rn, tight) = roomFaults(proc () = (invalidate(); run(1)))
      wordsRead += rn
      for f in tight:
        inc narrow
        told.inc(c.name & " " & $p & ": room")
        if narrow <= 40 or getEnv("INKS_ALL") == "1":
          echo "ROOM   ", s.name, ", ", c.name, ", ", p, ": \"", f.s, "\" ", f.left, " from its face's start, ", f.right,
               " from its end (", f.r, " in ", f.face, ")"
      for f in faults:
        inc bad
        told.inc(c.name & " " & $p)
        if bad <= 40 or getEnv("INKS_ALL") == "1":
          echo "FAULT  ", s.name, ", ", c.name, ", ", p, ": \"", f.s, "\" ", formatFloat(f.ratio, ffDecimal, 1),
               " to 1 (", f.ink, " on ", f.face, ")"

echo "test_inks: ", frames, " frames, ", linesRead, " lines of words read, ", bad, " that do not read; ",
     wordsRead, " on a rounded face, ", narrow, " too near its edge"
if bad + narrow > 0:
  told.sort()
  for k, n in told: echo "  ", n, "  ", k
  quit 1
