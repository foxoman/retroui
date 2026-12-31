## Dial -- a timer, alarms, a stopwatch and world clocks.  Made with Retro Nim UI (retroui).
##
## One file, on retroui 0.99.14 and later. Four pages share one state: a pill that springs into a dial,
## a focus page of dots, a stopwatch with laps, the time in other cities. Phones get one
## column, a tablet upright a wider one, on its side two panes. What is set is kept in a file;
## the alarms and the timer's end are the system's own alarms (retroui/notifyat): they come
## with the app closed.
##
##   nim c -r -d:release -d:useMalloc dial.nim                                # this computer
##   retroapk dial.nim --name:"Dial" --id:net.foxoman.dial --orientation:portrait --small
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, times, os, json, jsonutils, strutils, hashes]
import retroui, retroui/[motion, system, gpubackend, media, mobile, notifyat, timezones, frameprof, switches, speedlog]

# ---- what the app keeps -----------------------------------------------------------------------

type
  Alarm = object
    name: string
    h, m: int
    days: array[7, bool]      # Monday first; none: it rings once
    on: bool
    fired: string             # the day and minute it last rang at
  Saved = object
    minutes: int              # what the dial is set to
    left, endsAt: float       # seconds left; the clock's time the timer ends at, while running
    running, started: bool
    alarms: seq[Alarm]
    swOn: bool                # the stopwatch
    swFrom, swBase: float
    laps: seq[float]
    mailbox: bool             # Vulkan shows the newest frame at each refresh (asked for at the start)

const
  Presets = [("Deep work", 25), ("Short break", 5), ("Long break", 15), ("Long focus", 50)]
  Cities = [("Muscat", "Asia/Muscat"), ("London", "Europe/London"), ("New York", "America/New_York"),
            ("Istanbul", "Europe/Istanbul"), ("Delhi", "Asia/Kolkata"), ("Singapore", "Asia/Singapore"),
            ("Tokyo", "Asia/Tokyo"), ("Sydney", "Australia/Sydney")]      # (their summer time kept: retroui/timezones)
  DayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
  Orange = color(255, 90, 31)
  Version = "2.21"
  PageNames = ["Dial", "Focus", "Stopwatch", "World"]
  Digits = ["01110 10001 10001 10001 10001 10001 01110", "00100 01100 00100 00100 00100 00100 01110",
            "01110 10001 00001 00010 00100 01000 11111", "11110 00001 00001 01110 00001 00001 11110",
            "00010 00110 01010 10010 11111 00010 00010", "11111 10000 11110 00001 00001 10001 01110",
            "00110 01000 10000 11110 10001 10001 01110", "11111 00001 00010 00100 01000 01000 01000",
            "01110 10001 10001 01110 10001 10001 01110", "01110 10001 10001 01111 00001 00010 01100"]

proc alarm(name: string; h, m: int; days: string; on: bool): Alarm =
  result = Alarm(name: name, h: h, m: m, on: on)
  for i, c in days: result.days[i] = c == '1'

proc fresh(): Saved =
  Saved(minutes: 25, left: 25 * 60, alarms: @[alarm("Wake up", 6, 30, "1111100", true),
        alarm("Gym", 7, 45, "1010100", true), alarm("Wind down", 22, 30, "1111111", false)])

proc stateFile(): string = dataDir("dial") / "state.json"

proc load(): Saved =
  let kept = try: jsonTo(parseFile(stateFile()), Saved, Joptions(allowMissingKeys: true, allowExtraKeys: true))
             except CatchableError: fresh()
  if kept.minutes < 1: fresh() else: kept

var
  s = load()
  mailboxNow = s.mailbox    # what this run of the app started with
  dirty = false             # written at the frame's end
  open = false              # the pill is a dial now
  page = 1
  pageAt = 0                # when the page was shown (its parts rise in)
  was = "     "             # the big digits last drawn, and when each changed
  changed: array[5, float]
  ring = ""                 # what rings now
  ringOpen = false
  ringAt = 0.0
  chime: Sound              # the bell's tone, made once
  presetsOpen = false
  sheetOpen = false         # an alarm's sheet: the alarm it edits (alarms.len: a new one)
  editing = 0
  draft: Alarm
  alarmScroll, lapScroll, cityScroll = 0
  lastMinute = -1
  dragV = 0                 # what a wheel of digits showed as a finger came down on it
  logOpen = false           # the speed log's sheet
  paneTop = 0               # a tablet: how far down the panes start, to sit in the middle

# ---- the alarms' clock: the same rules with the window and without ------------------------------

proc later(name: string; work: proc ()) =
  ## A call into the system (a notification, the screen kept on, a file): not in the frame of the
  ## press that asked for it, where it showed as a stutter, but once nothing moves.
  runWhenStill(proc () = work())

proc two(n: int): string = (if n < 10: "0" else: "") & $n
proc hhmm(a: Alarm): string = two(a.h) & ":" & two(a.m)
proc repeats(a: Alarm): bool = true in a.days

proc daysText(a: Alarm): string =
  var n = 0
  for d in a.days: n += ord(d)
  if n == 7: return "Every day"
  if n == 0: return "Once"
  var s = ""
  for i, d in a.days:
    if d: s.add DayNames[i][0] & " "
  s.strip

proc arm(a: var Alarm) =
  ## Turned on or changed: a time already past today is not rung for today.
  let t = now()
  a.fired = if a.h * 60 + a.m <= t.hour * 60 + t.minute: t.format("yyyy-MM-dd") & hhmm(a) else: ""

proc due(st: var Saved; t: DateTime): seq[string] =
  ## The alarms to ring now (up to half an hour late: a phone asleep), each marked as rung.
  for a in st.alarms.mitems:
    let late = t.hour * 60 + t.minute - (a.h * 60 + a.m)
    if not (a.on and late in 0 .. 30 and (not a.repeats or a.days[ord(t.weekday)])): continue
    let key = t.format("yyyy-MM-dd") & hhmm(a)    # (made only for one that may ring: not each frame)
    if a.fired != key:
      a.fired = key
      if not a.repeats: a.on = false
      result.add a.name & "  " & hhmm(a)

var alarmsSet = ""           # what the system's alarms were last set for

proc setAlarms(st: Saved) =
  ## The system's alarms made to match: one for each alarm that is on, one for the timer's end.
  ## (On Android the kit's receiver posts them with the app closed, and sets them again as the
  ## phone starts.) Only when they changed: each one set is a call into the system.
  let want = $toJson(st.alarms) & (if st.running: $int(st.endsAt) else: "")
  if want == alarmsSet: return
  alarmsSet = want
  for i in 0 .. st.alarms.len + 4: cancelNotifyAt("alarm" & $i)   # (0.99.17: one not set costs nothing)
  cancelNotifyAt("timer-end")
  let t = now()
  for i, a in st.alarms:
    if not a.on: continue
    var days: set[WeekDay]
    for d in 0 .. 6:
      if a.days[d]: days.incl WeekDay(d)
    for ahead in 0 .. 7:                     # (its next time on the clock)
      let day = t + initDuration(days = ahead)
      let at = dateTime(day.year, day.month, day.monthday, a.h, a.m, 0, 0, local())
      if at.toTime > getTime() and (not a.repeats or a.days[ord(at.weekday)]):
        notifyAt(at.toTime, "Alarm", a.name & "  " & hhmm(a), "alarm" & $i, days)
        break
  if st.running: notifyAt(fromUnixFloat(st.endsAt), "Time is up", $st.minutes & " minutes", "timer-end")

