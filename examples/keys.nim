## Keys -- an English and Arabic keyboard of the kit's own buttons (retroui/ime), and the page that turns it
## on. On a phone:
##
##   retroapk examples/keys.nim --name:Keys --id:org.retro.keys --ime:en_US,ar
##
## On a computer it runs in a window, writing in a field of its own: `RETRO_IME=1` for the keyboard, without
## it for the page.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables, unicode]
import retroui, retroui/ime

const
  english = ["q w e r t y u i o p", "a s d f g h j k l", "z x c v b n m"]
  arabic = ["ض ص ث ق ف غ ع ه خ ح ج", "ش س ي ب ل ا ت ن م ك ط", "ذ ئ ء ؤ ر ى ة و ز ظ د"]
  signs = ["1 2 3 4 5 6 7 8 9 0", "@ # $ % & - + ( ) /", "* \" ' : ; ! ? _ ="]
  digits = ["1 2 3", "4 5 6", "7 8 9", ". 0 -"]

var
  inArabic, onSigns, capital: bool
  word = ""                          # (the word being typed: Delete held, a space)
  tried = ""
  tall = 0

proc fromSettings() =
  ## (kept by the page, read by the keyboard: two runs of one program, the same files)
  tall = try: parseInt(loadSettings("Keys").getOrDefault("height", "0")) except ValueError: 0
  if isIme(): setImeHeight(tall)

proc typed(s: string) =
  imeCommit(s)
  word = if s == " ": "" else: word & s
  capital = false

proc keys() =
  let f = imeField()
  if imeChanged():
    word = ""
    onSigns = false
  for t in imeTold(): fromSettings()
  let numbers = f.kind in {kbNumber, kbDecimal, kbPhone}
  let upper = not inArabic and not onSigns and not numbers and (capital or (word.len == 0 and imeCapital()))
  let rows = @(if numbers: @digits elif onSigns: @signs elif inArabic: @arabic else: @english)
  let gap = dp(4)
  let area = inset(place(0, remainingH(), fill = true), gap)
  let h = (area.h - gap * rows.len) div (rows.len + 1)
  var y = area.y
  for i, line in rows:
    # (the last row of letters has Shift before it and Delete after)
    let last = i == rows.high
    let ks = line.split(' ')
    let ends = if last: 2 * dp(48) + 2 * gap else: 0
    let w = (area.w - ends - gap * (ks.len - 1)) div ks.len
    var x = area.x
    if last:
      if buttonAt("shift", rect(x, y, dp(48), h), "", nfArrowUp, down = capital): capital = not capital
      x += dp(48) + gap
    for k in ks:
      let s = if upper: k.toUpper else: k
      if buttonAt(k & $i, rect(x, y, w, h), s): typed(s)
      x += w + gap
    if last and buttonAt("delete", rect(area.x + area.w - dp(48), y, dp(48), h), "Del"):
      imeBackspace()
      word.setLen(max(0, word.len - 1))
    y += h + gap
  # the row at the foot: signs, the other language, the space bar, Enter as the field means it
  const enters: array[KeyboardEnter, string] = ["Enter", "Next", "Done", "Search", "Go", "Send"]
  var x = area.x
  let side = dp(64)
  if buttonAt("signs", rect(x, y, side, h), if onSigns: "ABC" else: "123"): onSigns = not onSigns
  x += side + gap
  if buttonAt("lang", rect(x, y, side, h), if inArabic: "EN" else: "\u0639"):
    inArabic = not inArabic
    word = ""
  x += side + gap
  let space = area.x + area.w - x - side - gap
  if buttonAt("space", rect(x, y, space, h), if inArabic: "\u0627\u0644\u0639\u0631\u0628\u064A\u0629" else: "English"): typed(" ")
  if buttonAt("enter", rect(x + space + gap, y, side, h), enters[f.enter]):
    imeEnter()
    word = ""

proc settings() =
  case imeState()
  of isOff:
    label "1. Turn Keys on in the phone's list of keyboards."
    if button("Open the list", isDefault = true): openImeSettings()
  of isOn:
    label "2. Choose Keys as the keyboard in use."
    if button("Choose", isDefault = true): chooseIme()
  of isChosen: label "Keys is your keyboard."
  label "Its height (0: a third of the screen):"
  if slider(tall, 0, 400):
    saveSettings("Keys", {"height": $tall}.toOrderedTable)
    tellIme("settings")
  label "Try it:"
  editArea tried, 4

fromSettings()

app "Keys", 420, 280:
  if isIme():
    if imeTried.len > 0: label imeTried & "|"          # (on a computer: the field of its own)
    keys()
  else: settings()
