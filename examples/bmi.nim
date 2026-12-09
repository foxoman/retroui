## BMI Studio -- a body mass index calculator made with Retro Nim UI, and the
## example of a window with a look of its own made of the kit's styling, with
## nothing drawn by hand:
##
## - the Glass look, light or dark as the system is (`uiLook = lookGlass`,
##   `systemColors`); View > Dark and View > Colours change it;
## - cards of the glass material (`materialCard`): the result's glows from its
##   foot in the colour of the class the number is in -- blue, green, amber,
##   red -- and its chosen parts take that colour too;
## - words on the material: `materialLabel` ("HEIGHT"), `materialValue`
##   (large light numerals);
## - the units a segmented choice (`segmented`), the numbers in large digits
##   (`spin(style = ...)`), a dial in bands (`gauge`) and the classes in a bar
##   (`rangeBar`) -- the kit draws both for the Glass look --, the class as a
##   tag (`pill`);
## - Calculate BMI a capsule of the app's own colours (`styled(buttonStyle,
##   ControlStyle(...))`): its keys, focus and screen reader stay the kit's;
## - a large title (`largeTitle`); where fingers are, a phone's bar
##   (`navBar`) in place of the menus;
## - two cards side by side on a desktop or a tablet, one column on a phone
##   (`isCompact`).
##
## docs/customizing.md goes through each.
##
##   nimble bmi                                  (or: nim c -r -d:release examples/bmi.nim)
##   RETRO_APP=bmi nimble appapk                 (build/BMIStudio.apk)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, strutils]
import retroui
import retroui/[charts, modern]
import retroui/uirelays/input       # putClipboardText

const
  AppIcon = staticRead("assets/bmi-icon.png")
  BmiVersion* = "2.0.0"

# ---- the classes (WHO, adults) --------------------------------------------------------------------

const
  GaugeLo = 16.0
  GaugeHi = 40.0
  Classes* = [
    # (their colours: the scheme's blue, green, amber and red by turn; the
    # healthy band wide on the dial, the obese one -- 16 points of BMI,
    # mostly far off -- narrow)
    Band(upTo: 18.5, label: "Underweight", range: "< 18.5", sweep: 40),
    Band(upTo: 25.0, label: "Healthy", range: "18.5 – 24.9", sweep: 70),
    Band(upTo: 30.0, label: "Overweight", range: "25.0 – 29.9", sweep: 40),
    Band(upTo: GaugeHi, label: "Obese", range: "≥ 30.0", sweep: 30)]
  Status = ["Underweight", "Healthy range", "Overweight", "Obese"]

proc fmt1(x: float): string = formatFloat(x, ffDecimal, 1)

# ---- the app's state ------------------------------------------------------------------------------

var
  units* = 0                 # 0 metric, 1 imperial
  shownUnits = 0             # the units the numbers are in now
  heightCm* = 175
  weightKg* = 75
  heightIn* = 69
  weightLb* = 165
  bmi* = NaN                 # the last result (NaN: none)
  dirty = false              # the numbers changed since it was worked out
  showAbout = false

proc computeBmi*(): float =
  let v =
    if units == 0: float(weightKg) / pow(float(heightCm) / 100, 2)
    else: 703.0 * float(weightLb) / pow(float(heightIn), 2)
  round(v * 10) / 10          # as shown: the class follows the number on screen

proc calculate*() =
  bmi = computeBmi()
  dirty = false

proc resetAll*() =
  units = 0
  shownUnits = 0
  heightCm = 175
  weightKg = 75
  heightIn = 69
  weightLb = 165
  bmi = NaN
  dirty = false

proc convertUnits() =
  ## The numbers follow the unit system when it changes.
  if units == shownUnits: return
  if units == 1:
    heightIn = int(round(float(heightCm) / 2.54))
    weightLb = int(round(float(weightKg) * 2.20462))
  else:
    heightCm = int(round(float(heightIn) * 2.54))
    weightKg = int(round(float(weightLb) / 2.20462))
  shownUnits = units
  dirty = true