proc save(st: Saved) =
  try:
    createDir(stateFile().parentDir)
    writeWhole(stateFile(), $toJson(st))
  except CatchableError: discard
  setAlarms(st)

var savePending = false

proc saveLater() =
  ## The state written once nothing moves: one write for all that changed meanwhile.
  if savePending: return
  savePending = true
  later("save, set the alarms", proc () =
    savePending = false
    save(s))

# ---- the timer and the stopwatch ----------------------------------------------------------------

proc clockNow(): string = (let n = int(ceil(s.left)); two(n div 60) & ":" & two(n mod 60))
template clock(): string = keptText(int(ceil(s.left)), clockNow())
  ## (the timer's minutes and seconds, made once for each second: not each frame)

proc setMinutes(m: int) =
  if m == s.minutes: return
  s.minutes = m
  s.left = float(m * 60)
  dirty = true
  haptic(hSelection)  # a tick under the finger at every minute

proc reset() =
  s.running = false; s.started = false
  s.left = float(s.minutes * 60)
  dirty = true
  keepScreenOn(false)                        # (0.99.14: the kit runs them off the frame)
  clearNotification("timer")

proc startPause() =
  open = false
  s.running = not s.running
  s.started = true
  s.endsAt = epochTime() + s.left
  dirty = true
  keepScreenOn(s.running)
  if s.running:                              # (the first one asks to post notifications)
    notify("Timer", "Ends " & (now() + initDuration(seconds = int(s.left))).format("HH:mm"),
           tag = "timer", ongoing = true, silent = true)
  else: clearNotification("timer")

proc rang(what: string) =
  ## Rings in the window: an alert, a tone and a buzz until it is stopped.
  ring = what
  ringOpen = true
  speedLogNote("the bell rang: " & what)     # (in a recording: where to look for its sound)
  ringAt = 0

proc elapsed(): float = s.swBase + (if s.swOn: epochTime() - s.swFrom else: 0)

proc stamp(t: float): string =
  let c = int(t * 100)
  two(c div 6000) & ":" & two(c div 100 mod 60) & "." & two(c mod 100)

var
  stampAt = -1                              # (2.20: the watch's hundredths its text was made for)
  stampKept = ""

proc watchStamp(t: float): lent string =
  ## (2.20) The watch's time as text, made again only when it changed: at rest, never -- the page
  ## made 600 strings in 120 frames standing still. (2.21: running, written into the kept text --
  ## the kit's `joinText` parts -- not made anew: a new one each hundredth before)
  let c = int(t * 100)
  if c != stampAt:
    stampAt = c
    stampKept.setLen(0)
    stampKept.add joinText(padded(c div 6000), ":", padded(c div 100 mod 60), ".", padded(c mod 100))
  stampKept

# ---- drawing: text in the middle, an arc, digits of dots, a card ----------------------------------

proc centered(cx, cy: float; str: string; c: Color; st = TextStyle()) =
  drawTabular(int(cx), int(cy) - lineHeight(st) div 2, str, c, st, align = alCenter)

proc arcLine(cx, cy, r, turn, width: float; c: Color) =
  ## An arc from 12 o'clock, `turn` of a circle round (0..1), with round ends.
  arc(cx, cy, r + width / 2, -PI / 2, -PI / 2 + max(turn, 0.001) * 2 * PI, width, c)

proc dotsWidth(str: string; pitch: float): float =
  for ch in str: result += (if ch in {':', '.'}: 2.0 else: 6.0) * pitch
  result -= pitch

proc dots(x, y, pitch: float; str: string; c, back: Color; live = false) =
  ## `str` (digits, ':' and '.') as a dot matrix, 5 by 7 a digit. `live`: a digit that changed
  ## comes in out of a blur, fading and dropping into place.
  var x = x
  for i, ch in str:
    var (c, y) = (c, y)
    var a = 1.0
    if live and i < 5:
      if was[i] != ch: (was[i] = ch; changed[i] = epochTime())
      a = clamp((epochTime() - changed[i]) / 0.3, 0, 1)
      if a < 1: (c = mixColor(back, c, a); y -= (1 - a) * pitch * 1.5; wakeIn(16))
    var pts {.global.}: seq[(float, float)]     # (a digit's dots as one call: 0.99.14 draws them in the shader;
    pts.setLen(0)                              # 0.99.20: their room kept, not made each frame)
    if ch == ':':
      for row in [2, 4]: pts.add (x, y + float(row) * pitch)
    elif ch == '.': pts.add (x, y + 6 * pitch)
    else:
      let g = Digits[ord(ch) - ord('0')]
      for row in 0 ..< 7:
        for col in 0 ..< 5:
          if g[row * 6 + col] == '1': pts.add (x + float(col) * pitch, y + float(row) * pitch)
    discs(pts, pitch * 0.4, c)
    if a < 1 and ch in {'0' .. '9'}:           # (out of a blur as it comes in: the kit's patch keeps its textures)
      backdropBlur(rect(int(x - pitch), int(y - 2 * pitch), int(6 * pitch), int(10 * pitch)),
                   radius = max(1, int((1 - a) * pitch * 1.6)))
    x += (if ch in {':', '.'}: 2.0 else: 6.0) * pitch

proc card(r: Rect; radius = 18) =
  softRoundRect(rect(r.x, r.y + dp(4), r.w, r.h), float(dp(radius)), float(dp(14)), withAlpha(color(0, 0, 0), 26))
  roundRect(r, float(dp(radius)), ui.theme.field)

proc rise(i: int): int =
  ## How far the page's part `i` still has to come up (one after another as the page opens).
  int((1 - easedSince(pageAt, 380, i * 70)) * float(dp(26)))

proc roundStyle(): ControlStyle =
  ControlStyle(face: paint(ui.theme.field), ink: ui.theme.text, radius: 999, shadow: 4, text: style(bold = true))

proc orangeStyle(): ControlStyle =
  ControlStyle(face: paint(Orange), ink: color(255, 255, 255), radius: 999, shadow: 8, text: style(bold = true))

# ---- page 1: the pill that springs into a dial ----------------------------------------------------

