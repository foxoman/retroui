## BMI Studio (examples/bmi.nim) without a window: the numbers (rounded to
## a decimal before they are classed, both unit systems), and the window's
## frame run in the Glass look -- Calculate BMI the default button, a
## capsule of the app's own style in the accent before a result and in the
## result's class colour after; the cards glowing in that colour; the
## units' segmented choice; the numbers following the units; a dark scheme
## taken by the bands and the tag; the kit's dial and bar of classes in the
## Glass look; a phone's layout.

import std/math
import retroui/uirelays/[coords, screen]
import retroui/inspect
import harness

const bmiUnderTest = true
include "../examples/bmi.nim"

# the numbers
resetAll()
doAssert bmi.isNaN and resultText().startsWith("Enter your height")
doAssert computeBmi() == 24.5                         # 75 kg, 1.75 m: 24.49
weightKg = 80
heightCm = 179
doAssert computeBmi() == 25.0 and bandOf(Classes, computeBmi()) == 2   # 24.97 shows 25.0: overweight, as shown
weightKg = 50
doAssert bandOf(Classes, computeBmi()) == 0
weightKg = 120
doAssert bandOf(Classes, computeBmi()) == 3
resetAll()
units = 1
doAssert abs(computeBmi() - 24.4) < 1e-9              # 165 lb, 69 in
resetAll()

# the styling: the result's colour, the button's capsule in it
doAssert classColor().a == 0                          # (no result: the scheme's highlight)
doAssert calcStyle().radius == 999 and calcStyle().face.color.a == 255 and calcStyle().shadow > 0

# (a window the app's own size -- the harness's is smaller -- and its pixels)
var winW = 760
var winH = 720
var shot = newSeq[uint32](winW * winH)
fakeDriver()
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  l.width = winW; l.height = winH; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: winW, height: winH, scaleX: 1, scaleY: 1, uiScale: 100)
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
  for y in 0 ..< h:
    for x in 0 ..< w:
      if dst.y + y < winH and dst.x + x < winW: shot[(dst.y + y) * winW + dst.x + x] = p[y * w + x]
  true
uiLook = lookGlass
startApp("bmi", winW, winH, GlassLight)
view = proc () =
  bmiFrame()
accessKeep = true                                     # (the controls kept, to find by name)
run(4)

proc find(c: Color; area = rect(0, 0, 100000, 100000)): tuple[n, x0, y0, x1, y1: int] =
  ## (the pixels of one colour: how many, and their box)
  result = (0, high(int), high(int), -1, -1)
  let want = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
  for y in max(0, area.y) ..< min(ui.h, area.y + area.h):
    for x in max(0, area.x) ..< min(ui.w, area.x + area.w):
      if (shot[y * winW + x] and 0xFFFFFF'u32) == want:
        inc result.n
        result.x0 = min(result.x0, x)
        result.y0 = min(result.y0, y)
        result.x1 = max(result.x1, x)
        result.y1 = max(result.y1, y)

proc near(c: Color; area: Rect; tol = 90): int =
  ## (the pixels in `area` close to `c`: a shaded face of it)
  for y in max(0, area.y) ..< min(ui.h, area.y + area.h):
    for x in max(0, area.x) ..< min(ui.w, area.x + area.w):
      let p = shot[y * winW + x]
      if abs(int((p shr 16) and 255) - int(c.r)) + abs(int((p shr 8) and 255) - int(c.g)) +
         abs(int(p and 255) - int(c.b)) <= tol: inc result

proc node(name: string; roles: set[AccessRole] = {}): Rect =
  let k = findNode(accessLast, name, roles)
  doAssert k >= 0, name
  nodeRect(accessLast[k])

# Calculate BMI: a button of the kit in the app's style, 46 high, in the accent before a result
let calcBtn = node("Calculate BMI", {arButton})
doAssert calcBtn.h == dp(46) and calcBtn.w == dp(190), $calcBtn
doAssert near(accentColor(), calcBtn) > calcBtn.w * calcBtn.h div 2   # (its face, shaded to the accent)

# Enter presses it (the default button)
doAssert bmi.isNaN
key(KeyEnter)
run(3)
doAssert bmi == 24.5 and "within the healthy" in resultText()
doAssert classColor() == goodColor()
# the healthy band's colour on the dial's lit arc, the bar's cell, the tag and the button
doAssert find(goodColor()).n > 3000, $find(goodColor()).n
doAssert near(goodColor(), calcBtn) > calcBtn.w * calcBtn.h div 2   # (the button in the result's colour now)
# the dial, the bar of classes and the tag, as a screen reader reads them
doAssert findNode(accessLast, "BMI", {arProgressBar}) >= 0
let healthy = findNode(accessLast, "Healthy", {arListItem})
doAssert healthy >= 0 and asSelected in accessLast[healthy].states

# a click on it too, after the numbers change
weightKg = 95
run(1)
click(calcBtn)
run(3)
doAssert abs(bmi - 31.0) < 1e-9 and "obese" in resultText() and classColor() == badColor()
doAssert near(badColor(), calcBtn) > calcBtn.w * calcBtn.h div 2

# the units: the segmented choice -- the numbers follow them
click(node("Imperial (in, lb)"))
run(2)
doAssert units == 1 and heightIn == 69 and weightLb == 209
click(node("Metric (cm, kg)"))
run(2)
doAssert units == 0 and heightCm == 175 and weightKg == 95

# a dark scheme: the bands, the tag and the button in its own state colours
resetAll()
calculate()
ui.theme = GlassDark
run(3)
doAssert find(goodColor()).n > 3000 and near(goodColor(), calcBtn) > calcBtn.w * calcBtn.h div 2
ui.theme = GlassLight

# Ctrl+R resets; F5 calculates
key(KeyR, {CtrlPressed})
run(2)
doAssert bmi.isNaN
key(KeyF5)
run(2)
doAssert bmi == 24.5

# on a phone: one column, nothing off the right edge, a phone's bar in place of the menus
winW = 380
winH = 760
shot = newSeq[uint32](winW * winH)
ui.touch = true
queue.add Event(kind: WindowResizeEvent, x: winW, y: winH)
run(4)
doAssert isCompact() and ui.w == 380
let calcPhone = node("Calculate BMI", {arButton})
doAssert calcPhone.x + calcPhone.w < 380 - 4            # (Calculate BMI whole, on the page)
doAssert near(goodColor(), calcPhone) > calcPhone.w * calcPhone.h div 2
doAssert findNode(accessLast, "About", {arButton}) >= 0 and findNode(accessLast, "File", {arMenuItem}) < 0
echo "bmi ok"