proc resultText*(): string =
  if bmi.isNaN: return "Enter your height and weight, then press Calculate BMI."
  result = "Your BMI is " & fmt1(bmi) & ", which is " &
    (case bandOf(Classes, bmi)
     of 0: "below the healthy weight range for adults."
     of 1: "within the healthy weight range for adults."
     of 2: "above the healthy weight range (overweight) for adults."
     else: "in the obese range for adults.")
  if dirty: result.add " The numbers changed: press Calculate BMI again."

var said: tuple[bmi: float; dirty: bool; at: int; text, pill: string] = (NaN, false, -2, "", "")
  ## (the sentence and the class's pill as shown: made again only when the result changes -- a
  ## frame at rest makes no string)

proc saying() =
  let at = bandOf(Classes, bmi)
  if said.at == -2 or said.bmi != bmi and not (said.bmi.isNaN and bmi.isNaN) or said.dirty != dirty or
     said.at != at:
    said.bmi = bmi
    said.dirty = dirty
    said.at = at
    said.text = resultText()
    said.pill = if at >= 0: Status[at] & ": " & Classes[at].range else: ""

proc copyResult() =
  if not bmi.isNaN:
    putClipboardText("BMI " & fmt1(bmi) & " (" & Status[bandOf(Classes, bmi)] & ")")

# ---- the styling ----------------------------------------------------------------------------------

proc classColor*(): Color =
  ## The colour of the class the result is in -- the scheme's state colours, so a dark
  ## scheme has its own --, none before there is a result (the scheme's highlight then).
  case bandOf(Classes, bmi)
  of 0: infoColor()
  of 1: goodColor()
  of 2: warnColor()
  of 3: badColor()
  else: Color()

proc calcStyle*(): ControlStyle =
  ## Calculate BMI: a capsule in the result's colour (the accent before there is one), lit from
  ## its top, a soft shadow under it, its label large and bold.
  let c = if classColor().a != 0: classColor() else: accentColor()
  let ink = contrastInk(c, color(20, 22, 26), color(255, 255, 255))
  ControlStyle(face: paint(mixColor(c, color(255, 255, 255), 0.14), c),
               selected: paint(mixColor(c, color(255, 255, 255), 0.14), c),
               ink: ink, selectedInk: ink, radius: 999, shadow: 4,
               text: style(bold = true, size = 1.2))

# ---- the cards ------------------------------------------------------------------------------------

proc measurements(h: int) =
  ## Your measurements: the units, height and weight in large digits, the two buttons at the
  ## card's foot.
  let pad = dp(24)
  beginMaterialCard(classColor(), h = h, pad = pad)
  let top = layoutY()
  materialLabel("Your measurements")
  space(dp(12))
  segmented(["&Metric (cm, kg)", "&Imperial (in, lb)"], units, w = layoutWidth())
  convertUnits()
  space(dp(16))
  let big = style(light = true, size = 2.0)
  let muted = materialMuted()
  for (name, metric) in [("&Height", true), ("&Weight", false)]:
    row([64, 150, -1]):
      label(name, color = muted)
      if metric:
        if units == 0:
          if spin(heightCm, 50, 250, w = dp(150), style = big): dirty = true
        else:
          if spin(heightIn, 20, 100, w = dp(150), style = big): dirty = true
      else:
        if units == 0:
          if spin(weightKg, 10, 300, w = dp(150), style = big): dirty = true
        else:
          if spin(weightLb, 22, 660, w = dp(150), style = big): dirty = true
      label(if metric: (if units == 0: "cm" else: "in") else: (if units == 0: "kg" else: "lb"),
            color = muted)
    space(dp(6))
  # (the buttons at the foot of a card as tall as the one beside it)
  space(max(dp(14), top + h - 2 * pad - dp(46) - layoutY()))
  row:
    styled(buttonStyle, calcStyle()):
      if button("&Calculate BMI", isDefault = true, w = dp(190), h = dp(46)): calculate()
    if button("&Reset", w = dp(100), h = dp(46)): resetAll()
  endMaterialCard()