proc dialPage(win: Rect) =
  let (face, ink, th) = (ui.theme.field, ui.theme.text, ui.theme)
  let (m, gap, h, bw) = (dp(20), dp(12), dp(58), dp(100))
  let y = win.y + win.h - dp(110) - h
  let side = sprung(if s.started: 1.0 else: 0.0, springSnappy)        # Reset slides in
  let fullW = win.w - 2 * m - gap - bw
  let pill = rect(win.x + m, y, fullW - int(side * float(dp(76) + gap)), h)
  let d = min(min(fullW, dp(340)), win.h - dp(230))
  let dial = rect(win.x + m + (fullW - d) div 2, y + h + dp(10) - d, d, d)

  let t = sprung(if open: 1.0 else: 0.0, springBouncy)                # the one shape
  let shape = mix(pill, dial, t)
  let rad = float(min(shape.w, shape.h)) / 2
  softRoundRect(rect(shape.x, shape.y + dp(10), shape.w, shape.h), rad, float(dp(36)), withAlpha(color(0, 0, 0), 46))
  roundRect(shape, rad, face)
  let (cx, cy) = (float(shape.x) + float(shape.w) / 2, float(shape.y) + float(shape.h) / 2)
  let turn = sprung(min(1.0, ceil(s.left) / 3600), springSnappy)      # of an hour, a second at a time
  proc fade(c: Color; a: float): Color = mixColor(face, c, clamp(a, 0, 1))

  if t < 0.5:                                # ---- as a pill: a ring, the time, a little dial
    let a = 1 - 2 * t
    let hit = control(idOf("pill"), shape, arButton, "Set the time", clock())
    if hit.clicked and not s.running: open = true
    let ix = float(shape.x + dp(30))
    ring(ix, cy, float(dp(10)), float(dp(2)), fade(th.line, a))
    arcLine(ix, cy, float(dp(9)), turn, float(dp(2)), fade(ink, a))
    drawTabular(shape.x + dp(52), int(cy) - lineHeight(style(size = 1.35)) div 2, clock(),
                fade(ink, a), style(size = 1.35))
    if not s.started:                        # (the way in, at its end)
      let jx = float(shape.x + shape.w - dp(30))
      for i in 0 ..< 12:
        let b = float(i) / 12 * 2 * PI
        disc(jx + cos(b) * float(dp(10)), cy + sin(b) * float(dp(10)), 1.2, fade(secondaryText(), a))
      thickLine(jx, cy, jx + float(dp(5)), cy - float(dp(5)), float(dp(2)), fade(ink, a))
  else:                                      # ---- as a dial: ticks, the arc, its knob, Done
    let a = 2 * t - 1
    let r = rad                              # (inside the shape while it is still a pill)
    let hit = control(idOf("dial"), shape, arSlider, "Minutes", $s.minutes)
    let (dx, dy) = (float(hit.x) - cx, float(hit.y) - cy)
    let inMiddle = hypot(dx, dy) < r * 0.4
    let fromRim = hypot(float(hit.startX) - cx, float(hit.startY) - cy) >= r * 0.4
    if hit.dragging and fromRim:             # a finger that came down on the rim turns it, outside it too
      var v = int(round((arctan2(dy, dx) + PI / 2) / (2 * PI) * 60 + 60)) mod 60
      if v == 0: v = 60
      if abs(v - s.minutes) < 30: setMinutes(v)      # (no jump across the top)
    if hit.focused:
      if keyHit(KeyRight) or keyHit(KeyUp): setMinutes(min(60, s.minutes + 1))
      if keyHit(KeyLeft) or keyHit(KeyDown): setMinutes(max(1, s.minutes - 1))
    if (hit.clicked and inMiddle) or keyHit(KeyEsc): open = false
    for i in 0 ..< 60:
      let b = float(i) / 60 * 2 * PI
      let (r0, c) = if i mod 5 == 0: (r * 0.87, fade(ink, a * 0.8)) else: (r * 0.91, fade(th.line, a))
      thickLine(cx + cos(b) * r0, cy + sin(b) * r0, cx + cos(b) * r * 0.95, cy + sin(b) * r * 0.95,
                float(dp(1)), c)
    ring(cx, cy, r * 0.78 + 1, 2, fade(th.line, a * 0.6))
    arcLine(cx, cy, r * 0.78, turn, float(dp(3)), fade(ink, a))
    let k = turn * 2 * PI - PI / 2
    let (kx, ky) = (cx + cos(k) * r * 0.78, cy + sin(k) * r * 0.78)
    disc(kx, ky + 2, float(dp(13)), fade(th.line, a))
    disc(kx, ky, float(dp(12)), face)
    disc(kx, ky, float(dp(3)), fade(ink, a))
    for (n, ax, ay) in [("60", 0.0, -1.0), ("15", 1.0, 0.0), ("30", 0.0, 1.0), ("45", -1.0, 0.0)]:
      centered(cx + ax * r * 0.55, cy + ay * r * 0.55, n, fade(secondaryText(), a))
    centered(cx, cy - float(dp(8)), clock(), fade(ink, a), style(size = 1.5))
    centered(cx, cy + float(dp(16)), "Done", fade(ink, a), style(bold = true))

  let blue = if s.running: mixColor(accentColor(), face, 0.35) else: accentColor()
  let capsule = ControlStyle(face: paint(mixColor(blue, color(255, 255, 255), 0.14), blue),
                             ink: color(255, 255, 255), radius: 999, shadow: 6,
                             text: style(bold = true, size = 1.1))
  styled(buttonStyle, capsule):
    if buttonAt("go", rect(win.x + win.w - m - bw, y, bw, h), if s.running: "Pause" else: "Start"):
      startPause()
  if side > 0.6:
    styled(buttonStyle, ControlStyle(face: paint(face), ink: ink, radius: 999, shadow: 4)):
      if buttonAt("reset", rect(pill.x + pill.w + gap, y, dp(76), h), "Reset"): reset()

# ---- page 2: the focus timer and the alarms --------------------------------------------------------

proc timerPane(p: Rect; wide: bool): int =
  ## The title, the dial of dots and its three buttons; where they end.
  let (face, ink, th) = (ui.theme.field, ui.theme.text, ui.theme)
  let (m, small) = (dp(24), style(size = smallText(0.8)))
  var name = "Custom"
  for (n, mins) in Presets:
    if mins == s.minutes: name = n

  let d = clamp(p.h - (if wide: dp(330) else: dp(540)), dp(170),
                min(if wide: dp(340) elif p.w >= dp(560): dp(400) else: dp(270), p.w - 2 * m))
  paneTop = max(0, (p.h - (if wide: dp(208) else: dp(498)) - d) div 2)
  let p = rect(p.x, p.y + paneTop, p.w, p.h - paneTop)
  let y0 = p.y + rise(0)                     # ---- its title, the presets behind the chevron
  text(p.x + m, y0 + dp(40), "Timer", ink, style(bold = true, size = 1.6))
  text(p.x + m, y0 + dp(66), name, secondaryText(), style(size = 1.4))
  styled(buttonStyle, roundStyle()):
    if buttonAt("presets", rect(p.x + p.w - m - dp(40), y0 + dp(46), dp(40), dp(40)), "Presets",
                nfChevronDown, blIconOnly, enabled = not s.started): presetsOpen = true

  # ---- a ring of sixty dots, what is left of it dark, an orange one at its head
  let (cx, r) = (float(p.x) + float(p.w) / 2, float(d) / 2)
  let cy = float(p.y + dp(116) + rise(1)) + r
  softRoundRect(rect(int(cx - r), int(cy - r) + dp(8), d, d), r, float(dp(30)), withAlpha(color(0, 0, 0), 40))
  disc(cx, cy, r, face)
  let gone = if s.started: 1 - sprung(ceil(s.left) / max(float(s.minutes * 60), s.left), springSnappy) else: 0.0
  for i in 0 ..< 60:
    let b = float(i) / 60 * 2 * PI - PI / 2
    let (x, y) = (cx + cos(b) * r * 0.86, cy + sin(b) * r * 0.86)
    if i == int(gone * 60) and s.started: disc(x, y, float(dp(4)), Orange)
    else: disc(x, y, float(dp(1)) * 1.4, if float(i) / 60 < gone: th.line else: ink)
  let dim = sprung(if s.started and not s.running: 1.0 else: 0.0, springSnappy)   # paused: fainter
  let pitch = r * 1.1 / dotsWidth(clock(), 1)
  let label = if not s.started: "READY" elif s.running: "REMAINING" else: "PAUSED"
  centered(cx, cy - r * 0.4, label, if label == "PAUSED": Orange else: secondaryText(), small)
  dots(cx - dotsWidth(clock(), pitch) / 2, cy - 3 * pitch, pitch, clock(), mixColor(ink, face, dim * 0.6), face,
       live = true)
  if s.started:
    centered(cx, cy + r * 0.4, "Ends " & (now() + initDuration(seconds = int(s.left))).format("HH:mm"),
             secondaryText(), small)

  # ---- cancel, play or pause, a minute more: the kit's buttons, round
  let by = int(cy + r) + dp(28) - rise(1) + rise(2)
  let mid = p.x + p.w div 2
  styled(buttonStyle, roundStyle()):
    if buttonAt("cancel", rect(mid - dp(100), by + dp(10), dp(44), dp(44)), "Cancel", nfTimes, blIconOnly,
                enabled = s.started): reset()
    if buttonAt("more", rect(mid + dp(56), by + dp(10), dp(44), dp(44)), "+1m"):
      s.left += 60
      s.endsAt += 60
      dirty = true
  styled(buttonStyle, orangeStyle()):
    if buttonAt("play", rect(mid - dp(32), by, dp(64), dp(64)), if s.running: "Pause" else: "Start",
                if s.running: nfPause else: nfPlay, blIconOnly): startPause()
  by + dp(64)

var
  meterLine = ""                              # (the speed meter's text, and the numbers in it)
  meterAt = (tenths: -1, used: -1, hz: -1)

proc alarmCard(i: int; c: Rect) =
  ## An alarm on its card: its ON tag turns it on and off, the rest opens it.
  let (face, ink, th) = (ui.theme.field, ui.theme.text, ui.theme)
  let small = style(size = smallText(0.8))
  template a: untyped = s.alarms[i]
  let tag = rect(c.x + dp(12), c.y + dp(12), dp(38), dp(20))
  if control(idOf("on"), tag, arToggleButton, keptText(hash(a.name) !& hash(a.h * 60 + a.m), a.name & " " & hhmm(a)),
             if a.on: "on" else: "off").clicked:
    a.on = not a.on
    arm(a)
    dirty = true
    haptic(hSelection)
  if control(idOf("edit"), c, arButton, keptText(hash(a.name), "Edit " & a.name)).clicked:
    (editing, draft, sheetOpen) = (i, a, true)
  let p = sprung(if a.on: 1.0 else: 0.0, springSnappy)
  card(c)
  roundRect(tag, float(dp(10)), mixColor(th.line, ink, p))
  centered(float(tag.x) + float(tag.w) / 2, float(tag.y) + float(tag.h) / 2, if a.on: "ON" else: "OFF",
           mixColor(secondaryText(), face, p), style(bold = true, size = smallText(0.7)))
  textEllipsized(c.x + dp(12), c.y + dp(42), a.name, c.w - dp(24), secondaryText())
  # (its time and days made when they changed: not each frame)
  template time: untyped = keptText(a.h * 60 + a.m, hhmm(a))
  dots(float(c.x + dp(12)), float(c.y + dp(64)), min(float(c.w - dp(24)), float(dp(110))) / dotsWidth(time, 1),
       time, mixColor(th.line, ink, p), face)
  var days = 0
  for k in 0 ..< a.days.len: days = days * 2 + ord(a.days[k])
  text(c.x + dp(12), c.y + c.h - dp(24), keptText(days, daysText(a)), mixColor(th.line, secondaryText(), p), small)

proc alarmsPane(p: Rect; wide: bool) =
  ## The alarms: a shelf that slides sideways on a phone, a grid that scrolls on a tablet.
  let (m, gap) = (dp(24), dp(10))
  var count = 0
  for a in s.alarms: count += ord(a.on)
  text(p.x + m, p.y + dp(4), "Alarms", ui.theme.text, style(bold = true, size = 1.15))
  text(p.x + m + textWidth("Alarms", style(bold = true, size = 1.15)) + dp(10), p.y + dp(8), keptText(count, $count & " ON"),
       secondaryText(), style(size = smallText(0.8)))
  styled(buttonStyle, roundStyle()):
    if buttonAt("add", rect(p.x + p.w - m - dp(36), p.y - dp(4), dp(36), dp(36)), "New alarm", nfPlus, blIconOnly):
      let t = now()
      (editing, sheetOpen) = (s.alarms.len, true)
      draft = Alarm(name: "Alarm", h: (t.hour + 1) mod 24, m: 0, on: true)
  let area = rect(p.x, p.y + dp(40), p.w, p.h - dp(40))
  let (cw, ch) = ((if wide: (p.w - 2 * m - gap) div 2 elif p.w >= dp(560): (p.w - 2 * m - 2 * gap) div 3 else: dp(132)), dp(124))
  if wide: scrollArea("alarms", area, (s.alarms.len + 1) div 2 * (ch + gap) + dp(20), alarmScroll)
  else: scrollArea("alarms", area, s.alarms.len * (cw + gap) + 2 * m - gap, alarmScroll, sideways = true)
  pushClip(area)
  for i in 0 ..< s.alarms.len:
    let c = if wide: rect(p.x + m + i mod 2 * (cw + gap), area.y + dp(8) + i div 2 * (ch + gap) - alarmScroll, cw, ch)
            else: rect(p.x + m + i * (cw + gap) - alarmScroll, area.y + dp(8), cw, ch)
    if intersects(c, area):
      withId(i): alarmCard(i, c)
  popClip()

proc focusPage(win: Rect; wide: bool) =
  if wide:
    profiled("focus: timer and its dots"): discard timerPane(rect(win.x, win.y, win.w div 2, win.h - dp(80)), wide)
    profiled("focus: alarm cards"):
      alarmsPane(rect(win.x + win.w div 2, win.y + paneTop + dp(44) + rise(3), win.w div 2,
                      win.h - paneTop - dp(130)), wide)
  else:
    var y = 0
    profiled("focus: timer and its dots"): y = timerPane(win, wide) + dp(26) + rise(3)
    profiled("focus: alarm cards"): alarmsPane(rect(win.x, y, win.w, dp(184)), wide)