proc bmiCard(h: int) =
  ## Your BMI: the dial -- its number, its class --, Copy beside its title.
  beginMaterialCard(classColor(), h = h, pad = dp(24))
  row:
    materialLabel("Your BMI")
    spring()
    if not bmi.isNaN:
      if button("C&opy", glyphPic(nfCopy), look = blIconOnly, w = dp(34), h = dp(30)): copyResult()
  gauge("BMI", bmi, GaugeLo, GaugeHi, Classes, height = dp(250))
  endMaterialCard()

proc classification() =
  ## The classes, the sentence, the formula.
  beginMaterialCard(classColor(), pad = dp(24))
  row:
    materialLabel("BMI classification (adults)")
    spring()
    saying()
    let at = said.at
    if at < 0: pill("No result yet", materialMuted())
    else: pill(said.pill, classColor(), if at == 1: nfCheck else: "")
  space(dp(8))
  rangeBar(Classes, bmi, GaugeLo)
  space(dp(10))
  paragraph(said.text)
  space(dp(4))
  paragraph(if units == 0: "BMI = weight (kg) ÷ height (m)²"
            else: "BMI = 703 × weight (lb) ÷ height (in)²", color = materialMuted())
  endMaterialCard()

# ---- the window -----------------------------------------------------------------------------------

proc fingersOn(): bool = glassLook() and (isCompact() or ui.touch)
  ## (a phone's or a tablet's bar in place of the menus)

proc menus() =
  menubar:
    menu "&File":
      if menuItem("&Calculate BMI", "F5"): calculate()
      if menuItem("&Reset", "Ctrl+R"): resetAll()
      menuSeparator()
      if menuItem("E&xit", "Alt+F4"): quitApp()
    menu "&Edit":
      if menuItem("&Copy Result", "Ctrl+Shift+C", enabled = not bmi.isNaN): copyResult()
    menu "&View":
      if menuItem("&Metric (cm, kg)", checked = units == 0): units = 0
      if menuItem("&Imperial (in, lb)", checked = units == 1): units = 1
      menuSeparator()
      let dark = themeIsDark(ui.theme)
      if menuItem("&Dark", checked = dark): setLook(lookGlass, not dark)
      submenu "&Colours":
        for t in builtinThemes:
          if menuItem(t.name, checked = ui.theme == t.theme):
            systemColors = false
            ui.theme = t.theme
    menu "&Help":
      if menuItem("&About BMI Studio"): showAbout = true

proc bmiFrame*() =
  ## One frame of the window (the tests run it without one).
  if hotkeyPressed("F5"): calculate()
  if hotkeyPressed("Ctrl+R"): resetAll()
  if hotkeyPressed("Ctrl+Shift+C"): copyResult()
  if fingersOn():
    if navBar("BMI Studio", action = "About") == npAction: showAbout = true
  else:
    menus()
  convertUnits()
  largeTitle("BMI Studio", "Your health, at a glance.")
  if isCompact():
    # a phone: one column, the numbers first, the dial under them
    measurements(0)
    bmiCard(0)
  else:
    let h = dp(330)
    row([-1, -1]):
      measurements(h)
      bmiCard(h)
  classification()
  aboutBox(showAbout, "BMI Studio", BmiVersion,
           tagline = "Your health, at a glance.",
           lines = ["Body mass index from your height and weight, with the WHO classes for adults.",
                    "BMI is a screening number, not a diagnosis: ask a doctor about your own health."],
           iconPng = AppIcon)

when isMainModule and not declared(bmiUnderTest):
  calculate()
  uiLook = lookGlass            # (the Glass look, in its own colours, light or dark as the system is)
  systemColors = true
  appNavBars = true
  app "BMI Studio", 760, 660, theme = GlassLight, id = "bmistudio", icon = AppIcon,
      version = BmiVersion:
    bmiFrame()