# ---- page 3: the stopwatch --------------------------------------------------------------------------

proc stopwatchPage(win: Rect; wide: bool) =
  let (face, ink) = (ui.theme.field, ui.theme.text)
  let (m, t) = (dp(24), elapsed())
  let top = if wide: max(0, (win.h - dp(460)) div 2) else: 0
  let p = if wide: rect(win.x, win.y + top, win.w div 2, win.h - top) else: win
  text(p.x + m, p.y + dp(40) + rise(0), "Stopwatch", ink, style(bold = true, size = 1.6))
  if s.laps.len > 0:
    text(p.x + m, p.y + dp(66) + rise(0), keptText(s.laps.len, $s.laps.len & " laps"), secondaryText(), style(size = 1.4))
  else: text(p.x + m, p.y + dp(66) + rise(0), "No laps yet", secondaryText(), style(size = 1.4))
  let plate = rect(p.x + m, p.y + dp(120) + rise(1), p.w - 2 * m, dp(150))
  card(plate, 28)
  let pitch = float(plate.w - dp(56)) / dotsWidth(watchStamp(t), 1)
  dots(float(plate.x + dp(28)), float(plate.y) + float(plate.h) / 2 - 3 * pitch, pitch, watchStamp(t),
       if s.swOn or t == 0: ink else: mixColor(ink, face, 0.45), face)
  if s.swOn: wakeIn(33)

  let (by, mid) = (plate.y + plate.h + dp(28) - rise(1) + rise(2), p.x + p.w div 2)
  styled(buttonStyle, roundStyle()):
    if s.swOn:
      if buttonAt("lap", rect(mid - dp(110), by + dp(8), dp(64), dp(48)), "Lap"):
        s.laps.add t
        dirty = true
        haptic(hSelection)
    elif buttonAt("clear", rect(mid - dp(110), by + dp(8), dp(64), dp(48)), "Reset", enabled = t > 0):
      s.swBase = 0
      s.laps = @[]
      dirty = true
  styled(buttonStyle, orangeStyle()):
    if buttonAt("run", rect(mid - dp(32), by, dp(64), dp(64)), if s.swOn: "Stop" else: "Start",
                if s.swOn: nfPause else: nfPlay, blIconOnly):
      if s.swOn: s.swBase = t else: s.swFrom = epochTime()
      s.swOn = not s.swOn
      dirty = true
      keepScreenOn(s.swOn)

  # ---- the laps, the newest first: each one's own time and the watch's
  let area = if wide: rect(win.x + win.w div 2, p.y + dp(110) + rise(3), win.w div 2, p.h - dp(200))
             else: rect(win.x, by + dp(86) + rise(3), win.w, win.y + win.h - dp(90) - (by + dp(86)))
  let rowH = dp(40)
  scrollArea("laps", area, s.laps.len * rowH, lapScroll)
  pushClip(area)
  for n in countdown(s.laps.high, 0):
    let y = area.y + (s.laps.high - n) * rowH - lapScroll
    if y + rowH < area.y or y > area.y + area.h: continue
    let own = s.laps[n] - (if n > 0: s.laps[n - 1] else: 0)
    # (2.20: a lap's texts made once: a list of laps standing still makes none)
    text(area.x + m, y + dp(10), keptText(n, "Lap " & $(n + 1)), secondaryText())
    centered(float(area.x) + float(area.w) / 2, float(y + rowH div 2), keptText(own, stamp(own)), ink,
             style(bold = true))
    drawTabular(area.x + area.w - m - textWidth(keptText(s.laps[n], stamp(s.laps[n]))), y + dp(10),
                keptText(s.laps[n], stamp(s.laps[n])), secondaryText())
    fill(rect(area.x + m, y + rowH - 1, area.w - 2 * m, 1), ui.theme.line)
  popClip()

# ---- page 4: the time in other cities ----------------------------------------------------------------

var
  worldAt = -1'i64                          # (the minute the cities were worked out for)
  worldHead = ""
  worldRows: seq[tuple[time, line: string; night: bool]]

proc worldNow() =
  ## (2.19: the cities' times, how far each is from here and their day -- worked out once a minute,
  ## not each frame: the page's frames draw them, nothing more)
  let t = now()
  let minute = t.toTime.toUnix div 60
  if minute == worldAt and worldRows.len == Cities.len: return
  worldAt = minute
  let here = t.utcOffset div -60             # minutes east
  let known = zoneKnown(Cities[0][1])       # (the system's zone files are there to read)
  worldHead = t.format("dddd d MMMM") & "  ·  " & t.format("HH:mm") & " here"
  worldRows.setLen(0)
  for (name, zoneName) in Cities:
    let there = zoneTime(zoneName)
    let diff = utcOffsetAt(zoneName) div 60 - here
    let day = if not known: "No zone files" elif there.monthday == t.monthday: "Today" elif diff > 0: "Tomorrow" else: "Yesterday"
    worldRows.add (two(there.hour) & ":" & two(there.minute),
                   day & ", " & (if diff >= 0: "+" else: "-") & $(abs(diff) div 60) &
                     (if abs(diff) mod 60 > 0: ":" & two(abs(diff) mod 60) else: "") & " h",
                   there.hour < 6 or there.hour >= 18)

proc worldPage(win: Rect; wide: bool) =
  let (face, ink, th) = (ui.theme.field, ui.theme.text, ui.theme)
  let (m, gap) = (dp(24), dp(10))
  worldNow()
  text(win.x + m, win.y + dp(40) + rise(0), "World", ink, style(bold = true, size = 1.6))
  text(win.x + m, win.y + dp(66) + rise(0), worldHead, secondaryText(), style(size = 1.4))
  let cols = if wide: 4 elif win.w >= dp(560): 3 else: 2
  let (cw, ch) = ((win.w - 2 * m - (cols - 1) * gap) div cols, dp(112))
  let area = rect(win.x, win.y + dp(108), win.w, win.h - dp(200))
  scrollArea("cities", area, (Cities.len + cols - 1) div cols * (ch + gap) + dp(40), cityScroll)
  pushClip(area)
  for i, (name, _) in Cities:
    let c = rect(win.x + m + i mod cols * (cw + gap), area.y + dp(8) + i div cols * (ch + gap) - cityScroll + rise(1 + i div cols),
                 cw, ch)
    if not intersects(c, area): continue
    template w: untyped = worldRows[i]
    card(c)
    disc(float(c.x + c.w - dp(20)), float(c.y + dp(22)), float(dp(5)), if w.night: mixColor(ink, face, 0.3) else: Orange)
    text(c.x + dp(12), c.y + dp(12), name, ink, style(bold = true))
    dots(float(c.x + dp(12)), float(c.y + dp(44)), min(float(cw - dp(24)), float(dp(110))) / dotsWidth(w.time, 1), w.time,
         ink, face)
    text(c.x + dp(12), c.y + ch - dp(24), w.line, secondaryText(), style(size = smallText(0.8)))
  text(win.x + m, area.y + (Cities.len + cols - 1) div cols * (ch + gap) + dp(16) - cityScroll, gpuDescription(),
       th.line, style(size = smallText(0.75)))
  popClip()

# ---- sheets of the app's own: a card over the dimmed page ------------------------------------------------

proc sheet(whole, win: Rect; shown: bool; key: string; h: int): tuple[r: Rect, t: float, outside: bool] =
  ## A card of the app's own, placed and moved as the kit's bottom sheet (`sheetCard`), above the
  ## keyboard when it is up. `outside`: a tap beside it.
  var (r, t) = sheetCard(shown, h, key)
  if t < 0.02: return
  r.y -= keyboardRect().h
  withId(key):
    fill(whole, withAlpha(color(0, 0, 0), int(clamp(t, 0, 1) * 120)))
    result.outside = control(idOf("beside"), whole, arButton, "Close").clicked
    softRoundRect(rect(r.x, r.y + dp(10), r.w, r.h), float(dp(30)), float(dp(40)), withAlpha(color(0, 0, 0), 70))
    roundRect(r, float(dp(30)), ui.theme.field)
    discard control(idOf("card"), r, arGroup, key)                   # (a tap on the card is not beside it)
  (r, t, result.outside)

proc wheel(key, name: string; r: Rect; v: var int; n: int) =
  ## Digits a finger drags up and down, as a wheel: `v` of 0 ..< `n`.
  let hit = control(idOf(key), r, arSlider, name, keptText(v, two(v)))   # (2.20: made once a value)
  if hit.down and not hit.dragging: dragV = v
  if hit.dragging:                           # (held past its place too)
    if hit.y == hit.startY and hit.x == hit.startX: dragV = v
    let to = ((dragV + (hit.startY - hit.y) div dp(14)) mod n + n) mod n
    if to != v: (v = to; haptic(hSelection))
  if hit.focused:
    if keyHit(KeyUp): v = (v + 1) mod n
    if keyHit(KeyDown): v = (v + n - 1) mod n

proc alarmSheet(whole, win: Rect) =
  ## An alarm's own sheet: its name, its time as wheels of dots, its days.
  let (face, ink, th) = (ui.theme.field, ui.theme.text, ui.theme)
  let isNew = editing >= s.alarms.len
  let (c, t, outside) = sheet(whole, win, sheetOpen, "alarm", dp(452))
  if t < 0.02: return
  if outside or keyHit(KeyEsc): sheetOpen = false
  let (m, mid) = (dp(24), c.x + c.w div 2)
  text(c.x + m, c.y + dp(22), if isNew: "New alarm" else: "Edit alarm", ink, style(bold = true, size = 1.3))

  let box = rect(c.x + m, c.y + dp(62), c.w - 2 * m, dp(46))          # ---- its name
  accessName("Name")
  discard editAt(idOf("name"), draft.name, box, false, false, true)

  # ---- its time: dots a finger drags, a step up and down beside them
  let pitch = float(dp(8))
  let (tw, ty) = (dotsWidth("00:00", pitch), float(c.y + dp(176)))
  let x0 = float(mid) - tw / 2
  dots(x0, ty, pitch, keptText(draft.h * 60 + draft.m, two(draft.h) & ":" & two(draft.m)), ink, face)
  let half = int(11 * pitch)
  wheel("hours", "Hour", rect(int(x0) - dp(8), int(ty) - dp(14), half + dp(12), int(7 * pitch) + dp(28)), draft.h, 24)
  wheel("minutes", "Minute", rect(int(x0 + 13 * pitch) - dp(4), int(ty) - dp(14), half + dp(12), int(7 * pitch) + dp(28)),
        draft.m, 60)
  styled(buttonStyle, roundStyle()):
    for i, (name, cx) in [("Hour", int(x0) + half div 2), ("Minute", int(x0 + 13 * pitch) + half div 2)]:
      withId(i):
        var d = 0
        if buttonAt("up", rect(cx - dp(20), int(ty) - dp(58), dp(40), dp(36)), keptText(i, name & " up"), nfPlus,
                    blIconOnly): d = 1
        if buttonAt("down", rect(cx - dp(20), int(ty + 7 * pitch) + dp(16), dp(40), dp(36)), keptText(i, name & " down"), nfMinus,
                    blIconOnly): d = -1
        if i == 0: draft.h = (draft.h + d + 24) mod 24 else: draft.m = (draft.m + d + 60) mod 60

  # ---- its days: none, and it rings once
  let (dy, step) = (c.y + dp(318), (c.w - 2 * m) div 7)
  for i, name in DayNames:
    withId(i):
      let (cx, cy) = (float(c.x + m + i * step + step div 2), float(dy + dp(20)))
      let r = rect(int(cx) - dp(19), dy + dp(1), dp(38), dp(38))
      if control(idOf("day"), r, arToggleButton, name, if draft.days[i]: "on" else: "off").clicked:
        draft.days[i] = not draft.days[i]
        haptic(hSelection)
      let on = sprung(if draft.days[i]: 1.0 else: 0.0, springSnappy)
      disc(cx, cy, float(dp(19)), mixColor(mixColor(face, ink, 0.06), ink, on))
      centered(cx, cy, name[0 .. 0], mixColor(secondaryText(), face, on), style(bold = true))

  # ---- delete, cancel, save
  let by = c.y + dp(384)
  styled(buttonStyle, ControlStyle(face: paint(mixColor(face, ink, 0.06)), ink: ink, radius: 999, text: style(bold = true))):
    if not isNew and buttonAt("delete", rect(c.x + m, by, dp(84), dp(46)), "Delete"):
      s.alarms.delete(editing)
      (sheetOpen, dirty) = (false, true)
    if buttonAt("cancel", rect(c.x + c.w - m - dp(196), by, dp(88), dp(46)), "Cancel"): sheetOpen = false
  styled(buttonStyle, orangeStyle()):
    if buttonAt("save", rect(c.x + c.w - m - dp(100), by, dp(100), dp(46)), "Save", enabled = draft.name.strip.len > 0) and
       sheetOpen:
      draft.on = true
      arm(draft)
      if isNew: s.alarms.add draft else: s.alarms[editing] = draft
      (sheetOpen, dirty) = (false, true)

proc presetSheet(whole, win: Rect) =
  let (face, ink) = (ui.theme.field, ui.theme.text)
  let (c, t, outside) = sheet(whole, win, presetsOpen, "presets", dp(76) + Presets.len * dp(56))
  if t < 0.02: return
  if outside or keyHit(KeyEsc): presetsOpen = false
  text(c.x + dp(24), c.y + dp(22), "Presets", ink, style(bold = true, size = 1.3))
  for i, (name, mins) in Presets:
    withId(i):
      let r = rect(c.x + dp(12), c.y + dp(62) + i * dp(56), c.w - dp(24), dp(50))
      let hit = control(idOf("preset"), r, arButton, keptText(i, name & ", " & $mins & " minutes"))
      if hit.down or mins == s.minutes: roundRect(r, float(dp(16)), mixColor(face, ink, 0.06))
      if mins == s.minutes: disc(float(r.x + dp(16)), float(r.y) + float(r.h) / 2, float(dp(4)), Orange)
      text(r.x + dp(32), r.y + (r.h - lineHeight(style(size = 1.1))) div 2, name, ink, style(size = 1.1))
      # (2.20: the presets' texts made once, not each frame the sheet is up)
      drawTabular(r.x + r.w - dp(16) - textWidth(keptText(i, $mins & " min")), r.y + (r.h - lineHeight()) div 2,
                  keptText(i, $mins & " min"), secondaryText())
      if hit.clicked:
        setMinutes(mins)
        presetsOpen = false

proc ringSheet(whole, win: Rect) =
  ## Ringing: a tone and a buzz each second until Stop.
  let (c, t, _) = sheet(whole, win, ringOpen, "ring", dp(236))
  if ringOpen:
    if epochTime() - ringAt >= 1:
      ringAt = epochTime()
      if chime == nil: chime = makeTone(880, 220)
      discard playSound(chime)
      vibrate(300)
    wakeIn(250)
  if t < 0.02: return
  let mid = float(c.x) + float(c.w) / 2
  let beat = 0.5 + 0.5 * sin(epochTime() * 2 * PI)                      # (the bell's dot beats)
  disc(mid, float(c.y + dp(40)), float(dp(6)) + beat * float(dp(3)), Orange)
  centered(mid, float(c.y + dp(84)), ring, ui.theme.text, style(bold = true, size = 1.5))
  centered(mid, float(c.y + dp(118)), if ring == "Time is up": "The timer has ended" else: "Alarm", secondaryText())
  styled(buttonStyle, orangeStyle()):
    if buttonAt("stop", rect(c.x + dp(24), c.y + dp(160), c.w - dp(48), dp(52)), "Stop"): ringOpen = false

var warmed = false

# ---- the speed log: the kit's own (0.99.15), in a sheet of the app's ------------------------------------

var logText = ""              # the last recording, as text to copy
var logLines: seq[tuple[part: string; finding: bool]]   # (2.20: its lines cut to the box, for the length and width ...)
var logLinesFor = (-1, -1)                               # (... they were cut for)

proc stopLog() =
  ## The kit's text (the app's own lines at its top: `speedLogNote`, said once at the start).
  stopSpeedLog()
  logText = speedLogText()
  try: writeWhole(dataDir("dial") / "speed-log.txt", logText)      # (kept beside the state, too)
  except CatchableError: discard

proc logSheet(whole, win: Rect) =
  ## The speed log: record, use the app, stop, copy what it saw.
  let (face, ink) = (ui.theme.field, ui.theme.text)
  let (c, t, outside) = sheet(whole, win, logOpen, "log", min(dp(520), whole.h - dp(60)))
  if t < 0.02: return
  if outside or keyHit(KeyEsc): logOpen = false
  let (m, small) = (dp(24), style(size = smallText(0.78)))
  text(c.x + m, c.y + dp(22), "Speed log", ink, style(bold = true, size = 1.3))
  text(c.x + m, c.y + dp(52), "Record, use the app, tap the top line to stop.",
       secondaryText(), small)
  let by = c.y + dp(80)
  styled(buttonStyle, orangeStyle()):
    if buttonAt("record", rect(c.x + m, by, dp(104), dp(44)), "Record"):
      startSpeedLog()
      logOpen = false
  styled(buttonStyle, ControlStyle(face: paint(mixColor(face, ink, 0.06)), ink: ink, radius: 999, text: style(bold = true))):
    if buttonAt("copy", rect(c.x + m + dp(114), by, dp(80), dp(44)), "Copy", enabled = logText.len > 0):
      putClipboardText(logText)
      toast("The log is copied", title = "Dial")
    if buttonAt("share", rect(c.x + m + dp(204), by, dp(84), dp(44)), "Share", enabled = logText.len > 0):
      if not share(text = logText, title = "Dial speed log"): putClipboardText(logText)
    if buttonAt("present", rect(c.x + m, by + dp(52), c.w - 2 * m, dp(40)),
                if s.mailbox: "Present: newest frame (tap: in step)" else: "Present: in step (tap: newest frame)"):
      s.mailbox = not s.mailbox                # (Vulkan's swapchain is made at the start)
      dirty = true
      toast("Close the app and open it again for this to take effect", title = "Dial")
  let box = rect(c.x + m, by + dp(104), c.w - 2 * m, c.y + c.h - (by + dp(104)) - dp(20))
  roundRect(box, float(dp(14)), mixColor(face, ink, 0.05))
  pushClip(rect(box.x + dp(10), box.y + dp(8), box.w - dp(20), box.h - dp(16)))
  var y = box.y + dp(8)                      # (its findings first: they are what to read)
  # (2.20: its lines cut to the box once a recording and a width, not each frame the sheet is up)
  if logLinesFor != (logText.len, box.w):
    logLinesFor = (logText.len, box.w)
    logLines.setLen(0)
    let at = logText.find("FINDINGS")
    let shown = if logText.len == 0: "No recording yet." elif at >= 0: logText[at .. ^1] & "\n" & logText[0 ..< at] else: logText
    for line in shown.splitLines:
      for part in wrapLines(line, int(float(box.w - dp(20)) / 0.8)): logLines.add (part, line.startsWith("  - "))
  for k in 0 ..< logLines.len:              # (by index: `for (a, b) in` copies each text)
    if y > box.y + box.h: break
    text(box.x + dp(10), y, logLines[k].part, if logLines[k].finding: ink else: secondaryText(), small)
    y += lineHeight(small) + 1
  popClip()

# ---- the tab bar: a dark capsule, its chosen place a pill with its name ---------------------------------

proc tabBar(win: Rect) =
  let (face, ink) = (ui.theme.field, ui.theme.text)
  const Tabs = [("Dial", nfDotCircle), ("Focus", nfHourglass), ("Stopwatch", nfClock), ("World", nfGlobe)]
  var widths: array[4, int]
  var total = dp(12)
  for i, (name, _) in Tabs:
    withId(i):
      let on = sprung(if i == page: 1.0 else: 0.0, springSnappy)
      widths[i] = dp(46) + int(on * float(textWidth(name, style(bold = true)) + dp(14)))
      total += widths[i]
  let bar = rect(win.x + (win.w - total) div 2, win.y + win.h - dp(76), total, dp(52))
  softRoundRect(rect(bar.x, bar.y + dp(6), bar.w, bar.h), float(bar.h) / 2, float(dp(18)), withAlpha(color(0, 0, 0), 50))
  roundRect(bar, float(bar.h) / 2, ink)
  var x = bar.x + dp(6)
  for i, (name, glyph) in Tabs:
    let r = rect(x, bar.y + dp(6), widths[i], bar.h - dp(12))
    if control(idOfLabel("tab", name), r, arTab, keptText(i, name & " page")).clicked and page != i:
      (page, pageAt, open) = (i, ui.now, false)
    if i == page: roundRect(r, float(r.h) / 2, face)
    let c = if i == page: ink else: mixColor(ink, face, 0.6)
    text(r.x + dp(23) - textWidth(glyph) div 2, r.y + (r.h - lineHeight()) div 2, glyph, c)
    if i == page and widths[i] > dp(60):
      pushClip(r)
      text(r.x + dp(42), r.y + (r.h - lineHeight(style(bold = true))) div 2, name, c, style(bold = true))
      popClip()
    x += widths[i]

# ---- the app ---------------------------------------------------------------------------------------------

uiLook = lookGlass
systemColors = true                          # light or dark, as the system is
setGpuApis([gaVulkan])                       # Vulkan only: no OpenGL behind it
if mailboxNow: setVulkanMailbox()             # (the speed log's switch: to compare the two)
speedLogNote("Dial " & Version & "; present asked for: " &
             (if mailboxNow: "the newest frame at each refresh (MAILBOX)" else: "in step with the screen (FIFO)"))

app "Dial", 390, 800, theme = GlassLight, gpu = gmGpu:
  setBareWindow()
  let recording = speedLogRecording()
  if not warmed and framesShown() >= 3:      # (0.99.15: the other pages' words made while nothing moves;
    warmed = true                            #  after the first frames: the GPU's name is known then)
    var names: seq[string]                   # (only what the pages draw, each in its own style: the report's
    for (name, _) in Cities: names.add name  #  "glyphs not made ahead" says what a first frame still made)
    var presets = "No laps yet 0123456789"
    for (name, _) in Presets: presets.add " " & name
    warmText(names & @["Lap Reset Start Stop"], style(bold = true), ui.theme.text)
    warmText(["Lap 0123456789:."], TextStyle(), secondaryText())
    # (2.18: the speed meter's words too -- its "%", "H", "z" were made in its first frame)
    warmText(["Today, Tomorrow, Yesterday +-0123456789: h ON",
              "0.0 ms a frame (100% of 120 Hz)."],
             style(size = smallText(0.8)), secondaryText())
    warmText([now().format("dddd d MMMM") & "  ·  0123456789: here", presets], style(size = 1.4), secondaryText())
    warmText(["Timer Stopwatch World"], style(bold = true, size = 1.6), ui.theme.text)
    warmText(["Alarms"], style(bold = true, size = 1.15), ui.theme.text)
    # (2.17: the stopwatch's and timer's buttons -- the report's first frame made these 4)
    warmText(["Lap Reset Start Stop Pause Resume"], style(bold = true, size = 1.1), ui.theme.text)
    warmText(["0123456789:"], style(size = 1.35), ui.theme.text)
    warmText([gpuDescription()], style(size = smallText(0.75)), ui.theme.line)
  profPage = PageNames[page]                 # (the frame report's pages)
  let whole = canvas(0, remainingH())
  let wide = whole.w >= dp(700) and sideways()             # a tablet on its side: two panes
  let colW = min(whole.w, if wide: dp(980) elif whole.w >= dp(600): dp(620) else: dp(430))   # upright: one, wider
  let win = rect(whole.x + (whole.w - colW) div 2, whole.y, colW, whole.h)
  let (face, ink) = (ui.theme.field, ui.theme.text)
  gradientFill(whole, mixColor(ui.theme.window, face, 0.6), mixColor(ui.theme.window, ink, 0.14))

  # ---- the timer's clock, and the alarms' (looked at once a minute)
  if s.running:
    s.left = s.endsAt - epochTime()
    if s.left <= 0:
      let late = -s.left
      reset()
      if late < 60: rang("Time is up")       # (long past: the system's alarm told it)
    else: wakeIn(int((s.left - floor(s.left)) * 1000) + 2)      # (the next second, not ten frames each)
  let t = now()
  if t.minute != lastMinute:
    lastMinute = t.minute
    for name in due(s, t):
      rang(name)
      dirty = true
  wakeIn((60 - t.second) * 1000)

  template pages() =
    case page
    of 0:
      profiled("dial page"):
        dialPage(rect(win.x + (win.w - min(win.w, dp(430))) div 2, win.y, min(win.w, dp(430)), win.h))
    of 1: focusPage(win, wide)
    of 2:
      profiled("stopwatch page"): stopwatchPage(win, wide)
    else:
      profiled("world page"): worldPage(win, wide)
    profiled("tab bar"): tabBar(win)
  if sheetOpen or presetsOpen or ringOpen or logOpen:      # under a sheet the page is shown, not used
    inert: pages()
  else: pages()

  # ---- how fast the frames are: a frame's time (the app's code and its drawing), and a verdict
  let (work, hz, fv) = (frameWork(), screenRefreshHz(), frameVerdict())
  let used = if hz > 0: int(work * float(hz) / 10) else: 0             # of a screen's turn, in percent
  # (written again in place when its numbers change: no new text each frame)
  let tenths = int(work * 10 + 0.5)
  if tenths != meterAt.tenths or used != meterAt.used or hz != meterAt.hz:
    meterAt = (tenths, used, hz)
    meterLine.setLen(0)
    meterLine.addInt(tenths div 10)
    meterLine.add '.'
    meterLine.addInt(tenths mod 10)
    meterLine.add " ms a frame"
    if hz > 0:
      meterLine.add " ("
      meterLine.addInt(used)
      meterLine.add "% of "
      meterLine.addInt(hz)
      meterLine.add " Hz).  "
    else: meterLine.add ".  "
  template line: untyped = meterLine
  let (verdict, tone) = case fv
                        of fvSmooth: ("Good: smooth", goodInk())
                        of fvDropping: ("Not good: dropping frames", warnColor())
                        of fvSlow: ("Bad: slow", badColor())
                        else: ("Measuring: start the timer", secondaryText())
  let small = style(size = smallText(0.8))
  let lw = textWidth(line, small) + textWidth(verdict, style(bold = true, size = smallText(0.8)))
  let meter = rect(whole.x + (whole.w - lw) div 2 - dp(12), whole.y + dp(6), lw + dp(24), dp(24))
  let onMeter = control(idOf("meter"), meter, arButton, "Speed log", verdict)
  if onMeter.clicked:                        # (a tap: the log's sheet; while recording, it stops)
    if recording: stopLog()
    logOpen = true
  roundRect(meter, float(dp(12)), withAlpha(face, 200))
  if recording:                              # (a red dot at its end while it records)
    disc(float(meter.x + meter.w + dp(10)), float(meter.y) + float(meter.h) / 2, float(dp(5)), badColor())
  text(meter.x + dp(12), meter.y + (meter.h - lineHeight(small)) div 2, line, secondaryText(), small)
  text(meter.x + dp(12) + textWidth(line, small), meter.y + (meter.h - lineHeight(small)) div 2, verdict, tone,
       style(bold = true, size = smallText(0.8)))

  profiled("sheets"):
    presetSheet(whole, win)
    alarmSheet(whole, win)
    ringSheet(whole, win)
    logSheet(whole, win)

  if dirty:
    dirty = false
    saveLater()
