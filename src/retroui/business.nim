## Widgets for business apps:
##
## - dates: `Date`, `date`, `today`, `addDays`, `addMonths`, `weekday`,
##   `parseDate`; `calendar` and `datePicker`
## - `grid`: a data grid (sort, resize, edit in place, check boxes, cell
##   kinds, totals row, drag and drop of rows); `sortRows`
## - `tree`, `iconView`, `breadcrumb`, `imageView`, `checkList`,
##   `progressBox`
## - `split` / `vsplit` / `sidePane`: two panes with a bar between them
## - `numberEdit`, `intEdit`, `comboEdit` (auto-complete), `form` / `field`,
##   `link`, `buttonRow`
## - dialogs: `inputBox`, `fileDialog` (Open, Save As)
##
## Charts are in `retroui/charts`.
##
## ```nim
## var cols = @[column("Customer", 180), column("Balance", 90, alRight)]
## var rows = @[@["Al Noor Trading", "1,250.000"], @["Sohar Foods", "320.500"]]
## var sel = 0
## var due = today()
## app "Ledger", 600, 400:
##   form 0:
##     field "&Due:": datePicker(due)
##   discard grid(cols, rows, sel, height = 8)
## ```

import std/[strutils, os, algorithm, math, times, hashes, parseutils]
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import core, widgets, pixelicons, nerdicons
when not defined(wasm): import systemfiles   # (a web page has the browser's chooser)
import uirelays/services
from uirelays/input import putClipboardText, getClipboardText   # (0.99.35: a grid's cells copied; 0.99.49: pasted)

template th: untyped = ui.theme

# ---- dates --------------------------------------------------------------------

type
  Date* = object
    ## A calendar day.
    year*, month*, day*: int     ## month 1..12, day 1..31
  DateStyle* = enum
    ## How dates are written (`dateStyle`).
    dsDMY  ## 27/10/2026
    dsMDY  ## 10/27/2026
    dsISO  ## 2026-10-27

const monthNames* = ["January", "February", "March", "April", "May", "June",
                     "July", "August", "September", "October", "November",
                     "December"]
  ## The months' names in English, January first (`monthNames[d.month - 1]`).

var
  dateStyle* = dsDMY     ## how dates are written and read
  firstWeekday* = 0      ## first column of a calendar: 0 Sunday .. 6 Saturday

proc date*(year, month, day: int): Date = Date(year: year, month: month, day: day)
  ## The day `day` of `month` (1..12) in `year`.

proc isLeap(y: int): bool = (y mod 4 == 0 and y mod 100 != 0) or y mod 400 == 0

proc daysInMonth*(year, month: int): int =
  ## How many days `month` (1..12) of `year` has: 28 to 31.
  case month
  of 2: (if isLeap(year): 29 else: 28)
  of 4, 6, 9, 11: 30
  else: 31

proc valid*(d: Date): bool =
  ## A real day (no 31 April) of the years 1 to 9999.
  d.year in 1..9999 and d.month in 1..12 and d.day in 1..daysInMonth(d.year, d.month)

proc today*(): Date =
  ## The day it is here.
  let n = now()
  Date(year: n.year, month: ord(n.month), day: n.monthday)

proc dayNumber*(d: Date): int =
  ## Days since 1970-01-01.
  let y = d.year - (if d.month <= 2: 1 else: 0)
  let era = (if y >= 0: y else: y - 399) div 400
  let yoe = y - era * 400
  let mp = (d.month + 9) mod 12
  let doy = (153 * mp + 2) div 5 + d.day - 1
  let doe = yoe * 365 + yoe div 4 - yoe div 100 + doy
  era * 146097 + doe - 719468

proc fromDayNumber*(n: int): Date =
  ## The day `n` days after 1970-01-01 (the opposite of `dayNumber`).
  let z = n + 719468
  let era = (if z >= 0: z else: z - 146096) div 146097
  let doe = z - era * 146097
  let yoe = (doe - doe div 1460 + doe div 36524 - doe div 146096) div 365
  let doy = doe - (365 * yoe + yoe div 4 - yoe div 100)
  let mp = (5 * doy + 2) div 153
  let m = if mp < 10: mp + 3 else: mp - 9
  Date(year: yoe + era * 400 + (if m <= 2: 1 else: 0), month: m,
       day: doy - (153 * mp + 2) div 5 + 1)

proc addDays*(d: Date; n: int): Date = fromDayNumber(dayNumber(d) + n)
  ## `n` days later (earlier when `n` < 0).

proc addMonths*(d: Date; n: int): Date =
  ## `n` months later, on the same day or the month's last (31 January + 1
  ## month = 28 or 29 February).
  let m = d.year * 12 + d.month - 1 + n
  result.year = m div 12
  result.month = m mod 12 + 1
  result.day = min(d.day, daysInMonth(result.year, result.month))

proc weekday*(d: Date): int =
  ## 0 = Sunday .. 6 = Saturday.
  floorMod(dayNumber(d) + 4, 7)

proc `<`*(a, b: Date): bool = dayNumber(a) < dayNumber(b)
  ## `a` is before `b`.
proc `<=`*(a, b: Date): bool = dayNumber(a) <= dayNumber(b)
  ## `a` is before `b` or the same day.

proc addDate*(s: var string; d: Date) =
  ## (0.99.17) The date as `$` writes it, added to `s`: nothing made on the way (a grid's cells
  ## written in place).
  if not d.valid: return
  template pad(v, w: int) =
    var k = 1
    for _ in 1 ..< w: k *= 10
    while k > 1 and v < k:
      s.add '0'
      k = k div 10
    s.addInt v
  case dateStyle
  of dsDMY: (pad(d.day, 2); s.add '/'; pad(d.month, 2); s.add '/'; pad(d.year, 4))
  of dsMDY: (pad(d.month, 2); s.add '/'; pad(d.day, 2); s.add '/'; pad(d.year, 4))
  of dsISO: (pad(d.year, 4); s.add '-'; pad(d.month, 2); s.add '-'; pad(d.day, 2))

proc `$`*(d: Date): string =
  ## The date as `dateStyle` writes it ("" when it is not valid).
  result = ""
  result.addDate(d)

proc parseDate*(s: string; d: var Date): bool =
  ## Read a date written as `dateStyle` says (or yyyy-mm-dd); false if it
  ## is not a real day.
  var parts: seq[int]
  for p in s.strip.split({'/', '-', '.', ' '}):
    if p.len == 0: continue
    try: parts.add parseInt(p)
    except ValueError: return false
  if parts.len != 3: return false
  var r: Date
  if parts[0] > 31 or dateStyle == dsISO: r = date(parts[0], parts[1], parts[2])
  elif dateStyle == dsMDY: r = date(parts[2], parts[0], parts[1])
  else: r = date(parts[2], parts[1], parts[0])
  if r.year < 100: r.year += 2000
  if not r.valid: return false
  d = r
  true

# ---- calendar ---------------------------------------------------------------

const CalGap = 12                # (design pixels between months side by side)

proc calRows(): tuple[head, days: int] =
  ## (a calendar's title and its row of day names: how high -- WinUI's in the Lumen look, 0.99.46)
  if lumenLook(): (dp(49), dp(47)) else: (ItemH + 8, ItemH + 3)

proc calendarSize*(months = 1): tuple[w, h, cw, ch: int] =
  ## How big `calendar` is -- its width and height, a day's cell's -- at the sizes now (a finger's
  ## cells wider): for a pane that is to hold it whole. (0.99.35) `months`: that many side by side.
  let cw = if lumenLook(): dp(42) elif fingers(): dp(36) else: dp(26)
  let ch = if lumenLook(): dp(42) else: ItemH + 3
  let n = max(1, months)
  let (hh, dh) = calRows()
  let side = if lumenLook(): dp(3) else: 1            # (either side of its days)
  (n * 7 * cw + (n - 1) * dp(CalGap) + 2 * side, hh + dh + 6 * ch + 4, cw, ch)

const
  DayAbbrs = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
  MonthAbbrs = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  DayTexts* = block:
    var a: array[32, string]
    for i in 1 .. 31: a[i] = $i
    a
  ## (0.99.27) The days of a month, 1 to 31, as text, written once: a calendar's 42 numbers made
  ## again each frame, with its days' names, were 62 allocations a frame.

type CalDays = object
  ## (0.99.35) the days a calendar will not pick: before `lo`, after `hi` (each when valid), the
  ## weekends, and those `off` says
  lo, hi: Date
  noWeekends: bool
  off: proc (d: Date): bool

proc dayOff(c: CalDays; d: Date): bool =
  (c.lo.valid and dayNumber(d) < dayNumber(c.lo)) or
    (c.hi.valid and dayNumber(d) > dayNumber(c.hi)) or
    (c.noWeekends and weekday(d) in {0, 6}) or
    (c.off != nil and c.off(d))

proc calendarAt(id: Id; r: Rect; d: var Date; keys, focused, enabled: bool;
                picked: var bool; months = 1; days = CalDays()): bool =
  ## Months side by side at `r`; `keys`: arrow keys move the day. Its title, clicked, shows the
  ## year's months, clicked again a dozen years (state's aux: 0 the days, 1 the months, 2 the years).
  let (_, _, cw, ch) = calendarSize()
  let nm = max(1, months)
  let gap = dp(CalGap)
  var st = state(id)
  let dn = if d.valid: dayNumber(d) else: dayNumber(today())
  if st.caret != dn or st.scrollX == 0:
    st.caret = dn
    let base = if d.valid: d else: today()
    st.scrollX = base.year * 12 + base.month - 1
  let (headH, daysH) = calRows()
  let lumen = lumenLook()
  let atEnd = lumen and nm == 1         # (0.99.46: WinUI's arrows, up and down at its end)
  let side = if lumen: dp(3) else: 1
  let head = rect(r.x + 1, r.y + 1, r.w - 2, headH)
  let prev = if atEnd: rect(head.x + head.w - dp(84), head.y + (head.h - dp(36)) div 2, dp(38), dp(36))
             else: rect(head.x + 3, head.y + 3, head.h - 6, head.h - 6)
  let next = if atEnd: rect(head.x + head.w - dp(44), prev.y, dp(38), dp(36))
             else: rect(head.x + head.w - head.h + 3, head.y + 3, head.h - 6, head.h - 6)
  let view = st.aux                     # (0 days, 1 months, 2 years)
  let step = case view
             of 1: 12
             of 2: 144
             else: 1
  var nd = if d.valid: d else: today()
  var changed = false
  let titleR = if atEnd: rect(head.x + dp(4), prev.y, prev.x - head.x - dp(8), prev.h)
               else: rect(prev.x + prev.w + 2, head.y, next.x - prev.x - prev.w - 4, head.h)
  if enabled:
    # the month arrows (a click or a tap), the wheel over the month; the title: the months, the years
    if interact(id + 1, prev, focusable = false, holdToo = true).clicked: st.scrollX -= step
    if interact(id + 2, next, focusable = false, holdToo = true).clicked: st.scrollX += step
    if interact(id + 4, titleR, focusable = false, holdToo = true).clicked and view < 2: st.aux = view + 1
    if canInput() and mouseIn(r) and wheeled() and not ui.wheelUsed:
      ui.wheelUsed = true
      st.scrollX -= ui.wheel * step
    if keys and canInput() and not ui.keyUsed and view > 0 and ui.key == KeyEsc:
      st.aux = view - 1                 # (Esc: back to the months, the days)
      ui.keyUsed = true
    elif keys and canInput() and not ui.keyUsed and view == 0:
      var k = 0
      case wayKey()
      of KeyLeft: k = -1
      of KeyRight: k = 1
      of KeyUp: k = -7
      of KeyDown: k = 7
      of KeyPageUp:
        nd = nd.addMonths(-1)
        changed = true
      of KeyPageDown:
        nd = nd.addMonths(1)
        changed = true
      of KeyHome:
        nd.day = 1
        changed = true
      of KeyEnd:
        nd.day = daysInMonth(nd.year, nd.month)
        changed = true
      of KeyEnter, KeySpace:
        picked = not dayOff(days, nd)
        ui.keyUsed = true
      else: discard
      if k != 0:
        # (0.99.35: a day that cannot be picked passed over, on to the next that can -- a year at most)
        var t = nd.addDays(k)
        var n = 0
        while dayOff(days, t) and n < 366:
          t = t.addDays(k)
          inc n
        if n < 366:
          nd = t
          changed = true
      elif changed and dayOff(days, nd): changed = false
      if changed or k != 0: ui.keyUsed = true
  let vy = st.scrollX div 12
  let vm = st.scrollX mod 12 + 1
  # (each month's place: its first day, the column it starts in, its grid)
  template firstOf(m: int): Date = date((st.scrollX + m) div 12, (st.scrollX + m) mod 12 + 1, 1)
  template gridOf(m: int): Rect =
    rect(r.x + side + m * (7 * cw + gap), head.y + head.h + daysH, 7 * cw, 6 * ch)
  let pane = rect(r.x + 1, head.y + head.h + 2, r.w - 2, r.h - head.h - 4)   # (the months, the years)
  template pick(i: int): Rect =
    rect(pane.x + (i mod 4) * pane.w div 4, pane.y + (i div 4) * pane.h div 3, pane.w div 4,
         pane.h div 3)
  let y0 = vy - 5                      # (the years view's first: the year shown the sixth)
  if view == 0:
    # a day: picked on the press with a mouse, on the tap with a finger
    for m in 0 ..< nm:
      let g = gridOf(m)
      let gh = interact(id + 3 + uint32(m) * 8, g, focusable = false, enabled = enabled)
      if enabled and ((not finger() and gh.down and ui.pressed) or (finger() and gh.clicked)):
        let first = firstOf(m)
        let offset = floorMod(weekday(first) - firstWeekday, 7)
        let i = clamp((ui.my - g.y) div ch, 0, 5) * 7 + clamp((ui.mx - g.x) div cw, 0, 6)
        let t = first.addDays(i - offset)
        if not dayOff(days, t) and (nm == 1 or t.month == first.month):
          nd = t
          changed = true
          picked = true
  elif enabled:
    for i in 0 ..< 12:
      if interact(id + 100 + uint32(i), pick(i), focusable = false).clicked:
        if view == 1:
          st.scrollX = vy * 12 + i
          st.aux = 0
        else:
          st.scrollX = (y0 + i) * 12 + vm - 1
          st.aux = 1
  if accessPress != 0 and enabled and view == 0:
    # (a screen reader picked a day of a month shown)
    block found:
      for m in 0 ..< nm:
        let first = firstOf(m)
        for dd in 1 .. daysInMonth(first.year, first.month):
          let t = date(first.year, first.month, dd)
          if accessPress == accessSubId(id, dayNumber(t)):
            accessPress = 0
            if not dayOff(days, t):
              nd = t
              changed = true
              picked = true
            break found
  if changed and nd != d:
    d = nd
    result = true
  if changed:
    st.caret = dayNumber(d)
    # (the months shown kept while the day is among them)
    let at = d.year * 12 + d.month - 1
    if at < st.scrollX or at >= st.scrollX + nm: st.scrollX = at
  state(id) = st
  # draw
  let round = glassLook()
  let fy = st.scrollX div 12
  let fm = st.scrollX mod 12 + 1
  if round:
    # (0.99.34: the newer looks' calendar -- a card with rounded corners, the month's name on it,
    # the day picked a disc of the highlight, today a ring of it, the keys' ring the look's)
    roundRect(r, fieldRadius(r), if lumen: lumenColor(liInput) else: th.field)
    roundFrame(r, fieldRadius(r), 1, if lumen: lumenColor(liStroke) else: th.edge)
  else:
    fill(r, th.field)
    box(r, th.edge)
    fill(head, th.select)
  let titleC = if round: th.fieldText else: th.selectText
  template title(at: Rect; t: string) =
    let tt = t                                  # (made once: a template's argument is made at each use)
    text(if atEnd: at.x + dp(15) else: at.x + (at.w - textWidth(tt, true)) div 2, head.y + (head.h - FontH) div 2, tt, titleC, true)
  case st.aux
  of 1: title(head, $fy)
  of 2: title(head, $(fy - 5) & " – " & $(fy + 6))
  else:
    for m in 0 ..< nm:
      let f = firstOf(m)
      let g = gridOf(m)
      title(rect(g.x, head.y, g.w, head.h), monthNames[f.month - 1] & " " & $f.year)
  if lumen:
    if enabled and hovered(titleR) and st.aux < 2: lumenSubtle(titleR, true, ui.mouseDown)
    hline(r.x + 1, head.y + head.h, r.w - 2, lumenColor(liDivider))
  elif enabled and hovered(titleR) and st.aux < 2:
    hline(titleR.x + titleR.w div 4, head.y + head.h - dp(4), titleR.w div 2, titleC)
  for (b, dir) in [(prev, dLeft), (next, dRight)]:
    if lumen:
      lumenSubtle(b, enabled and hovered(b), hovered(b) and ui.mouseDown)
      arrow(b.x + b.w div 2, b.y + b.h div 2, (if not atEnd: dir elif dir == dLeft: dUp else: dDown),
            if enabled: th.text else: th.gray, dp(5))
      continue
    buttonFace(b, false, rounded = false, bevel = 1)
    arrow(b.x + b.w div 2, b.y + b.h div 2, dir, th.frame)
  let tn = dayNumber(today())
  let sn = if d.valid: dayNumber(d) else: -1
  if st.aux > 0:
    # the year's months, or a dozen years: the one shown ringed, today's underlined
    let ty = today()
    let y0 = fy - 5
    for i in 0 ..< 12:
      let pr = pick(i)
      let cur = if st.aux == 1: i == fm - 1 else: y0 + i == fy
      let now = if st.aux == 1: fy == ty.year and i == ty.month - 1 else: y0 + i == ty.year
      let t = if st.aux == 1: MonthAbbrs[i] else: $(y0 + i)
      let cell = inset(pr, dp(3))
      if cur:
        if round: roundRect(cell, min(float(cell.h) / 2, pillRadius()), th.select)
        else: fill(cell, th.select)
      elif enabled and hovered(pr): fill(cell, hoverColor())
      let c = if cur: th.selectText else: th.fieldText
      text(cell.x + (cell.w - textWidth(t)) div 2, cell.y + (cell.h - FontH) div 2, t, c)
      if now: hline(cell.x + cell.w div 3, cell.y + cell.h - dp(4), cell.w div 3, c)
  else:
    let wy = head.y + head.h
    for m in 0 ..< nm:
      let first = firstOf(m)
      let grid = gridOf(m)
      let offset = floorMod(weekday(first) - firstWeekday, 7)
      for c in 0 ..< 7:
        template name: untyped = DayAbbrs[(c + firstWeekday) mod 7]
        let ns = if lumen: style(bold = true, size = 0.86) else: style(bold = true)
        text(grid.x + c * cw + (cw - textWidth(name, ns)) div 2,
             wy + (daysH - lineHeight(ns)) div 2, name, th.fieldText, ns)
      if not lumen: hline(grid.x + 2, wy + ch - 1, grid.w - 4, th.line)
      for i in 0 ..< 42:
        let day = first.addDays(i - offset)
        let inMonth = day.month == first.month
        if nm > 1 and not inMonth: continue     # (months side by side: each its own days only)
        let cr = rect(grid.x + (i mod 7) * cw, grid.y + (i div 7) * ch, cw, ch)
        template s: untyped = DayTexts[day.day]
        let off = dayOff(days, day)
        var c = if inMonth and not off: th.fieldText else: th.gray
        let dnum = dayNumber(day)
        if lumen:
          # (0.99.46: WinUI's -- today a disc of the accent, the day picked a ring of it, both a disc
          # with a ring of the page's in it; a veil under the pointer)
          let side = min(cr.w, cr.h) - dp(2)
          let disc = rect(cr.x + (cr.w - side) div 2, cr.y + (cr.h - side) div 2, side, side)
          let rad = float(side) / 2
          if not inMonth and not off: c = secondaryText()
          if dnum == tn:
            roundRect(disc, rad, lumenAccent())
            c = lumenOnAccent()
            if dnum == sn: roundFrame(inset(disc, dp(2)), rad - float(dp(2)), max(1.0, dpf(1)), th.field)
          elif enabled and hovered(cr) and not off: roundRect(disc, rad, lumenColor(liSubtleHot))
          if dnum == sn and dnum != tn:
            roundFrame(disc, rad, max(1.0, dpf(1)), lumenAccent())
            c = th.link
          if dnum == sn and focused and ui.focusCues: lumenFocus(disc, rad)
        elif round and (dnum == sn or dnum == tn):
          let side = min(cr.w, cr.h) - dp(2)
          let disc = rect(cr.x + (cr.w - side) div 2, cr.y + (cr.h - side) div 2, side, side)
          if dnum == sn:
            roundRect(disc, float(side) / 2, th.select)
            c = th.selectText
            if focused and ui.focusCues: focusHalo(disc, float(side) / 2)
          else:
            roundFrame(disc, float(side) / 2, 1.5, th.select)
        elif dnum == sn:
          fill(inset(cr, 1), th.select)
          c = th.selectText
          if focused: dots(inset(cr, 1), th.selectText)
        elif dnum == tn:
          box(inset(cr, 1), th.edge)
        let tx = cr.x + (cr.w - textWidth(s)) div 2
        text(tx, cr.y + (cr.h - FontH) div 2, s, c)
        # (a day that cannot be picked: struck through)
        if off: hline(tx - 1, cr.y + cr.h div 2, textWidth(s) + 2, c)
  if accessOn:
    # (the month as a table of its days, the picked one selected; the months, the years as buttons)
    accessBegin(arTable, monthNames[vm - 1] & " " & $vy, r, id,
                (if enabled: {} else: {asDisabled}), takesLabel = true)
    accessNode(arButton, (if st.aux == 0: "Previous month" elif st.aux == 1: "Previous year"
                          else: "Earlier years"), id = id + 1, r = prev)
    accessNode(arButton, (if st.aux == 0: "Next month" elif st.aux == 1: "Next year"
                          else: "Later years"), id = id + 2, r = next)
    if st.aux < 2:
      accessNode(arButton, (if st.aux == 0: "Choose the month" else: "Choose the year"), id = id + 4,
                 r = titleR)
    if st.aux > 0:
      for i in 0 ..< 12:
        accessNode(arButton, (if st.aux == 1: monthNames[i] else: $(fy - 5 + i)), id = id + 100 + uint32(i),
                   r = pick(i))
    else:
      for m in 0 ..< nm:
        let first = firstOf(m)
        let grid = gridOf(m)
        let offset = floorMod(weekday(first) - firstWeekday, 7)
        for i in 0 ..< 42:
          let day = first.addDays(i - offset)
          if day.month != first.month: continue
          let dnum = dayNumber(day)
          var sts: set[AccessState] = {}
          if dnum == sn: sts.incl asSelected
          if dayOff(days, day): sts.incl asDisabled
          let k = accessNode(arCell, $day.day & " " & monthNames[first.month - 1] & " " & $first.year,
                             id = accessSubId(id, dnum),
                             r = rect(grid.x + (i mod 7) * cw, grid.y + (i div 7) * ch, cw, ch),
                             states = sts, help = (if dnum == tn: "today" else: ""))
          if dnum == sn and focused: accessFocus(k)
    accessEnd()

proc calendar*(d: var Date; enabled = true; months = 1; minDate = Date(); maxDate = Date();
               noWeekends = false; disabled: proc (d: Date): bool = nil): bool {.discardable.} =
  ## A month calendar bound to `d`: click or tap a day; the arrows move a
  ## day or a week, Page Up / Page Down a month, Home / End the first /
  ## last day; the wheel and the < > buttons show other months.
  ##
  ## (0.99.35) `months`: that many side by side (`calendarSize(months)` says how wide). Days that
  ## cannot be picked -- before `minDate`, after `maxDate`, Saturdays and Sundays with `noWeekends`,
  ## those `disabled(day)` says -- are struck through; the arrows pass over them. The title,
  ## clicked, shows the year's twelve months to choose from, clicked again a dozen years (the
  ## arrows then a year, a dozen; Esc back).
  let (w, h, _, _) = calendarSize(months)
  let r = place(w, h)
  let id = idOf(d, "calendar")
  let focused = enabled and ui.focus == id and canInput()
  let pressIn = enabled and hover(r) and ui.pressed and not ui.pressUsed
  var picked = false
  result = calendarAt(id + 1, r, d, focused, focused, enabled, picked, months,
                      CalDays(lo: minDate, hi: maxDate, noWeekends: noWeekends, off: disabled))
  discard interact(id, r, enabled = enabled, whole = true)
  if pressIn: ui.focus = id
  if picked and ui.key in {KeyEnter, KeySpace}: markDouble(id)
  ui.lastId = id
  ui.lastRect = r

proc datePicker*(d: var Date; w = 0; enabled = true): bool {.discardable.} =
  ## A date field (typed in `dateStyle`) with a drop-down calendar (its
  ## button, Enter, Alt+Down or F4; F4, Alt+Up or Esc close it). With the
  ## focus, Up / Down move a day and Page Up / Page Down a month.
  let r = place(if w > 0: w else: textWidth("00/00/0000") + SbW + 18, EditH)
  let id = idOf(d, "datepicker")
  let editId = id + 31
  let popId = id + 7
  template st: untyped = state(id)           # (its memory as it is kept: no copy of its text)
  # (written again only when the date or how dates are written changed: none made at rest, 0.99.42)
  let shownKey = ((d.year * 13 + d.month) * 32 + d.day) * 8 + ord(dateStyle) + 1
  if ui.focus == editId: st.aux2 = 0         # (being typed in: written afresh when it is left)
  elif st.aux2 != shownKey:
    st.buf.setLen(0)
    st.buf.addDate(d)
    st.aux2 = shownKey
  let field = rect(r.x, r.y, r.w - SbW + 1, r.h)
  let btn = rect(r.x + r.w - SbW, r.y, SbW, r.h)
  var buf = move(st.buf)
  let styled = styledField(r, enabled, ui.focus == editId, hot = hovered(r))   # (the app's `fieldStyle`)
  if editAt(editId, buf, (if styled: rect(field.x + dp(4), field.y, field.w - dp(4), field.h) else: field),
            false, false, enabled, {'0'..'9', '/', '-', '.'}, frameless = styled):
    var nd: Date
    if parseDate(buf, nd) and nd != d:
      d = nd
      result = true
  st.buf = move(buf)
  if enabled and ui.focus == editId: ui.takesEnter = true   # (Enter opens its calendar: #9)
  if enabled and canInput():
    if takePressIn(btn):
      ui.popup = if ui.popup == popId: 0 else: popId
      ui.menuOpen = false
      ui.focus = editId
      ui.redraw = true
    if ui.focus == editId and not ui.keyUsed and ui.popup != popId and
       ((ui.key == KeyDown and AltPressed in ui.mods) or ui.key == KeyF4 or ui.key == KeyEnter):
      ui.keyUsed = true
      ui.popup = popId
      ui.redraw = true
    elif ui.focus == editId and not ui.keyUsed and ui.popup != popId and
         ui.key in {KeyUp, KeyDown, KeyPageUp, KeyPageDown}:
      let base = if d.valid: d else: today()
      let nd = case ui.key
               of KeyUp: base.addDays(1)
               of KeyDown: base.addDays(-1)
               of KeyPageUp: base.addMonths(1)
               else: base.addMonths(-1)
      ui.keyUsed = true
      if nd != d:
        d = nd
        st.buf = $d
        var es = state(editId)                 # (the box shows the new date, selected)
        es.anchor = 0
        es.caret = st.buf.len
        state(editId) = es
        result = true
  if glassLook() or styled:
    # (the newer looks, 0.87: no button's face -- the calendar's glyph in the highlight, in the box)
    let k = min(btn.h - dp(4), dp(16))
    let c = if not enabled: th.gray elif ui.popup == popId: hereInk() else: readsHere(accentColor())
    if enabled and hovered(btn): roundRect(inset(btn, 2), float(dp(5)), hoverColor())
    image(btn.x + (btn.w - k) div 2, btn.y + (btn.h - k) div 2, glyphIcon(nfCalendar, c, k))
  else:
    buttonFace(btn, ui.popup == popId, rounded = false, bevel = 1)
    let o = if ui.popup == popId: 1 else: 0
    let c = if enabled: th.frame else: th.gray
    # a tiny calendar page
    let g = rect(btn.x + (btn.w - 9) div 2 + o, btn.y + (btn.h - 9) div 2 + o, 9, 9)
    box(g, c)
    hline(g.x, g.y + 1, g.w, c)
    hline(g.x, g.y + 2, g.w, c)
    for k in 0 .. 2: fill(g.x + 2 + k * 2, g.y + 5, 1, 1, c)
  ui.lastId = editId
  ui.lastRect = r
  if accessOn:
    # (its box says it has a calendar, and whether it is open)
    for k in countdown(accessTree.high, max(0, accessTree.len - 64)):
      if accessTree[k].id == uint32(editId):
        accessTree[k].states.incl asExpandable
        if ui.popup == popId: accessTree[k].states.incl asExpanded
        break
  if ui.popup == popId:
    let (cw, chh, _, _) = calendarSize()
    var pr = rect(r.x, r.y + r.h - 1, cw, chh)
    let room = popupRoom(r)
    if pr.y + pr.h > room.y + room.h: pr.y = max(room.y, r.y - chh + 1)
    if pr.x + pr.w > room.x + room.w: pr.x = max(room.x, room.x + room.w - pr.w)
    pushLayer(LayerPopup)
    ui.popupRectNow = pr
    if canInput() and (dropKey() or (ui.key == KeyUp and AltPressed in ui.mods and keyHit(KeyUp))):
      ui.popup = 0                           # (F4, Alt+Down, Alt+Up close it, as Esc does)
      ui.focus = editId
    var picked = false
    if ui.popup == popId and calendarAt(popId, pr, d, true, true, true, picked): result = true
    if picked:
      ui.popup = 0
      ui.redraw = true
      # (the box shows the date picked, selected: the focus stayed in it)
      st.buf = $d
      var es = state(editId)
      es.anchor = 0
      es.caret = st.buf.len
      state(editId) = es
    if canInput() and keyHit(KeyEsc):
      ui.popup = 0
      ui.focus = editId                      # (back in the box, as F4 leaves it)
    popLayer()

# ---- grid ---------------------------------------------------------------------

type
  CellKind* = enum
    ## What the cells of a `grid` column are.
    ckText          ## text (`editable`: edited in place)
    ckNumber        ## a number, right aligned (edited with digits only)
    ckCheck         ## a check box: "1", "true", "yes" or "x" is checked;
                    ## `editable`: a click or Space flips it (`toggled`)
    ckColor         ## a block of color: "#RRGGBB" or a name ("green", "red",
                    ## "orange", "navy"...) -- a status light
    ckProgress      ## a bar: "0.62" or "62%"
    ckChoice        ## text picked from `choices` in a drop-down (`editable`)
    ckButton        ## a push button showing the text (`clicked`)
    ckLink          ## blue underlined text (`clicked`)
    ckIcon          ## an icon: the text is a pixel icon or icon-font glyph
    ckCustom        ## drawn by the column's `paint(row, r, selected)`
  Column* = object
    ## A column of a `grid`; drag its header's edge to resize it.
    title*: string         ## the header
    width*: int            ## design pixels (scaled on the screen)
    align*: Align          ## where the text goes in the cells
    editable*: bool        ## cells are edited in place (F2, a double click, typing)
    kind*: CellKind        ## what the cells are
    choices*: seq[string]  ## ckChoice: what can be picked
    paint*: proc (row: int; r: Rect; selected: bool) {.closure.}
      ## ckCustom: draws the cell in `r` (`fill`, `text`, `image`...)
  CellStyle* = object
    ## The look of one cell (`grid`'s `style`): colors with alpha 0 are the
    ## grid's own.
    fg*, bg*: Color        ## text and background colors
    bold*: bool            ## bold text
  GridEvent* = object
    ## What happened in a `grid` this frame.
    selChanged*: bool      ## `sel` moved
    activated*: bool       ## double click or Enter on a row
    sorted*: bool          ## a header was clicked: sort by `sortColumn`
    sortColumn*: int       ## the column to sort by (`sorted`)
    sortDescending*: bool  ## largest / last first (`sorted`)
    edited*: bool          ## a cell edit was committed: `row`, `col`, `text`
    rightClicked*: bool    ## right click or long press on `row`
    row*, col*: int        ## the cell the event is about
    text*: string          ## the cell's new text (`edited`)
    curCol*: int           ## the current cell's column, every frame (its row: `sel`)
    hot*: int              ## the row under the mouse, -1 if none (not fingers)
    dragStarted*: bool     ## a drag began on `row`: call `startDrag` to carry it
    dropOver*: int         ## a drag is over this row (one `dropOk` takes), else -1
    dropped*: bool         ## something was dropped on `row` (-1: on the empty part)
    toggled*: bool         ## a check box cell was flipped (`edited` too: `text` "1" / "0")
    clicked*: bool         ## a button or link cell was clicked: `row`, `col`
    cells*: tuple[top, left, bottom, right: int]
      ## (0.99.35, `cellRange`) the cells chosen: from the anchor to the current cell, every frame
    copied*: bool          ## (0.99.35, `cellRange`) Ctrl+C put the cells chosen on the clipboard (TSV)
    pasted*: bool          ## (0.99.49, `cellRange`) Ctrl+V: `text` what the clipboard has, for the cells
                           ## from `row`, `col` on (`pastedCells` cuts it into them)

  GridBand* = object
    ## (0.99.49, `retroui/tableview`'s) A row of a `grid` that is a group's head, over all the columns.
    title*: string         ## what its rows have in common
    level*: int            ## how deep it is in other groups
    count*: int            ## its rows
    closed*: bool          ## its rows are not shown
    totals*: seq[string]   ## its totals, one for each column ("": none)

  GridExtra* = object
    ## (0.99.49, `retroui/tableview`'s) What a `grid` that shows a view of the rows needs besides, and
    ## what it says back.
    bandOf*: proc (row: int): ptr GridBand {.nimcall.}   ## the group's head row `row` is, nil: a row
    headOf*: proc (row: int): int {.nimcall.}            ## the group's head over row `row`, -1: none
    sortOf*: proc (col: int): int {.nimcall.}
      ## the column's place in the order the rows are in: 1 the first, -1 the first and largest first,
      ## 0 none
    markOf*: proc (col: int): bool {.nimcall.}           ## some of its values are left out
    menus*: bool           ## each header has a button of its own: `menu`
    bandHit*: int          ## (back) this group's head was clicked, or a key pressed on it: -1 none
    bandSet*: int          ## (back) by a key: 1 to be opened, 2 to be closed, 0 the other way
    menu*: int             ## (back) this header's button was pressed, -1 none
    headMenu*: int         ## (back) a right click or a held finger on this header, -1 none
    headRect*: Rect        ## (back) ... where it is
    also*: bool            ## (back) `sorted` with Ctrl or Shift held: this column after the others
    movedFrom*, movedTo*: int   ## (back) a header dragged to another place, -1 none

proc column*(title: string; width = 100; align = alLeft;
             editable = false; kind = ckText; choices: openArray[string] = []): Column =
  ## A column of text (or of `kind`); the others below are short cuts.
  Column(title: title, width: width, align: align, editable: editable, kind: kind,
         choices: @choices)

proc numberColumn*(title: string; width = 90; editable = false): Column =
  ## Numbers, right aligned.
  column(title, width, alRight, editable, ckNumber)
proc checkColumn*(title: string; width = 40; editable = true): Column =
  ## Check boxes; a click flips them.
  column(title, width, alCenter, editable, ckCheck)
proc colorColumn*(title: string; width = 34): Column =
  ## Blocks of color (status lights).
  column(title, width, alCenter, false, ckColor)
proc progressColumn*(title: string; width = 100): Column =
  ## Progress bars ("0.62" or "62%").
  column(title, width, alLeft, false, ckProgress)
proc choiceColumn*(title: string; choices: openArray[string]; width = 120;
                   editable = true): Column =
  ## Text picked from `choices` in a drop-down list.
  column(title, width, alLeft, editable, ckChoice, choices)
proc buttonColumn*(title: string; width = 80): Column =
  ## Push buttons showing the text; a click is `clicked`.
  column(title, width, alCenter, false, ckButton)
proc linkColumn*(title: string; width = 100): Column =
  ## Links (blue underlined text); a click is `clicked`.
  column(title, width, alLeft, false, ckLink)
proc iconColumn*(title: string; width = 28): Column =
  ## Icons: the text is a pixel icon ("Sheet", "pxSheet" or `pxSheet`
  ## itself) or an icon-font glyph.
  column(title, width, alCenter, false, ckIcon)

proc iconOfName(s: string): string =
  ## A pixel icon's name ("Sheet", "pxSheet") as its character; anything
  ## else as it is.
  if isPixelIcon(s): return s
  let n = if s.startsWith("px"): s[2 .. ^1] else: s
  let k = pixelIconNames.find(n)
  if k >= 0: pixelIconChar(k) else: s
proc customColumn*(title: string; width: int;
                   paint: proc (row: int; r: Rect; selected: bool)): Column =
  ## Cells drawn by `paint` (a sparkline, a rating, a gauge...).
  result = column(title, width, alLeft, false, ckCustom)
  result.paint = paint

proc cellStyle*(fg = Color(); bg = Color(); bold = false): CellStyle =
  ## A cell's look for `grid`'s `style` (a color left out is the grid's).
  CellStyle(fg: fg, bg: bg, bold: bold)

proc isChecked*(s: string): bool =
  ## How a check box cell reads its text.
  let t = s.strip.toLowerAscii
  t in ["1", "true", "yes", "x", "on", "checked", "y"]

proc namedColor*(s: string): Color =
  ## "#RRGGBB", "#RGB" or a 3.1 palette name ("green", "red", "navy",
  ## "orange"...); alpha 0 when it is none.
  let t = s.strip.toLowerAscii
  if t.len == 0: return
  if t[0] == '#':
    try:
      if t.len == 7:
        return color(uint8(parseHexInt(t[1..2])), uint8(parseHexInt(t[3..4])),
                     uint8(parseHexInt(t[5..6])))
      if t.len == 4:
        return color(uint8(parseHexInt(t[1..1]) * 17), uint8(parseHexInt(t[2..2]) * 17),
                     uint8(parseHexInt(t[3..3]) * 17))
    except ValueError: discard
    return
  case t
  of "black": color(0, 0, 0)
  of "white": color(255, 255, 255)
  of "gray", "grey": color(128, 128, 128)
  of "silver", "lightgray": color(192, 192, 192)
  of "red": color(255, 0, 0)
  of "maroon", "darkred": color(128, 0, 0)
  of "green", "lime": color(0, 220, 0)
  of "darkgreen": color(0, 128, 0)
  of "blue": color(0, 0, 255)
  of "navy": color(0, 0, 128)
  of "yellow": color(255, 255, 0)
  of "olive": color(128, 128, 0)
  of "orange": color(255, 128, 64)
  of "aqua", "cyan": color(0, 255, 255)
  of "teal": color(0, 128, 128)
  of "fuchsia", "magenta", "pink": color(255, 0, 255)
  of "purple": color(128, 0, 128)
  else: Color()

var
  resizing: tuple[id: Id; col, grab: int]
  headDrag: tuple[id: Id; col, x: int; on: bool]   # (0.99.49: a header on its way to another place)
  headInto: int                                    # (... before this column)
  stuck: tuple[id: Id; row: int; r: Rect]          # (0.99.49: a group's head kept at the top)
  comboPanned: bool          ## a finger scrolled a comboEdit's list: no pick on release

proc alignedText(r: Rect; s: string; a: Align; c: Color; bold = false) =
  # text wider than its cell ends in "...", as in the lists of Windows
  # (the text itself drawn when it fits: no copy of it every frame)
  template at(tw: int): int =
    (case a
     of alLeft: r.x + dp(4)                  # (0.99.47: at 200 % two columns' words touched)
     of alCenter: r.x + (r.w - tw) div 2
     of alRight: r.x + r.w - dp(5) - tw)
  let tw = textWidth(s, bold)
  if tw > r.w - dp(9) and r.w > dp(16):
    # (0.99.21: cut where it is kept -- a long cell of a grid drawn every frame was cut again)
    let cut = ellipsizeKept(s, r.w - dp(9), TextStyle(bold: bold))
    text(at(textWidth(cut[], bold)), r.y + (r.h - FontH) div 2, cut[], c, bold)
  else:
    text(at(tw), r.y + (r.h - FontH) div 2, s, c, bold)

var pendingEdit: tuple[on: bool; row, col, selectTo: int]

var press: tuple[id: Id; row, x, y, top: int; band: bool]
var listSweep: tuple[id: Id; on: bool; row: int]   ## (0.99.49: a check list's, a grid's check column dragged down)
var sweepCol: int                                  ## (... the grid's column)
var bandBase: seq[bool]     ## the selection when a Ctrl + selection rectangle began
  ## Where the mouse went down in a list: a drag from an item starts a drag
  ## and drop, from the empty part a selection rectangle.

proc gridEdit*(row, col: int; selectTo = -1) =
  ## Open the editor on cell `row`, `col` of the next grid drawn (a
  ## "Rename" command, say). `selectTo`: select only the text before it
  ## (a file name without its extension); -1 selects all.
  pendingEdit = (true, row, col, selectTo)

proc clearMarks(marked: var seq[bool]) =
  for m in marked.mitems: m = false

proc markRange(marked: var seq[bool]; a, b: int; keep: bool) =
  ## Marks the items `a` to `b` (either order), unmarking the others
  ## unless `keep`.
  if not keep: clearMarks(marked)
  for i in min(a, b) .. max(a, b):
    if i >= 0 and i < marked.len: marked[i] = true

proc anyMarked(marked: seq[bool]): bool =
  for m in marked:
    if m: return true

proc typeAhead(ex: var WState; count: int; sel: int;
               name: proc (i: int): string): int =
  ## The item whose name starts with what was typed in the last second.
  result = -1
  if ui.typed.len == 0 or count == 0: return
  if ui.now - ex.aux > 1000: ex.buf.setLen(0)
  ex.aux = ui.now
  let again = ex.buf.len > 0 and ex.buf == ui.typed   # same letter: next one
  if not again: ex.buf.add ui.typed
  let q = unicode.toLower(if again: ui.typed else: ex.buf)
  ui.typed.setLen(0)
  let cur = clamp(sel, -1, count - 1)       # (the app's `sel` may be anything)
  let start = if again or ex.buf.len == 1: cur + 1 else: max(0, cur)
  for k in 0 ..< count:
    let i = (start + k) mod count
    if unicode.toLower(name(i)).startsWith(q): result = i; return

proc listSelect(marked: ptr seq[bool]; sel: var int; ex: var WState; row: int;
                ctrl, shift, toggle: bool): bool =
  ## Selection rules shared by the grid and the icon view: a plain click
  ## selects one item, Ctrl toggles, Shift selects a range; `toggle`
  ## (check box, touch selection mode) flips just this item.
  if marked == nil:
    if sel != row:
      sel = row
      return true
    return false
  if toggle or ctrl:
    marked[][row] = not marked[][row]
    ex.caret = row
  elif shift:
    markRange(marked[], ex.caret, row, false)
  else:
    markRange(marked[], row, row, false)
    ex.caret = row
  sel = row
  true

proc gridCellId(id: Id; row, col: int): Id {.inline.} =
  ## (the id of a cell of the grid `id`, for screen readers)
  accessSubId(id, 0x40000000 + ((row * 256 + col) and 0x3FFFFFFF))

proc badgeDotsW*(n: int): int =
  ## How wide `badgeDots` draws `n` dots.
  if n <= 0: 0 else: dp(9) + (n - 1) * dp(5)

proc badgeDots*(x, cy: int; colors: openArray[Color]; ring: Color) =
  ## Colour dots in a row from `x`, centered on `cy`, each over the one before with a `ring` round
  ## it -- as the Finder shows a file's tags (`grid`'s `badges`; the file list's icons, at a corner).
  let r = float(dp(9)) / 2
  for i, c in colors:
    let cx = float(x + i * dp(5)) + r
    disc(cx, float(cy), r + max(1.0, float(dp(1))), ring)
    disc(cx, float(cy), r, c)

var
  gridCols: seq[Column]   # (a frame's grids' columns, scaled: kept, nothing made anew each frame)
  gridCell: string        # (the text of the cell drawn, `cell(row, col, into)`'s buffer)
  gridKey: string         # (its drop-down list's key)

proc firstColumn(cell: proc (row, col: int): string;
                 cellTo: proc (row, col: int; into: var string)): proc (i: int): string =
  ## (the first column's text, for typing ahead: made apart, so a grid captures nothing a frame)
  if cellTo != nil: (proc (i: int): string = cellTo(i, 0, result)) else: (proc (i: int): string = cell(i, 0))

proc gridImpl(colsIn: var seq[Column]; rows: int; cell: proc (row, col: int): string;
              sel: var int; marked: ptr seq[bool]; height, w, sortColumn: int;
              sortDescending, enabled: bool; icon: proc (row: int): Icon;
              typeToEdit, tapActivates, checkboxes: bool;
              dragRows = false; dropOk: proc (row: int): bool = nil;
              styleOf: proc (row, col: int): CellStyle = nil; rowHeaders = false;
              footer: proc (col: int): string = nil;
              editText: proc (row, col: int): string = nil;
              badges: proc (row: int): seq[Color] = nil;
              cellTo: proc (row, col: int; into: var string) = nil;
              frozen = 0; cellRange = false; extra: ptr GridExtra = nil): GridEvent =
  if extra != nil:
    extra.bandHit = -1
    extra.bandSet = 0
    extra.menu = -1
    extra.headMenu = -1
    extra.also = false
    extra.movedFrom = -1
    extra.movedTo = -1
  template bandAt(ri: int): ptr GridBand = (if extra != nil and extra.bandOf != nil: extra.bandOf(ri) else: nil)
  # column widths are design pixels: scaled to the screen here, and a
  # column resized by dragging is stored back unscaled
  var cols = move(gridCols)
  cols.setLen(colsIn.len)
  for i in 0 ..< colsIn.len: cols[i] = colsIn[i]
  for c in cols.mitems: c.width = dp(c.width)
  defer:
    for i in 0 ..< min(cols.len, colsIn.len):
      if cols[i].width != dp(colsIn[i].width):
        colsIn[i].width = max(16, int(float(cols[i].width) / max(0.1, ui.k) + 0.5))
    gridCols = move(cols)
  template cellOf(ri, ci: int): string =
    (if cellTo != nil: (var s = ""; cellTo(ri, ci, s); s) else: cell(ri, ci))
  result.sortColumn = -1
  result.row = -1
  result.hot = -1
  result.dropOver = -1
  let rowH = ItemH + 2
  let hdrH = ItemH + 4
  # a totals row comes on top of the `height` rows asked for
  let footH = if footer != nil: rowH + 1 else: 0
  let h = if height < 0: fillH() else: hdrH + height * rowH + footH + 2
  let r = place(if w > 0: w else: 0, h, fill = w <= 0)
  let id = idOf(sel, "grid")
  var st = state(id)
  var ex = state(id + 23)          # caret: range anchor; anchor: last sel + 1
  var rng = state(id + 27)         # (0.99.35, `cellRange`) caret, anchor: the anchor cell; aux: 1 set
  if marked != nil and marked[].len != rows: marked[].setLen(rows)
  # the record indicator column (the current row's arrow), then the check
  # boxes of `checkboxes`, then the columns; a totals row at the bottom
  let rhW = if rowHeaders: dp(16) else: 0
  let boxW = rhW + (if checkboxes: (if fingers(): dp(28) else: dp(18)) else: 0)
  # (0.99.49: the first column's words in from the chosen row's rounded end)
  let padL = if glassLook() and boxW == 0: (if lumenLook(): dp(10) else: dp(7)) else: 0
  let iconW = if icon != nil: max(20, ItemH + 2) else: 0
  var totalW = boxW
  for c in cols: totalW += c.width
  var vBar, hBar = false
  for _ in 0 .. 1:
    let aw = r.w - 2 - (if vBar: barRoom() else: 0)
    let ah = r.h - 2 - (if hBar: barRoom() else: 0)
    hBar = totalW > aw
    vBar = rows * rowH > max(1, ah - hdrH - footH)
  let area = rect(r.x + 1, r.y + 1, r.w - 2 - (if vBar: barRoom() else: 0),
                  r.h - 2 - (if hBar: barRoom() else: 0))
  let viewH = max(1, area.h - hdrH - footH)
  let vis = max(1, viewH div rowH)
  # the rows scroll by the pixel (`oy`), smoothly (see `scrollTo`)
  let maxOy = max(0, rows * rowH - viewH)
  let maxX = max(0, totalW - area.w)
  let sxId = id + 26                         # (the sideways scroller)
  var oy = clamp(st.scrollY, 0, maxOy)
  var sx = clamp(st.scrollX, 0, maxX)
  # (0.99.49: in the newer looks the bars are within the table's frame, the one down under its header)
  let vLane = viewBar(r, before = (if glassLook(): hdrH else: 0), after = (if hBar: SbW - 1 else: 0))
  let hLane = viewBar(r, vert = false, after = (if vBar: SbW - 1 else: 0))
  if vBar:
    scrollBarFor(id + 9, id, vLane, true, oy, maxOy, max(rowH, viewH - rowH), rowH, enabled,
                 paint = not glassLook())
  if hBar:
    scrollBarFor(id + 15, sxId, hLane, false, sx, maxX, max(10, area.w - 20), dp(20), enabled,
                 paint = not glassLook())
  var top = oy div rowH                      # the first row (partly) in view
  let body = rect(area.x, area.y + hdrH, area.w, area.h - hdrH - footH)
  if sortColumn >= 0:
    st.aux = sortColumn + 1
    st.aux2 = ord(sortDescending)
  let hit = interact(id, body, enabled = enabled)
  if hit.focused: focusFrame(r)
  var curCol = clamp(st.caret, 0, max(0, cols.high))
  # (what an edit starts with: the cell's text, or `editText`'s -- a
  # spreadsheet's formula where the cell shows its value)
  template editOf(row, col: int): string =
    (if editText != nil: editText(row, col) else: cellOf(row, col))
  let editId = id + 21
  gridKey.setLen(0)
  gridKey.add "grid-choice:"
  gridKey.addInt int64(id)                   # (an Id is a uint32: past a page's 32-bit int)
  template choiceKey: string = gridKey
  template textEditable(c: int): bool =
    cols[c].editable and cols[c].kind in {ckText, ckNumber}
  template rowY(ri: int): int = body.y + (ri) * rowH - oy
  template rowAt(py: int): int = (py - body.y + oy) div rowH
  template cellRectOf(ri, ci: int): Rect =
    block:
      var cxx = x0 + pin(ci)
      for k in 0 ..< ci: cxx += cols[k].width
      rect(cxx, rowY(ri), cols[ci].width, rowH)
  template toggle(ri, ci: int) =
    result.edited = true
    result.toggled = true
    result.row = ri
    result.col = ci
    result.text = if isChecked(cellOf(ri, ci)): "0" else: "1"
  template openChoices(ri, ci: int) =
    let cr = cellRectOf(ri, ci)
    var es = state(id + 25)
    es.caret = ri
    es.anchor = ci
    state(id + 25) = es
    openPopupMenu(choiceKey, cr.x, cr.y + cr.h)
  var editing = st.anchor == 1
  var nsel = sel
  var follow = ex.anchor != sel + 1          # moved by the app: show it
  let appMoved = follow                      # (at once; moved here: it glides)
  let x0 = area.x - sx + boxW                # where the first column starts
  # (0.99.35: `frozen` columns at the left stay put scrolled sideways -- the check boxes and the
  # record indicator with them --, the others scroll under them, a line between)
  let nFrozen = clamp(frozen, 0, cols.len)
  var frozenW = 0
  for i in 0 ..< nFrozen: frozenW += cols[i].width
  let sx0 = sx                               # (the scroll `x0` was placed at)
  template pin(i: int): int = (if i < nFrozen: sx0 else: 0)
  let boxX = if nFrozen > 0: area.x else: area.x - sx     # (the check boxes' column)
  let scrolledArea = if nFrozen > 0: rect(area.x + boxW + frozenW, area.y,
                                          max(0, area.w - boxW - frozenW), area.h)
                     else: area
  template clipOf(i: int): Rect = (if i < nFrozen: area else: scrolledArea)
  template commit() =
    result.edited = true
    result.row = sel
    result.col = curCol
    result.text = st.buf
    st.anchor = 0
    editing = false
  template startEdit(initial: string; selectAll: bool; upTo = -1) =
    if cols.len > 0 and sel >= 0 and sel < rows:
      st.anchor = 1
      st.buf = initial
      editing = true
      ui.focus = editId
      var es = state(editId)
      es.caret = if upTo >= 0: min(upTo, initial.len) else: initial.len
      es.anchor = if selectAll or upTo >= 0: 0 else: initial.len
      es.aux = 1
      state(editId) = es
  if pendingEdit.on and pendingEdit.row in 0 ..< rows and
     pendingEdit.col in 0 ..< cols.len:
    pendingEdit.on = false
    sel = pendingEdit.row
    nsel = sel
    curCol = pendingEdit.col
    follow = true
    if cols[curCol].kind in {ckText, ckNumber}:
      startEdit(editOf(sel, curCol), true, pendingEdit.selectTo)
  # headers: click sorts, edge drag resizes
  let headBtnW = dp(if fingers(): 26 else: 15)     # (a header's own button, `tableview`)
  var hdrHit = -1
  if enabled and canInput():
    var x = x0
    for i in 0 ..< cols.len:
      let hr = intersect(rect(x + pin(i), area.y, cols[i].width, hdrH), clipOf(i))
      if takePressIn(hr):
        ui.active = id + 40 + i.uint32
      if ui.active == id + 40 + i.uint32 and ui.released and mouseIn(hr):
        hdrHit = i
      x += cols[i].width
    # (the edges after the headers: on top of them, a press on one is its -- 0.99.3)
    x = x0
    for i in 0 ..< cols.len:
      let edge = intersect(rect(x + pin(i) + cols[i].width - dp(3), area.y, dp(6), hdrH), clipOf(i))
      if mouseIn(edge) and resizing.id == 0: ui.cursor = curSizeWE
      if takePressIn(edge):
        if ui.clicks >= 2:
          # (0.99.49: two clicks on it: the column as wide as its title and the words of the rows in view)
          var wide = textWidth((if translating(): tr(cols[i].title) else: cols[i].title)) + dp(12) +
                     (if extra != nil and extra.menus: dp(16) else: 0)
          if cols[i].kind in {ckText, ckNumber, ckChoice, ckLink}:
            for ri in top ..< min(rows, top + vis + 2):
              if bandAt(ri) != nil: continue
              let bold = styleOf != nil and styleOf(ri, i).bold
              wide = max(wide, textWidth(cellOf(ri, i), bold) + dp(12) + (if i == 0: iconW else: 0))
          # (0.99.51: with the first and the last one's own margins)
          if i == 0: wide += padL
          if i == cols.high and glassLook(): wide += dp(6)
          cols[i].width = clamp(wide, dp(24), max(dp(24), area.w))
          resizing.id = 0
        else:
          resizing = (id, i, ui.mx - (x + cols[i].width))
        ui.active = id + 30
        ui.dragsActive = true
      x += cols[i].width
    if extra != nil:
      # (0.99.49, `tableview`: the header's own button, its menu, the header dragged to another place)
      x = x0
      for i in 0 ..< cols.len:
        let hr = intersect(rect(x + pin(i), area.y, cols[i].width, hdrH), clipOf(i))
        if extra.menus and cols[i].width >= dp(48):
          let b = intersect(rect(hr.x + hr.w - headBtnW - dp(3), area.y, headBtnW, hdrH), clipOf(i))
          if takePressIn(b):
            ui.active = id + 31
            extra.menu = i
            extra.headRect = hr
        if ui.rpressed and mouseIn(hr):
          extra.headMenu = i
          extra.headRect = hr
        x += cols[i].width
      if ui.active == id + 31: hdrHit = -1
      for i in 0 ..< cols.len:
        if ui.active == id + 40 + i.uint32:
          if ui.pressed: headDrag = (id, i, ui.mx, false)
          if headDrag.id == id and headDrag.col == i and not headDrag.on and abs(ui.mx - headDrag.x) > dp(8):
            headDrag.on = true
            ui.dragsActive = true
      if headDrag.id == id and headDrag.on:
        hdrHit = -1
        # (between which columns it is; a frozen one stays among the frozen)
        let from0 = headDrag.col
        var to = 0
        x = x0
        for i in 0 ..< cols.len:
          if ui.mx > x + pin(i) + cols[i].width div 2: to = i + 1
          x += cols[i].width
        to = if from0 < nFrozen: clamp(to, 0, nFrozen) else: clamp(to, nFrozen, cols.len)
        headInto = to
        if ui.mouseDown: ui.cursor = curMove
        elif ui.released:
          let into = if to > from0: to - 1 else: to
          if into != from0:
            extra.movedFrom = from0
            extra.movedTo = into
      if not ui.mouseDown: headDrag.id = 0
  if resizing.id == id:
    if ui.mouseDown:
      ui.cursor = curSizeWE
      var left = x0 + pin(resizing.col)
      for i in 0 ..< resizing.col: left += cols[i].width
      cols[resizing.col].width = max(16, ui.mx - resizing.grab - left)
    else:
      resizing.id = 0
  if hdrHit >= 0:
    if st.aux == hdrHit + 1: st.aux2 = 1 - st.aux2
    else:
      st.aux = hdrHit + 1
      st.aux2 = 0
    result.sorted = true
    result.sortColumn = hdrHit
    result.sortDescending = st.aux2 == 1
    if extra != nil: extra.also = ui.mods * {ShiftPressed, CtrlPressed} != {}
  # body
  template colAt(px: int): int =
    var at = max(0, cols.high)
    var x = x0
    for i in 0 ..< cols.len:
      if (i < nFrozen or px >= scrolledArea.x) and px < x + pin(i) + cols[i].width:
        at = i
        break
      x += cols[i].width
    at
  let shift = ShiftPressed in ui.mods
  let ctrl = CtrlPressed in ui.mods     # (a Mac's Cmd: its driver reports it as Ctrl)
  if enabled and canInput():
    scrollWheel(sxId, sx, maxX, r, 3 * rowH, sideways = true)
    scrollWheel(id, oy, maxOy, r, 3 * rowH)
    scrollPanXY(id, oy, maxOy, sxId, sx, maxX, r)
    top = oy div rowH
    if tapped(id, hit):
      let ri = if extra != nil and stuck.id == id and mouseIn(stuck.r): stuck.row else: rowAt(ui.my)
      let ci = colAt(ui.mx)
      let onBox = checkboxes and ui.mx < boxX + boxW
      if not finger():
        press = (id, (if ri < rows: ri else: -1), ui.mx, ui.my, oy, false)
        if ri >= rows and marked != nil and not ctrl and not shift and anyMarked(marked[]):
          clearMarks(marked[])                       # a click below the rows
          result.selChanged = true
      # cells that act: a check box flips, a button or a link is clicked,
      # a drop-down cell of the current row opens its list
      let onBand = ri < rows and bandAt(ri) != nil
      if onBand and extra != nil: extra.bandHit = ri
      let onCell = ri < rows and not onBox and not onBand and ui.mx >= x0 + pin(0) and cols.len > 0
      let actsCell = onCell and cols[ci].kind in {ckCheck, ckButton, ckLink}
      if onCell and cols[ci].kind == ckCheck and cols[ci].editable and
         not (ui.clicks >= 2 and not finger()):
        toggle(ri, ci)
        if not finger():
          listSweep = (id, result.text == "1", ri)
          sweepCol = ci
      elif onCell and cols[ci].kind in {ckButton, ckLink}:
        result.clicked = true
        result.row = ri
        result.col = ci
      elif onCell and cols[ci].kind == ckChoice and cols[ci].editable and
           ri == sel and ci == curCol and cols[ci].choices.len > 0:
        openChoices(ri, ci)
      if editing and ri == sel and ci == curCol:
        ui.focus = editId          # a click into the open editor
        ui.active = editId
      elif ri < rows:
        if editing: commit()
        let selecting = marked != nil and
                        (onBox or (finger() and (checkboxes or anyMarked(marked[]))))
        if marked != nil and marked[][ri] and not ctrl and not shift and
           not selecting and not finger():
          # a click on a selected row keeps the selection (it may be dragged)
          nsel = ri
          ex.caret = ri
        elif listSelect(marked, nsel, ex, ri, ctrl and not finger(),
                        shift and not finger(), selecting):
          result.selChanged = true
        if cellRange and not (shift and rng.aux == 1):
          rng.caret = ri          # (the anchor of the cells chosen: Shift+click keeps it)
          rng.anchor = ci
          rng.aux = 1
        curCol = ci
        if not selecting and not actsCell and not onBand:
          if ui.clicks >= 2 or (finger() and tapActivates):
            if ui.clicks >= 2 and typeToEdit and cols.len > 0 and
               textEditable(curCol):
              sel = nsel
              startEdit(editOf(nsel, curCol), true)
            elif ui.clicks >= 2 and cols.len > 0 and cols[curCol].kind == ckChoice and
                 cols[curCol].editable and cols[curCol].choices.len > 0:
              sel = nsel
              openChoices(nsel, curCol)
            else:
              result.activated = true
              result.row = ri
              markDouble(id)
              # a tap that opens leaves nothing selected (else the next tap
              # would only add to a selection, as in touch selection mode)
              if finger() and tapActivates and marked != nil: clearMarks(marked[])
    if listSweep.id == id:
      # (0.99.49: a check box pressed and the mouse dragged on down its column: each row it comes to
      # takes what the first did, one `toggled` a frame)
      if not ui.mouseDown and listSweep.row == clamp(rowAt(ui.my), 0, max(0, rows - 1)) or rows == 0: listSweep.id = 0
      elif not result.edited:
        press.id = 0
        let to = clamp(rowAt(ui.my), 0, rows - 1)
        listSweep.row = clamp(listSweep.row, 0, rows - 1)      # (0.99.52: rows gone meanwhile, the one it was on)
        while listSweep.row != to:
          listSweep.row += (if to > listSweep.row: 1 else: -1)
          if bandAt(listSweep.row) == nil and isChecked(cellOf(listSweep.row, sweepCol)) != listSweep.on:
            toggle(listSweep.row, sweepCol)
            nsel = listSweep.row
            break
        if listSweep.row != to: ui.redraw = true
        if not ui.mouseDown and listSweep.row == to: listSweep.id = 0
    # a click on a selected row that did not become a drag: just that row
    if press.id == id and press.row >= rows: press.id = 0   # the rows changed meanwhile
    if press.id == id and ui.released and not press.band and press.row >= 0 and
       press.row < rows and marked != nil and not ctrl and not shift and
       marked[][press.row]:
      var others = false
      for k, m in marked[]:
        if m and k != press.row: others = true
      if others:
        markRange(marked[], press.row, press.row, false)
        result.selChanged = true
    # the mouse dragged from where it went down: a drag and drop from a
    # row, a selection rectangle from the empty part
    if press.id == id and ui.mouseDown and ui.active == id and not editing:
      if abs(ui.mx - press.x) + abs(ui.my - press.y) > dp(6) or press.band:
        if press.row >= 0:
          if dragRows:
            result.dragStarted = true
            result.row = press.row
            press.id = 0
          elif cellRange and rows > 0:
            # (0.99.35: dragged across the cells: those from where it went down chosen, scrolled on
            # near an edge)
            nsel = clamp(rowAt(ui.my), 0, rows - 1)
            curCol = colAt(ui.mx)
            if ui.my < body.y + rowH div 2 and oy > 0:
              scrollStop(id)
              oy = max(0, oy - max(2, rowH div 3))
              wakeIn(16)
            elif ui.my > body.y + body.h - rowH div 2 and oy < maxOy:
              scrollStop(id)
              oy = min(maxOy, oy + max(2, rowH div 3))
              wakeIn(16)
          else: press.id = 0
        elif marked != nil:
          if not press.band: bandBase = marked[]
          press.band = true
          let a = press.y - body.y + press.top
          let b = ui.my - body.y + oy
          let r0 = clamp(min(a, b) div rowH, 0, max(0, rows - 1))
          let r1 = clamp(max(a, b) div rowH, 0, max(0, rows - 1))
          if ctrl and bandBase.len == marked[].len: marked[] = bandBase
          else: clearMarks(marked[])
          if rows > 0 and min(a, b) < rows * rowH:
            markRange(marked[], r0, r1, true)
          result.selChanged = true
          # near an edge: it scrolls on, a little each frame
          if ui.my < body.y + rowH div 2 and oy > 0:
            scrollStop(id)
            oy = max(0, oy - max(2, rowH div 3))
            wakeIn(16)
          elif ui.my > body.y + body.h - rowH div 2 and oy < maxOy:
            scrollStop(id)
            oy = min(maxOy, oy + max(2, rowH div 3))
            wakeIn(16)
    if press.id == id and not ui.mouseDown: press.id = 0
    # a drag and drop over the grid: on a row that takes it, or the rest
    if dragging() and mouseIn(body):
      if ui.my < body.y + rowH div 2 and oy > 0:
        scrollStop(id)
        oy = max(0, oy - max(2, rowH div 4))
        wakeIn(16)
      elif ui.my > body.y + body.h - rowH div 2 and oy < maxOy:
        scrollStop(id)
        oy = min(maxOy, oy + max(2, rowH div 4))
        wakeIn(16)
      let ri = rowAt(ui.my)
      if dropOk != nil:
        if ri < rows and dropOk(ri):
          case dropTarget(rect(area.x, rowY(ri), area.w, rowH))
          of dsOver: result.dropOver = ri
          of dsDropped:
            result.dropped = true
            result.row = ri
          else: discard
        elif dropOk(-1):
          case dropTarget(body)
          of dsOver: result.dropOver = -2
          of dsDropped:
            result.dropped = true
            result.row = -1
          else: discard
    elif not ui.mouseDown and canHover() and mouseIn(body) and not editing:
      let ri = rowAt(ui.my)
      if ri < rows: result.hot = ri
    # the menu key: the menu is for the current row (scrolled into view)
    if ui.menuKey and hit.focused and rows > 0:
      let cur = clamp(nsel, 0, rows - 1)
      scrollStop(id)
      oy = clamp(clamp(oy, (cur + 1) * rowH - viewH, cur * rowH), 0, maxOy)
      ui.my = rowY(cur) + rowH div 2
      ui.mx = body.x + min(body.w div 2, dp(60))
    # right click or long press: the row under it (the context menu after
    # the grid shows for it)
    if ui.rpressed and mouseIn(body):
      let ri = rowAt(ui.my)
      if ri < rows:
        if marked != nil and not marked[][ri]: markRange(marked[], ri, ri, false)
        if nsel != ri or marked != nil: result.selChanged = true
        nsel = ri
        ex.caret = ri
        result.rightClicked = true
        result.row = ri
        ui.focus = id
        # a finger held on a row: moving it now drags the row (`lifted`)
        if finger() and dragRows: press = (id, ri, ui.mx, ui.my, oy, false)
    if lifted() and press.id == id and press.row >= 0 and dragRows and not editing:
      result.dragStarted = true
      result.row = press.row
      press.id = 0
  if hit.focused and not ui.touch and typeToEdit and cols.len > 0 and
     textEditable(curCol):
    ui.takesText = true
  if editing: ui.takesEnter = true   # (Enter ends the edit, not a dialog: #9)
  if hit.focused and not editing and canInput() and rows > 0:
    var moved = -1
    # (a drop-down cell opens as every drop-down does: F4, Alt+Down, Enter)
    let onChoice = sel >= 0 and sel < rows and cols.len > 0 and cols[curCol].kind == ckChoice and
                   cols[curCol].editable and cols[curCol].choices.len > 0
    if onChoice: ui.takesEnter = true
    let wasRow = sel
    let wasCol = curCol
    let navKey = ui.key in {KeyUp, KeyDown, KeyPageUp, KeyPageDown, KeyHome, KeyEnd, KeyLeft, KeyRight}
    template cellsNow(): (int, int, int, int) =
      (if rng.aux == 1: (min(rng.caret, sel), min(rng.anchor, curCol), max(rng.caret, sel),
                         max(rng.anchor, curCol))
       else: (sel, curCol, sel, curCol))
    if sel in 0 ..< rows and ui.key in {KeyLeft, KeyRight, KeyEnter, KeySpace, KeyF2, KeyF4} and
       ui.mods * {CtrlPressed, AltPressed, ShiftPressed} == {} and bandAt(sel) != nil:
      # (0.99.49: on a group's head: Left closes it, Right opens it, Enter and Space the other way)
      let towards = if ui.rtl: KeyRight else: KeyLeft
      if ui.key in {KeyLeft, KeyRight}: extra.bandSet = (if ui.key == towards: 2 else: 1)
      if ui.key notin {KeyF2, KeyF4}: extra.bandHit = sel
      ui.key = KeyNone
      ui.typed.setLen(0)
    case wayKey()
    of KeyUp: moved = max(0, sel - 1)
    of KeyDown:
      if AltPressed in ui.mods and onChoice:
        openChoices(sel, curCol)
        ui.keyUsed = true
      else: moved = min(rows - 1, sel + 1)
    of KeyPageUp: moved = max(0, sel - vis + 1)
    of KeyPageDown: moved = min(rows - 1, sel + vis - 1)
    of KeyHome: moved = 0
    of KeyEnd: moved = rows - 1
    of KeyLeft: curCol = max(0, curCol - 1); follow = true; ui.keyUsed = true
    of KeyRight: curCol = min(cols.high, curCol + 1); follow = true; ui.keyUsed = true
    of KeyEnter:
      if AltPressed in ui.mods: discard      # Alt+Enter: properties
      elif onChoice and ui.mods * {CtrlPressed, ShiftPressed} == {}:
        openChoices(sel, curCol)
        ui.keyUsed = true
      else:
        result.activated = true
        result.row = sel
        markDouble(id)
        ui.keyUsed = true
    of KeyF2, KeyF4:
      if sel >= 0 and sel < rows and cols.len > 0 and textEditable(curCol):
        startEdit(editOf(sel, curCol), true)
      elif onChoice:
        openChoices(sel, curCol)
      ui.keyUsed = true
    of KeySpace:
      # Space flips the current check box cell; else it selects the current
      # row, Ctrl+Space flips it
      if sel in 0 ..< rows and cols.len > 0 and cols[curCol].kind == ckCheck and
         cols[curCol].editable:
        toggle(sel, curCol)
        ui.keyUsed = true
      elif sel in 0 ..< rows and cols.len > 0 and cols[curCol].kind in {ckButton, ckLink}:
        result.clicked = true
        result.row = sel
        result.col = curCol
        ui.keyUsed = true
      elif marked != nil and sel in 0 ..< rows and (ctrl or not marked[][sel]):
        marked[][sel] = if ctrl: not marked[][sel] else: true
        result.selChanged = true
        ui.keyUsed = true
    of KeyA:
      if cellRange and ctrl:
        rng.caret = 0
        rng.anchor = 0
        rng.aux = 1
        nsel = rows - 1
        curCol = cols.high
        ui.keyUsed = true
      if marked != nil and ctrl:
        markRange(marked[], 0, rows - 1, false)
        result.selChanged = true
        ui.keyUsed = true
    of KeyC:
      # (0.99.35: the cells chosen copied as text a spreadsheet takes: a tab between cells, a line
      # each row -- tabs and line ends in a cell made spaces)
      if cellRange and ctrl and cols.len > 0:
        let (t0, l0, b0, r0) = cellsNow()
        var tsv = ""
        if shift:
          # (0.99.49: Ctrl+Shift+C: the columns' titles over them)
          for ci in max(0, l0) .. min(cols.high, r0):
            if ci > l0: tsv.add '\t'
            tsv.add(if translating(): tr(cols[ci].title) else: cols[ci].title)
          tsv.add '\n'
        for ri in max(0, t0) .. min(rows - 1, b0):
          if bandAt(ri) != nil: continue
          for ci in max(0, l0) .. min(cols.high, r0):
            if ci > l0: tsv.add '\t'
            for ch in cellOf(ri, ci): tsv.add(if ch in {'\t', '\n', '\r'}: ' ' else: ch)
          tsv.add '\n'
        putClipboardText(tsv)
        result.copied = true
        ui.keyUsed = true
    of KeyV:
      if cellRange and ctrl and not shift and cols.len > 0 and sel in 0 ..< rows:
        # (0.99.49: cells from a spreadsheet, for those from the first one chosen on)
        let (t0, l0, _, _) = cellsNow()
        result.text = getClipboardText()
        result.pasted = result.text.len > 0
        result.row = t0
        result.col = l0
        ui.keyUsed = true
    else: discard
    if cellRange and navKey and ui.keyUsed:
      if shift:
        if rng.aux == 0:
          rng.caret = wasRow
          rng.anchor = wasCol
          rng.aux = 1
      else:
        rng.caret = if moved >= 0: moved else: sel
        rng.anchor = curCol
        rng.aux = 1
    if moved >= 0:
      ui.keyUsed = true
      follow = true
      if marked != nil and not ctrl:
        if shift: markRange(marked[], ex.caret, moved, false)
        else:
          markRange(marked[], moved, moved, false)
          ex.caret = moved
        result.selChanged = true
      nsel = moved
    if ui.typed.len > 0 and not editing:
      if typeToEdit and cols.len > 0 and textEditable(curCol):
        startEdit(ui.typed, false)
        ui.typed.setLen(0)
      elif cols.len > 0:
        let i = typeAhead(ex, rows, sel, firstColumn(cell, cellTo))
        if i >= 0:
          nsel = i
          follow = true
          if marked != nil:
            markRange(marked[], i, i, false)
            ex.caret = i
            result.selChanged = true
  if accessPress != 0 and enabled:
    # (a screen reader picked a row, or a cell of it)
    for ri in top ..< min(rows, top + vis + 2):
      var at = -1
      if accessPress == accessSubId(id, ri): at = curCol
      else:
        for ci in 0 ..< cols.len:
          if accessPress == gridCellId(id, ri, ci): at = ci
      if at >= 0:
        accessPress = 0
        if bandAt(ri) != nil: extra.bandHit = ri
        nsel = ri
        curCol = at
        ui.focus = id
        if marked != nil:
          markRange(marked[], ri, ri, false)
          ex.caret = ri
          result.selChanged = true
        break
    if accessPress != 0 and extra != nil:
      # (... a header: sorted by it; its button)
      for i in 0 ..< cols.len:
        if accessPress == accessSubId(id, 0x3F000000 + i):
          accessPress = 0
          result.sorted = true
          result.sortColumn = i
        elif extra.menus and accessPress == accessSubId(id, 0x3E000000 + i):
          accessPress = 0
          extra.menu = i
          var left = x0
          for k in 0 ..< i: left += cols[k].width
          extra.headRect = rect(left + pin(i), area.y, cols[i].width, hdrH)
  if nsel != sel and nsel >= 0 and nsel < rows:
    sel = nsel
    result.selChanged = true
    follow = true
  if follow and sel >= 0:
    if appMoved and not scrolling(id):
      oy = clamp(clamp(oy, (sel + 1) * rowH - viewH, sel * rowH), 0, maxOy)
    else:
      scrollShow(id, oy, sel * rowH, (sel + 1) * rowH, viewH, maxOy)
    var cx = boxW
    for i in 0 ..< curCol: cx += cols[i].width
    if curCol < cols.len and nFrozen > 0:
      # (a column of the scrolled part shown beside the frozen ones; a frozen one is always seen)
      if curCol >= nFrozen:
        let a = cx - boxW - frozenW
        scrollShow(sxId, sx, a, a + min(cols[curCol].width, scrolledArea.w), scrolledArea.w, maxX)
    elif curCol < cols.len:
      scrollShow(sxId, sx, cx, min(cx + cols[curCol].width, cx + area.w), area.w, maxX)
  scrollTick(id, oy, maxOy)
  scrollTick(sxId, sx, maxX)
  top = oy div rowH
  ex.anchor = sel + 1
  st.caret = curCol
  result.curCol = curCol
  st.scrollY = oy
  st.scrollX = sx
  if cellRange:
    if rng.aux == 0 or rng.caret >= rows or rng.anchor >= cols.len:
      rng.caret = max(0, sel)
      rng.anchor = curCol
      rng.aux = 1
    result.cells = (min(rng.caret, sel), min(rng.anchor, curCol), max(rng.caret, sel),
                    max(rng.anchor, curCol))
    state(id + 27) = rng
  let manyCells = cellRange and (result.cells.top != result.cells.bottom or
                                 result.cells.left != result.cells.right)
  # draw
  let fr = if glassLook(): r else: rect(r.x, r.y, area.w + 2, area.h + 2)   # (3.1's: without the scroll bars)
  let face = beginView(fr, th.field, enabled)
  if glassLook():
    if vBar: scrollBarPaint(id + 9, vLane, true, oy, maxOy, max(rowH, viewH - rowH), enabled)
    if hBar: scrollBarPaint(id + 15, hLane, false, sx, maxX, max(10, area.w - 20), enabled)
  elif vBar and hBar:
    fill(r.x + r.w - SbW, r.y + r.h - SbW, SbW, SbW, th.face)
  pushClip(area)
  if boxW > 0:
    fill(boxX, area.y, boxW, hdrH, th.face)
    hline(boxX, area.y + hdrH - 1, boxW, th.edge)
    vline(boxX + boxW - 1, area.y, hdrH, th.edge)
    if rhW > 0: vline(boxX + rhW - 1, area.y, hdrH, th.edge)
  var x = x0
  # (the newer looks, 0.87: a light band for the header, short hairlines between its titles, no
  # lines down the rows, the chosen row a pill)
  let glass = glassLook()
  let hdrBack = mixColor(th.field, th.fieldText, if themeIsDark(th): 0.08 else: 0.035)
  var manySorts = false
  if extra != nil and extra.sortOf != nil:
    for i in 0 ..< cols.len:
      if abs(extra.sortOf(i)) > 1: manySorts = true
  proc paintBand(g: ptr GridBand; y, x0, rowH, frozenTo, sx0: int; area, clip: Rect; cols: seq[Column];
                 selected, focused, glass, enabled: bool; hdrBack: Color) =
    ## (0.99.49: a group's head: its sign, what its rows have in common, how many, its totals under
    ## their columns)
    let q = rect(area.x, y, area.w, rowH)
    let ink = if selected: (if glass or listStyle.styleOn: selectInk() else: th.selectText) else: th.fieldText
    if glass:
      fill(q, mixColor(th.field, th.fieldText, if themeIsDark(th): 0.05 else: 0.02))
      if selected and enabled: selectFill(q)
      hline(q.x, q.y + q.h - 1, q.w, glassHair())
    else:
      fill(q, if selected: th.select else: th.face)
      if not selected: hline(q.x, q.y, q.w, th.light)
      hline(q.x, q.y + q.h - 1, q.w, th.shadow)
    var x = area.x + dp(6) + g.level * dp(16)
    let cy = y + rowH div 2
    if glass: arrow(x + dp(4), cy, (if g.closed: dRight else: dDown), ink, dp(3))
    else:
      let b = rect(x, cy - dp(4), dp(9), dp(9))
      fill(b, th.field)
      box(b, th.shadow)
      hline(b.x + dp(2), b.y + b.h div 2, b.w - 2 * dp(2), th.fieldText)
      if g.closed: vline(b.x + b.w div 2, b.y + dp(2), b.h - 2 * dp(2), th.fieldText)
    x += dp(15)
    # (its totals first: the title goes as far as the first of them)
    var room = area.x + area.w - dp(8)
    var cx = x0
    for ci in 0 ..< cols.len:
      if ci < g.totals.len and g.totals[ci].len > 0:
        let cr = rect(cx + (if ci < frozenTo: sx0 else: 0), y, cols[ci].width, rowH)
        if cr.x > x + dp(60) and cr.x < area.x + area.w:
          pushClip(intersect(cr, clip))
          alignedText(cr, g.totals[ci], cols[ci].align, ink, true)
          popClip()
          room = min(room, cr.x - dp(4))
      cx += cols[ci].width
    pushClip(intersect(rect(x, y, max(0, room - x), rowH), clip))
    let title = if g.title.len > 0: g.title else: tr("(empty)")
    let n = joinText(g.count, ' ')
    let nw = textWidth(n) + dp(8)
    let shown = ellipsizeKept(title, max(dp(20), room - x - nw), TextStyle(bold: true))
    text(x, y + (rowH - FontH) div 2, shown[], ink, true)
    text(x + textWidth(shown[], true) + dp(8), y + (rowH - FontH) div 2, n, mixColor(ink, th.field, 0.4))
    popClip()
    if focused: dots(rect(q.x + dp(2), q.y + dp(2), q.w - dp(4), q.h - dp(4)), ink)
  # (0.99.49: a header's title and its column's words start and end at the same place -- the title
  # stood 4 to the right --, the first and the last column's in from the chosen row's ends)
  let lastEnd = x0 + (block: (var w = 0; for c in cols: w += c.width; w)) - (if nFrozen == 0: sx else: 0)
  let padR = if glass and lastEnd > area.x + area.w - dp(10): dp(6) else: 0
  template words(i: int; q: Rect; wide: int): Rect =
    # (`wide`: the words' own width -- a cell they only just fit gives up its end's margin, not their
    # last letter. 0.99.51: never its start's: a name cut short, or as long as its cell, stood 7 to the left of
    # the names over it and under it)
    let l = if i == 0: min(padL, max(0, q.w - dp(24))) else: 0
    rect(q.x + l, q.y, q.w - l - (if i == cols.high: min(padR, max(0, q.w - l - dp(9) - wide)) else: 0), q.h)
  if glass:
    let band = rect(area.x, area.y, fr.w - 2, hdrH)
    if vBar:
      popClip()
      viewBand(face, band, hdrBack)
      hline(area.x + area.w, area.y + hdrH - 1, fr.w - 2 - area.w, glassHair())
      pushClip(area)
    else: viewBand(face, band, hdrBack)
  for i in 0 ..< cols.len:
    let hr = rect(x + pin(i), area.y, cols[i].width, hdrH)
    pushClip(clipOf(i))
    let down = ui.active == id + 40 + i.uint32 and ui.mouseDown and mouseIn(hr)
    if glass:
      if down: viewBand(face, intersect(hr, area), mixColor(hdrBack, th.fieldText, 0.06))
      hline(hr.x, hr.y + hr.h - 1, hr.w, glassHair())
      vline(hr.x + hr.w - 1, hr.y + hr.h div 4, hr.h div 2, glassHair())
    else:
      fill(hr, th.face)
      if down:
        hline(hr.x, hr.y, hr.w, th.shadow)
        vline(hr.x, hr.y, hr.h, th.shadow)
      else:
        hline(hr.x, hr.y, hr.w - 1, th.light)
        vline(hr.x, hr.y, hr.h - 1, th.light)
      hline(hr.x, hr.y + hr.h - 1, hr.w, th.shadow)
      vline(hr.x + hr.w - 1, hr.y, hr.h, th.shadow)
    let place = if extra != nil and extra.sortOf != nil: extra.sortOf(i) else: 0
    # (a finger's place for it goes over the title's end: only its lines keep the title away)
    let toolW = if extra != nil and extra.menus and cols[i].width >= dp(48): dp(17) else: 0
    let arrowW = (if extra != nil: (if place != 0: dp(12) else: 0) elif st.aux == i + 1: dp(10) else: 0) + toolW
    pushClip(intersect(rect(hr.x + 1, hr.y, hr.w - 2 - arrowW, hr.h), area))
    # (0.99.17: a column's title drawn as it is unless translated -- `tr` copied it each frame)
    template head(t: string) =
      if glass:
        alignedText(words(i, rect(hr.x, hr.y, hr.w - arrowW, hr.h), textWidth(t)), t, cols[i].align, mixColor(th.fieldText, th.field, 0.3))
      else:
        alignedText(rect(hr.x + (if down: 1 else: 0), hr.y + (if down: 1 else: 0),
                         hr.w - arrowW, hr.h), t, cols[i].align, th.text)
    if translating(): head(tr(cols[i].title)) else: head(cols[i].title)
    popClip()
    if extra != nil:
      if place != 0:
        # (0.99.49: sorted by several: which is first, second ... under its arrow)
        arrow(hr.x + hr.w - toolW - dp(7), hr.y + hr.h div 2 - (if abs(place) > 1 or manySorts: dp(3) else: 0),
              if place < 0: dDown else: dUp, th.text, dp(3))
        if abs(place) > 1 or manySorts:
          let tiny = style(size = 0.6)
          let n = joinText(abs(place), ' ')
          text(hr.x + hr.w - toolW - dp(7) - textWidth(n, tiny) div 4, hr.y + hr.h div 2 + dp(1), n, th.text, tiny)
      if toolW > 0:
        # (its button: three lines, each shorter -- filled and in the accent's color with values left out)
        let on = extra.markOf != nil and extra.markOf(i)
        let bx = hr.x + hr.w - toolW + (toolW - dp(9)) div 2
        let by = hr.y + hr.h div 2
        let q = rect(hr.x + hr.w - toolW, hr.y + dp(2), toolW - dp(3), hr.h - dp(5))
        let ink = if on: (if glass: readsOn(accentColor(), th.field, 3.0) else: th.select)
                  elif mouseIn(q) and canHover(): th.text else: mixColor(th.text, (if glass: th.field else: th.face), 0.45)
        if enabled and hovered(q):
          if glass: roundRect(q, float(dp(3)), hoverColor()) else: box(q, th.shadow)
        for k in 0 .. 2:
          let half = dp(5) - k * dp(2)
          hline(bx + dp(5) - half, by - dp(3) + k * dp(3), 2 * half, ink)
          if on: hline(bx + dp(5) - half, by - dp(3) + k * dp(3) + 1, 2 * half, ink)
    elif st.aux == i + 1:
      arrow(hr.x + hr.w - dp(8), hr.y + hr.h div 2,
            if st.aux2 == 1: dDown else: dUp, th.text, dp(3))
    popClip()
    x += cols[i].width
  if x < area.x + area.w:
    if not glass: fill(x, area.y, area.x + area.w - x, hdrH, th.face)
    hline(x, area.y + hdrH - 1, area.x + area.w - x, if glass: glassHair() else: th.shadow)
  if nFrozen > 0: vline(scrolledArea.x - 1, area.y, hdrH, th.shadow)
  if headDrag.id == id and headDrag.on:
    # (where the header dragged would go)
    var lx = x0
    for i in 0 ..< headInto: lx += cols[i].width
    lx += (if headInto <= nFrozen and nFrozen > 0: sx0 else: 0)
    fill(rect(clamp(lx - 1, area.x, area.x + area.w - 2), area.y, dp(2), hdrH), if glass: accentColor() else: th.select)
  pushClip(body)
  let bodyMark = cmdMark()     # (0.99.4: its rows' commands -- scrolled, their pixels moved)
  let rowW = min(area.w, x - area.x)
  for ri in top ..< min(rows, top + vis + 2):
    let y = rowY(ri)
    let band = bandAt(ri)
    if band != nil:
      paintBand(band, y, x0, rowH, nFrozen, sx0, area, body, cols, ri == sel, ri == sel and hit.focused, glass,
                enabled, hdrBack)
      continue
    # (`cellRange`: the cells chosen shown, not the row)
    let selected = if marked != nil: marked[][ri] else: ri == sel and not cellRange
    if selected:
      if (glass or listStyle.styleOn) and enabled: selectFill(rect(area.x, y, max(rowW, area.w), rowH))
      else: fill(rect(area.x, y, rowW, rowH), if enabled: th.select else: th.gray)
    elif enabled and not editing and hovered(rect(area.x, y, area.w, rowH)):
      if glass: roundRect(rect(area.x + dp(3), y, max(rowW, area.w) - dp(6), rowH),
                          min(pillRadius(), float(rowH) / 2), hoverColor())
      else: fill(rect(area.x, y, rowW, rowH), hoverColor())
    let fg = if selected: (if glass or listStyle.styleOn: selectInk() else: th.selectText)
             elif enabled: th.fieldText else: th.gray
    if rhW > 0:
      # the record indicator: the current row's arrow, a pencil while it is edited
      let hr = rect(boxX, y, rhW, rowH)
      fill(hr, th.face)
      vline(hr.x + hr.w - 1, y, rowH, th.edge)
      hline(hr.x, y + rowH - 1, hr.w, th.edge)
      if ri == sel:
        if editing:
          text(hr.x + (hr.w - textWidth("*", true)) div 2, itemTextY(y), "*", th.text, true)
        else: arrow(hr.x + hr.w div 2, y + rowH div 2, dRight, th.text, 4)
    if boxW > rhW:
      let bs = dp(13)
      checkbox(rect(boxX + rhW + (boxW - rhW - bs) div 2, y + (rowH - bs) div 2,
                    bs, bs), marked != nil and marked[][ri], false, enabled)
    var cx = x0
    for ci in 0 ..< cols.len:
      var cr = rect(cx + pin(ci), y, cols[ci].width, rowH)
      let ca = clipOf(ci)
      if cr.x + cr.w > ca.x and cr.x < ca.x + ca.w:
        let cs = if styleOf != nil: styleOf(ri, ci) else: CellStyle()
        if cs.bg.a != 0 and not selected: fill(rect(cr.x, cr.y, cr.w - 1, cr.h - 1), cs.bg)
        if manyCells and ri in result.cells.top .. result.cells.bottom and
           ci in result.cells.left .. result.cells.right:
          fill(rect(cr.x, cr.y, cr.w - 1, cr.h - 1),
               if enabled: mixColor(th.field, th.select, 0.28) else: mixColor(th.field, th.gray, 0.3))
        # (0.99.47: on a cell's own color, words that read there -- a heat map's in a dark scheme)
        let cfg = if selected: fg elif cs.fg.a != 0: cs.fg elif cs.bg.a != 0: inkOver(cs.bg, fg) else: fg
        pushClip(intersect(rect(cr.x, cr.y, cr.w - 1, cr.h), intersect(body, ca)))
        if ci == 0 and icon != nil:
          let ic = icon(ri)
          let ix = min(padL, max(0, cr.w - iconW))
          if ic.w > 0: image(cr.x + ix + 2, y + (rowH - ic.h) div 2, ic)
          cr.x += iconW
          cr.w -= iconW
        if cellTo != nil:
          gridCell.setLen(0)
          cellTo(ri, ci, gridCell)
        else: gridCell = cell(ri, ci)
        template v: string = gridCell
        # (`badges`: dots at the end of the first column, its text kept clear of them)
        let dots = if ci == 0 and badges != nil: badges(ri) else: @[]
        if dots.len > 0: cr.w -= badgeDotsW(dots.len) + dp(4)
        case cols[ci].kind
        of ckText, ckNumber, ckChoice:
          alignedText((if padL + padR == 0: cr else: words(ci, cr, textWidth(v, cs.bold))), v,
                      cols[ci].align, cfg, cs.bold)
          if cols[ci].kind == ckChoice and cols[ci].editable and ri == sel and
             ci == curCol and hit.focused:
            # the drop-down button of the current cell
            let bw = min(SbW, cr.w div 2)
            let br = rect(cr.x + cr.w - bw - 1, cr.y, bw, cr.h - 1)
            buttonFace(br, false, rounded = false, bevel = 1)
            dropArrow(br.x + br.w div 2, br.y + br.h div 2, size = 3)
        of ckCheck:
          let bs = dp(13)
          let bx = case cols[ci].align
                   of alLeft: cr.x + 4
                   of alRight: cr.x + cr.w - bs - 5
                   of alCenter: cr.x + (cr.w - bs) div 2
          checkbox(rect(bx, y + (rowH - bs) div 2, bs, bs), isChecked(v), false,
                   enabled and cols[ci].editable)
        of ckColor:
          let c = namedColor(v)
          if c.a != 0:
            let b = rect(cr.x + 1, cr.y + 1, cr.w - 3, cr.h - 3)
            fill(b, c)
        of ckProgress:
          var f = 0.0
          let t = v.strip
          try:
            f = if t.endsWith("%"): parseFloat(t[0 ..< ^1]) / 100 else: parseFloat(t)
          except ValueError: f = 0.0
          f = clamp(f, 0.0, 1.0)
          if glass and dots.len == 0:
            # (0.99.49: a slim bar and its figure after it, as `progress`'s in the newer looks)
            let pc = int(f * 100 + 0.5)
            let small = style(size = 0.9)
            let tw = textWidth("100%", small)
            let bh = max(4, dp(5))
            let bar = rect(cr.x + dp(6), cr.y + (cr.h - bh) div 2, max(0, cr.w - tw - dp(18)), bh)
            if bar.w > bh:
              roundRect(bar, float(bh) / 2, withAlpha(fg, 34))
              let dw = int(float(bar.w) * f + 0.5)
              if dw > 0: roundRect(rect(bar.x, bar.y, max(bh, dw), bh), float(bh) / 2,
                                   if cs.fg.a != 0: cs.fg elif selected: fg else: accentColor())
            text(cr.x + cr.w - tw - dp(6), cr.y + (cr.h - lineHeight(small)) div 2, joinText(pc, '%'), cfg, small)
            popClip()
            cx += cols[ci].width
            continue
          let b = rect(cr.x + 3, cr.y + 3, cr.w - 7, cr.h - 7)
          fill(b, th.field)
          box(b, th.edge)
          let done = rect(b.x + 1, b.y + 1, int(float(b.w - 2) * f), b.h - 2)
          fill(done, if cs.fg.a != 0: cs.fg else: th.select)
          # (0.99.38: its figure joined into a text the kit keeps -- each cell made a string a frame)
          let pc = int(f * 100 + 0.5)
          let small = style(size = 0.85)
          let tx = b.x + (b.w - textWidth(joinText(pc, '%'), small)) div 2
          let ty = b.y + (b.h - lineHeight(small)) div 2
          # the figure in two colors, as on a 3.1 gauge: light over the bar
          pushClip(rect(done.x + done.w, b.y, b.x + b.w - done.x - done.w, b.h))
          text(tx, ty, joinText(pc, '%'), th.text, small)
          popClip()
          pushClip(done)
          text(tx, ty, joinText(pc, '%'), th.selectText, small)
          popClip()
        of ckButton:
          let b = rect(cr.x + 2, cr.y + 1, cr.w - 5, cr.h - 3)
          let down = ui.active == id and ui.mouseDown and mouseIn(b) and press.id == id and
                     press.row == ri
          buttonFace(b, down, rounded = false, bevel = 1, hot = enabled and hovered(b))
          let small = style(size = 0.9)
          text(b.x + (b.w - textWidth(v, small)) div 2 + ord(down),
               b.y + (b.h - lineHeight(small)) div 2 + ord(down), v,
               if selected and flatLook() and not down: fg else: th.text, small)   # (its face a veil there)
        of ckLink:
          let lc = if selected: fg elif glass: readsOn(accentColor(), th.field, 4.5)
                   else: readsOn(schemeOr(th.link, color(0, 0, 238)), th.field, 4.5)
          alignedText(cr, v, cols[ci].align, lc, cs.bold)
          let tw = textWidth(v, cs.bold)
          let lx = case cols[ci].align
                   of alLeft: cr.x + dp(4)
                   of alCenter: cr.x + (cr.w - tw) div 2
                   of alRight: cr.x + cr.w - dp(5) - tw
          hline(lx, cr.y + (cr.h - FontH) div 2 + FontAscent + 2, tw, lc)
        of ckCustom:
          if cols[ci].paint != nil: cols[ci].paint(ri, cr, selected)
        of ckIcon:
          if v.len > 0:
            let k = min(cr.h - 2, max(16, FontH + 2))
            image(cr.x + (cr.w - k) div 2, cr.y + (cr.h - k) div 2,
                  glyphIcon(iconOfName(v), cfg, k))
        if dots.len > 0:
          badgeDots(cr.x + cr.w + dp(4), y + rowH div 2, dots,
                    if selected: th.select else: th.field)
        popClip()
      if not glass and cx + pin(ci) + cols[ci].width - 1 >= ca.x:
        vline(cx + pin(ci) + cols[ci].width - 1, y, rowH, th.face)
      cx += cols[ci].width
    if not glass: hline(area.x, y + rowH - 1, rowW, th.face)
    elif not selected: hline(area.x + dp(8), y + rowH - 1, max(rowW, area.w) - dp(16), mixColor(th.field, th.fieldText, 0.07))
    if ri == sel and hit.focused and curCol < cols.len:
      var fx = x0 + pin(curCol)
      for i in 0 ..< curCol: fx += cols[i].width
      pushClip(clipOf(curCol))
      # (0.99.49: in the newer looks inside the chosen row, not over its edge)
      let q = if not glass: rect(fx, y, cols[curCol].width - 1, rowH - 1)
              else: rect(fx + (if curCol == 0: dp(5) else: dp(1)), y + dp(3),
                         cols[curCol].width - (if curCol == 0: dp(6) else: dp(2)), rowH - 2 * dp(3))
      dots(q,
           if selected and not cellRange: th.selectText else: th.fieldText)
      popClip()
    if result.dropOver == ri: dropHighlight(rect(area.x, y, area.w, rowH))
  if nFrozen > 0:
    vline(scrolledArea.x - 1, body.y, body.h, if glass: glassHair() else: th.shadow)
  # (0.99.4, as a panel's: scrolled by the next frame, its rows' pixels are moved and only the strip
  # that came into view drawn -- GPUI Fast's data table's scroll, the kit's way)
  block:
    # (its first column of pixels left out: the frame's shadow runs down it, under the rows)
    # (0.99.49: under a group's head that stays at the top)
    let over = if extra != nil and extra.headOf != nil: rowH else: 0
    let moved = rect(body.x + 1, body.y + over, body.w - 1, max(0, body.h - over))
    var flatC: Color
    noteScrolled(moved, oy, bodyMark, flatUnder(moved, flatC, bodyMark, holes = true), clipRect())
  if stuck.id == id: stuck.id = Id(0)
  if extra != nil and extra.headOf != nil and rows > 0 and oy > 0:
    # (0.99.49: the head of the group whose rows are at the top stays there, pushed up by the next one)
    let first = min(rows - 1, top)
    let at = extra.headOf(first)
    if at >= 0 and (at < first or rowY(at) < body.y):
      var y = body.y
      for ri in first + 1 .. min(rows - 1, first + 1):
        if bandAt(ri) != nil: y = min(y, rowY(ri) - rowH)
      let g = extra.bandOf(at)
      if g != nil:
        paintBand(g, y, x0, rowH, nFrozen, sx0, area, body, cols, at == sel, false, glass, enabled, hdrBack)
        stuck = (id, at, rect(area.x, y, area.w, rowH))
  # the selection rectangle
  if press.id == id and press.band:
    let by = press.y + press.top - oy
    box(rect(min(press.x, ui.mx), min(by, ui.my), abs(ui.mx - press.x) + 1,
             abs(ui.my - by) + 1), th.select)
  popClip()
  if result.dropOver == -2: dropHighlight(body)
  # the totals row
  if footH > 0:
    let fy = area.y + area.h - footH
    if glass:
      viewBand(face, rect(area.x, fy, area.w, footH), hdrBack)
      hline(area.x, fy, area.w, glassHair())
    else:
      fill(rect(area.x, fy, area.w, footH), th.face)
      hline(area.x, fy, area.w, th.edge)
    var fx = x0
    for ci in 0 ..< cols.len:
      let fr = rect(fx + pin(ci), fy + 1, cols[ci].width, rowH)
      if fr.x + fr.w > clipOf(ci).x and fr.x < area.x + area.w:
        pushClip(intersect(rect(fr.x, fr.y, fr.w - 1, fr.h), clipOf(ci)))
        let total = footer(ci)
        alignedText(words(ci, fr, textWidth(total, true)), total, cols[ci].align, th.text, true)
        popClip()
      if not glass and fr.x + fr.w - 1 >= clipOf(ci).x: vline(fr.x + fr.w - 1, fy + 1, rowH, th.shadow)
      fx += cols[ci].width
  popClip()
  endView(face)
  if accessOn:
    # (a table: its headers, the rows in view and their cells; the current
    # cell has the focus)
    accessBegin(arTable, "", fr, id, (if enabled: {} else: {asDisabled}), takesLabel = true)
    var hx = x0
    for i in 0 ..< cols.len:
      accessNode(arColumnHeader, tr(cols[i].title), id = accessSubId(id, 0x3F000000 + i),
                 r = rect(hx + pin(i), area.y, cols[i].width, hdrH))
      if extra != nil and extra.menus and cols[i].width >= dp(48):
        accessNode(arButton, tr("Menu of ") & tr(cols[i].title), id = accessSubId(id, 0x3E000000 + i),
                   r = rect(hx + pin(i) + cols[i].width - headBtnW - dp(3), area.y, headBtnW, hdrH))
      hx += cols[i].width
    for ri in top ..< min(rows, top + vis + 2):
      let y = rowY(ri)
      let selected = if marked != nil: marked[][ri] else: ri == sel
      let g = bandAt(ri)
      if g != nil:
        # (0.99.49: a group's head)
        var states = {asExpandable}
        if not g.closed: states.incl asExpanded
        if selected: states.incl asSelected
        let c = accessNode(arRow, (if g.title.len > 0: g.title else: tr("(empty)")) & ", " & $g.count,
                           id = accessSubId(id, ri), r = rect(area.x, y, area.w, rowH), states = states)
        accessItem(c, ri + 1, rows)
        if ri == sel and hit.focused: accessFocus(c)
        continue
      let k = accessBegin(arRow, "", rect(area.x, y, rowW, rowH), accessSubId(id, ri),
                          (if selected: {asSelected} else: {}))
      accessItem(k, ri + 1, rows)
      var cx = x0
      for ci in 0 ..< cols.len:
        let v = cellOf(ri, ci)
        var name = v
        var st2: set[AccessState] = {}
        case cols[ci].kind
        of ckCheck:
          name = tr(cols[ci].title)
          if isChecked(v): st2.incl asChecked
        of ckColor, ckIcon, ckButton, ckLink, ckCustom: discard
        of ckProgress:
          var f = 0.0
          let t = v.strip
          try: f = if t.endsWith("%"): parseFloat(t[0 ..< ^1]) / 100 else: parseFloat(t)
          except ValueError: f = 0.0
          name = $int(clamp(f, 0.0, 1.0) * 100 + 0.5) & "%"
        else: discard
        let c = accessNode(case cols[ci].kind
                           of ckCheck: arCheckBox
                           of ckButton: arButton
                           of ckLink: arLink
                           else: arCell,
                           name, id = gridCellId(id, ri, ci),
                           r = rect(cx + pin(ci), y, cols[ci].width, rowH), states = st2,
                           help = tr(cols[ci].title))
        if ri == sel and ci == curCol and hit.focused and not editing: accessFocus(c)
        cx += cols[ci].width
      accessEnd()
    accessEnd()
  # the drop-down list of a choice cell
  popupMenu(choiceKey):
    let es = state(id + 25)
    if es.caret in 0 ..< rows and es.anchor in 0 ..< cols.len:
      let cur = cellOf(es.caret, es.anchor)
      for c in cols[es.anchor].choices:
        if menuItem(c.replace("&", "&&"), checked = c == cur):
          result.edited = true
          result.row = es.caret
          result.col = es.anchor
          result.text = c
  # in-place editing
  if editing:
    let gone = ui.focus != editId and ui.focus != id
    var fx = x0 + pin(curCol)
    for i in 0 ..< curCol: fx += cols[i].width
    let shiftIcon = if curCol == 0: iconW else: 0
    let er = rect(fx - 1 + shiftIcon, rowY(sel) - 2,
                  cols[curCol].width + 1 - shiftIcon, rowH + 3)
    var buf = st.buf
    pushClip(rect(area.x - 1, body.y - 2, area.w + 2, body.h + 4))
    discard editAt(editId, buf, er, false, false, true,
                   right = cols[curCol].align == alRight)
    popClip()
    st.buf = buf
    if gone or (canInput() and ui.focus == editId and keyHit(KeyEnter)):  # (Enter claimed above)
      commit()
      if not gone: ui.focus = id
    elif canInput() and ui.focus == editId and keyHit(KeyEsc):
      st.anchor = 0
      ui.focus = id
  else:
    st.anchor = 0
  state(id) = st
  state(id + 23) = ex
  ui.lastId = id
  ui.lastRect = r

proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.} =
  ## A table of `rows` rows; `cell(row, col)` gives the text of the cells
  ## on screen (so a million rows cost what the visible ones cost). Click a
  ## header to sort, drag its edge to resize; arrows, Enter, F2 to edit an
  ## `editable` cell (or just type). `height` is in rows (-1 fills).
  ## `sortColumn`, `sortDescending`: the order the rows are in, for the
  ## arrow in the header (else the grid remembers the last header click).
  ## `icon(row)`: a 16x16 icon before the first column's text.
  ## `typeToEdit` false: typing jumps to the row that starts with it.
  ## `tapActivates`: on a touch screen one tap opens a row (as in a file
  ## manager), not two.
  ##
  ## Columns can hold more than text (`Column.kind`: `checkColumn`,
  ## `colorColumn`, `progressColumn`, `choiceColumn`, `buttonColumn`,
  ## `linkColumn`, `iconColumn`, `numberColumn`): a check box cell flips on
  ## a click or Space (`toggled`, `edited` with "1" / "0"), a drop-down cell
  ## opens its `choices` (F4, Alt+Down, Enter, a click on the current cell;
  ## `edited`), a button or link reports `clicked`. `style(row, col)` gives cells their
  ## own colors and weight; `rowHeaders` adds the record indicator column
  ## (an arrow at the current row); `footer(col)` a totals row.
  ## `editText(row, col)`: what an edit of a cell starts with, when it is
  ## not the text shown (a formula, its value in the cell). The result's
  ## `curCol` is the current cell's column.
  ##
  ## (0.99.35) `frozen`: that many columns at the left stay put when the grid scrolls sideways (a
  ## name beside many months), the others scrolling under them. `cellRange`: cells are chosen as a
  ## range, as in a spreadsheet -- Shift with the arrows or a click, a drag across them, Ctrl+A --,
  ## shown instead of the row; Ctrl+C copies them as tab-separated text (TSV, what a spreadsheet
  ## pastes); the result's `cells` says which, every frame, and `copied` when they were copied.
  gridImpl(cols, rows, cell, sel, nil, height, w, sortColumn, sortDescending,
           enabled, icon, typeToEdit, tapActivates, false,
           styleOf = style, rowHeaders = rowHeaders, footer = footer, editText = editText,
           frozen = frozen, cellRange = cellRange)

proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.} =
  ## A grid where many rows can be selected: `marked[row]`; `sel` is the
  ## row with the focus. Ctrl+click toggles a row, Shift+click selects a
  ## range, Ctrl+A all, dragging from below the rows draws a selection
  ## rectangle; `checkboxes` adds a check box to every row. On a touch
  ## screen, once a row is marked (long press, or its check box), taps mark
  ## more rows. `dragRows`: dragging a row reports `dragStarted` (call
  ## `startDrag`); `dropOk(row)` says which rows take a drop (-1: the empty
  ## part), reported as `dropOver` and `dropped`. `badges(row)`: colour dots at the end of the
  ## first column (a file's tags: `badgeDots`).
  gridImpl(cols, rows, cell, sel, addr marked, height, w, sortColumn,
           sortDescending, enabled, icon, typeToEdit, tapActivates, checkboxes,
           dragRows, dropOk, style, rowHeaders, footer, editText, badges, frozen = frozen,
           cellRange = cellRange)

proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.} =
  ## (0.99.5) The same, `cell(row, col, into)` adding the cell's text to `into` (empty as it
  ## comes: `into.add "Row "; into.addInt row`) where the other gives a new string: the text made
  ## in a buffer the grid keeps, a grid of 100,000 rows scrolled allocates nothing a frame.
  gridImpl(cols, rows, nil, sel, nil, height, w, sortColumn, sortDescending,
           enabled, icon, typeToEdit, tapActivates, false,
           styleOf = style, rowHeaders = rowHeaders, footer = footer, editText = editText,
           cellTo = cell, frozen = frozen, cellRange = cellRange)

proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.} =
  ## (0.99.5) A grid where many rows can be selected, its cells' text added to `into`.
  gridImpl(cols, rows, nil, sel, addr marked, height, w, sortColumn,
           sortDescending, enabled, icon, typeToEdit, tapActivates, checkboxes,
           dragRows, dropOk, style, rowHeaders, footer, editText, badges, cell, frozen, cellRange)

var gridData: ptr seq[seq[string]]     # (the `data` of the `grid` being drawn)

proc dataCell(r, c: int; into: var string) {.nimcall.} =
  if c < gridData[][r].len: into.add gridData[][r][c]

proc grid*(cols: var seq[Column]; data: seq[seq[string]]; sel: var int;
           height = 10; w = 0; sortColumn = -1; sortDescending = false;
           enabled = true; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.} =
  ## A table showing `data` (rows of cells). (0.99.35) `frozen`: that many columns at the left stay
  ## put when it scrolls sideways; `cellRange`: cells chosen as a range (Shift with the arrows or a
  ## click, a drag across them, Ctrl+A), Ctrl+C copying them as tab-separated text (`cells`,
  ## `copied` in the result).
  # (0.99.16: its cells added to the grid's own buffer by a proc of the module's -- no closure made,
  # no cell copied into a string of its own each frame)
  let was = gridData
  gridData = unsafeAddr data
  defer: gridData = was
  grid(cols, data.len, dataCell, sel, height, w, sortColumn, sortDescending, enabled,
       style = style, rowHeaders = rowHeaders, footer = footer, frozen = frozen,
       cellRange = cellRange)

proc gridWith*(extra: var GridExtra; cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
               sel: var int; height = 10; w = 0; enabled = true; icon: proc (row: int): Icon = nil;
               typeToEdit = true; tapActivates = false; style: proc (row, col: int): CellStyle = nil;
               rowHeaders = false; footer: proc (col: int): string = nil;
               editText: proc (row, col: int): string = nil; frozen = 0; cellRange = false): GridEvent =
  ## (0.99.49) A `grid` with groups' heads among its rows, sorted by several columns, its headers with a
  ## button each and dragged to other places: what `retroui/tableview` is made of (use that one).
  gridImpl(cols, rows, cell, sel, nil, height, w, -1, false, enabled, icon, typeToEdit, tapActivates,
           false, styleOf = style, rowHeaders = rowHeaders, footer = footer, editText = editText,
           frozen = frozen, cellRange = cellRange, extra = addr extra)

proc pastedCells*(text: string): seq[seq[string]] =
  ## (0.99.49) What a spreadsheet put on the clipboard -- a tab between cells, a line for each row, a
  ## cell with a line end or a tab in quotes -- as rows of cells: for a `grid`'s `pasted`, whose first
  ## cell is `row`, `col`.
  var line: seq[string]
  var cur = ""
  var i = 0
  while i < text.len:
    let c = text[i]
    if c == '"' and cur.len == 0:
      # (quoted, `""` a quote in it -- if it ends before a tab or a line end; else as it is)
      var j = i + 1
      var s = ""
      while j < text.len:
        if text[j] == '"':
          if j + 1 < text.len and text[j + 1] == '"':
            s.add '"'
            inc j
          else: break
        else: s.add text[j]
        inc j
      if j < text.len and (j + 1 >= text.len or text[j + 1] in {'\t', '\n', '\r'}):
        cur = s
        i = j + 1
        continue
    case c
    of '\t':
      line.add cur
      cur = ""
    of '\r': discard
    of '\n':
      line.add cur
      result.add line
      line = @[]
      cur = ""
    else: cur.add c
    inc i
  if cur.len > 0 or line.len > 0:
    line.add cur
    result.add line

proc sortRows*(data: var seq[seq[string]]; col: int; descending = false) =
  ## Sort table rows by column `col`: as numbers when every cell is one
  ## (thousands separators allowed), else alphabetically ignoring case.
  var numeric = true
  for r in data:
    if col < r.len and r[col].len > 0:
      try: discard parseFloat(r[col].replace(",", ""))
      except ValueError:
        numeric = false
        break
  proc key(r: seq[string]): string = (if col < r.len: r[col] else: "")
  data.sort(proc (a, b: seq[string]): int =
    if numeric:
      let x = try: parseFloat(key(a).replace(",", "")) except ValueError: 0.0
      let y = try: parseFloat(key(b).replace(",", "")) except ValueError: 0.0
      cmp(x, y)
    else:
      cmp(unicode.toLower(key(a)), unicode.toLower(key(b))),
    if descending: SortOrder.Descending else: SortOrder.Ascending)

# ---- tree -----------------------------------------------------------------------

type TreeCtx = object
  face: ViewFace
  id: Id
  area: Rect
  whole: Rect             # (its scroll bar too)
  top, vis, n, rowH: int
  off, viewH: int              ## scrolled by this many pixels; the view's height
  pad: int                     ## room inside its frame, round the rows
  sel: ptr string
  path, order: seq[string]
  pathN, orderN: int           ## (0.99.17) how many of them are this frame's: their strings' room kept
  focused, enabled, tap: bool
  newSel, clicked: string
  lastNode: Rect               ## the row of the node drawn last (empty: not shown)

var tc: TreeCtx

proc beginTree*(sel: var string; rows = 10; w = 0; enabled = true; padding = 0) =
  ## Starts a tree view (see `tree`): `rows` rows high (-1: the room left);
  ## `padding` the room inside its frame round the rows (pixels).
  let rowH = ItemH + 1
  let pad = max(0, padding)
  let h = if rows < 0: fillH() else: rows * rowH + 2 + 2 * pad
  let r = place(if w > 0: w else: 0, h, fill = w <= 0)
  let id = idOf(sel, "tree")
  template st: untyped = state(id)   # (0.99.17: not copied -- its text the chosen node's path)
  let viewH = max(1, r.h - 2 - 2 * pad)
  let vis = max(1, viewH div rowH)
  let maxOff = max(0, st.aux * rowH - viewH)     # (scrolled by the pixel)
  var off = clamp(st.scrollY, 0, maxOff)
  let bar = maxOff > 0
  if bar:
    scrollBarFor(id + 9, id, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH), rowH, enabled,
                 paint = not glassLook())
  let area = if bar: rect(r.x, r.y, r.w - barRoom(), r.h) else: r
  let hit = interact(id, area, enabled = enabled)
  if hit.focused: focusFrame(r)
  if hit.focused and enabled and not ui.touch: ui.takesText = true   # type-ahead
  if enabled and canInput():
    scrollWheel(id, off, maxOff, r, 3 * rowH)
    scrollPan(id, off, maxOff, r)
    # a drag and drop near the top or bottom edge scrolls
    if dragging() and mouseIn(r):
      if ui.my < r.y + rowH and off > 0:
        scrollStop(id)
        off = max(0, off - max(2, rowH div 4))
        wakeIn(16)
      elif ui.my > r.y + r.h - rowH and off < maxOff:
        scrollStop(id)
        off = min(maxOff, off + max(2, rowH div 4))
        wakeIn(16)
  scrollTick(id, off, maxOff)
  st.scrollY = off
  tc.whole = r
  tc.face = beginView((if glassLook(): r else: area), th.field, enabled)   # (0.99.49: round its bar too)
  if bar and glassLook(): scrollBarPaint(id + 9, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH), enabled)
  pushClip(inset(area, 1))
  # (0.99.17: the context's strings kept from frame to frame, written again in their room -- each
  # node's path was made anew, each frame)
  (tc.id, tc.area, tc.top, tc.vis, tc.rowH, tc.off, tc.viewH, tc.pad) =
    (id, area, off div rowH, vis, rowH, off, viewH, pad)
  tc.sel = addr sel
  tc.focused = hit.focused
  tc.enabled = enabled
  tc.tap = enabled and tapped(id, hit)
  tc.n = 0
  tc.pathN = 0
  tc.orderN = 0
  tc.newSel.setLen(0)
  tc.newSel.add sel
  tc.clicked.setLen(0)
  tc.lastNode = Rect()
  if accessOn:
    accessBegin(arTree, "", area, id, (if enabled: {} else: {asDisabled}), takesLabel = true)

proc beginNode*(label: string; expanded: var bool; leaf = false;
                icon = true; pic = Icon(); id = ""; hasKids = true): bool =
  ## A node; `pic` replaces the built-in folder/page icon, `id` (a file's
  ## full path, say) replaces the "Parent/Child" path as the node's
  ## identity in `sel`, `hasKids` false hides the +/- box.
  let i = tc.n
  inc tc.n
  let depth = tc.pathN
  if tc.path.len == depth: tc.path.add ""
  tc.path[depth].setLen(0)
  if id.len > 0: tc.path[depth].add id
  elif depth == 0: tc.path[depth].add label
  else:
    tc.path[depth].add tc.path[depth - 1]
    tc.path[depth].add '/'
    tc.path[depth].add label
  inc tc.pathN
  template p: untyped = tc.path[depth]
  if tc.order.len == tc.orderN: tc.order.add ""
  tc.order[tc.orderN].setLen(0)
  tc.order[tc.orderN].add p
  inc tc.orderN
  let selected = tc.sel[] == p
  if selected and tc.focused and tc.enabled and canInput() and not ui.keyUsed:
    case wayKey()
    of KeyRight, KeyPlus:
      if not leaf and not expanded: expanded = true
      ui.keyUsed = true
    of KeyLeft, KeyMinus:
      if not leaf and expanded: expanded = false
      elif depth > 0 and wayKey() == KeyLeft: tc.newSel = tc.path[depth - 1]
      ui.keyUsed = true
    of KeyEnter:
      if not leaf: expanded = not expanded
      markDouble(tc.id)
      ui.keyUsed = true
    else: discard
  tc.lastNode = rect(0, 0, 0, 0)
  if i >= tc.top and i <= tc.top + tc.vis + 1:
    let a = tc.area
    let y = a.y + 1 + tc.pad + i * tc.rowH - tc.off
    tc.lastNode = rect(a.x, y, a.w, tc.rowH)
    notePlaced(intersect(tc.lastNode, a))
    if accessOn:
      # (an item of the tree, its depth its level; a press selects it, and
      # opens or closes it when it is selected already)
      let nid = accessSubId(tc.id, int(hash(p) and 0x3FFFFFFF))
      if accessPress != 0 and accessPress == nid and tc.enabled:
        accessPress = 0
        if selected and not leaf and hasKids: expanded = not expanded
        tc.newSel = p
        tc.clicked = p
        ui.focus = tc.id
      let k = accessNode(arTreeItem, label, id = nid, r = tc.lastNode,
                         states = (if selected: {asSelected} else: {}) +
                                  (if not leaf and hasKids: {asExpandable} else: {}) +
                                  (if expanded and not leaf: {asExpanded} else: {}))
      accessItem(k, i + 1, 0, depth + 1)
      if selected and tc.focused: accessFocus(k)
    let rh = tc.rowH
    let ind = dp(16)
    let px = tc.pad
    let glass = glassLook()
    template axis(d: int): int = a.x + px + dp(8) + d * ind   # (0.99.17: not a closure made per row)
    if not glass:
      for dd in 0 ..< depth:
        dots(rect(axis(dd), y, 1, rh), th.gray)
    let x0 = a.x + px + dp(4) + depth * ind
    if depth > 0 and not glass:
      dots(rect(axis(depth - 1), y + rh div 2, x0 + 4 - axis(depth - 1), 1),
           th.gray)
    # (the +/- box and the icons grow with the UI's size, in whole pixels:
    # at 300% they were drawn 9 pixels big beside text three times as tall)
    let k = max(1, dp(16) div 16)
    let b = rect(x0, y + (rh - 9 * k) div 2, 9 * k, 9 * k)
    if glass:
      # (the newer looks, 0.87: no lines, a chevron that turns down when open, the folder and
      # the page as glyphs, the chosen one a pill across its row)
      let row = rect(a.x + dp(3), y, a.w - dp(6), rh)
      if selected: selectFill(row)
      elif tc.enabled and hovered(rect(a.x, y, a.w, rh)):
        roundRect(row, min(pillRadius(), float(rh) / 2), hoverColor())
      let ink = if selected and tc.enabled: selectInk() elif tc.enabled: th.fieldText else: th.gray
      if not leaf and hasKids:
        let cx = float(b.x + b.w div 2)
        let cy = float(b.y + b.h div 2)
        let s = float(b.w) * 0.3
        let w = max(1.4, float(dp(15)) / 10)
        let c = if selected and tc.enabled: ink else: th.gray
        if expanded:
          thickLine(cx - s, cy - s / 2, cx, cy + s / 2, w, c)
          thickLine(cx, cy + s / 2, cx + s, cy - s / 2, w, c)
        else:
          thickLine(cx - s / 2, cy - s, cx + s / 2, cy, w, c)
          thickLine(cx + s / 2, cy, cx - s / 2, cy + s, w, c)
      var lx = x0 + dp(14)
      if pic.w > 0:
        image(lx, y + (rh - pic.h) div 2, pic)
        lx += pic.w + 3
      elif icon:
        let g = if leaf: nfFileText elif expanded: nfFolderOpen else: nfFolder
        let gc = if selected and tc.enabled: ink      # (0.99.46: the row's own, not the highlight's)
                 elif leaf: mixColor(th.fieldText, th.field, 0.35) else: readsOn(accentColor(), th.field)
        let gk = min(rh - 2, dp(16))
        image(lx, y + (rh - gk) div 2, glyphIcon(g, gc, gk))
        lx += dp(20)
      text(lx, y + (rh - FontH) div 2, label, ink)
      if selected and tc.focused and ui.focusCues: focusDots(row)
    elif not leaf and hasKids:
      fill(b, th.field)
      box(b, th.gray)
      fill(rect(b.x + 2 * k, b.y + 4 * k, 5 * k, k), th.fieldText)
      if not expanded: fill(rect(b.x + 4 * k, b.y + 2 * k, k, 5 * k), th.fieldText)
    var lx = x0 + dp(14)
    if glass: discard
    elif pic.w > 0:
      image(lx, y + (rh - pic.h) div 2, pic)
      lx += pic.w + 3
    elif icon:
      let iy = y + (rh - 10 * k) div 2
      if leaf:
        fill(lx + k, iy, 8 * k, 10 * k, color(255, 255, 255))
        box(rect(lx + k, iy, 8 * k, 10 * k), color(0, 0, 0))
        fill(rect(lx + 3 * k, iy + 3 * k, 4 * k, k), color(0, 0, 128))
        fill(rect(lx + 3 * k, iy + 5 * k, 4 * k, k), color(0, 0, 128))
      else:
        fill(lx, iy + 2 * k, 12 * k, 8 * k, color(255, 255, 0))
        fill(lx, iy, 5 * k, 2 * k, color(255, 255, 0))
        box(rect(lx, iy + 2 * k, 12 * k, 8 * k), color(128, 128, 0))
        fill(rect(lx, iy, 5 * k, k), color(128, 128, 0))
      lx += dp(16)
    if not glass:
      let tw = textWidth(label)
      let lr = rect(lx - 2, y, tw + 4, rh)
      if not selected and tc.enabled and hovered(rect(a.x, y, a.w, rh)):
        fill(lr, hoverColor())
      if selected:
        fill(lr, if tc.enabled: th.select else: th.gray)
        if tc.focused: dots(lr, th.selectText)
      text(lx, y + (rh - FontH) div 2, label,
           if selected: th.selectText elif tc.enabled: th.fieldText else: th.gray)
    # a right click (or a long press) selects the node its menu is for
    if ui.rpressed and canInput() and tc.enabled and mouseIn(rect(a.x, y, a.w, rh)):
      tc.newSel = p
      ui.focus = tc.id
    if tc.tap:
      if not leaf and hasKids and mouseIn(rect(b.x - dp(4), y, dp(17), rh)):
        expanded = not expanded
        tc.newSel = p
        tc.tap = false
      elif mouseIn(rect(a.x, y, a.w, rh)):
        tc.tap = false
        tc.newSel = p
        tc.clicked = p
        if ui.clicks >= 2:
          if not leaf: expanded = not expanded
          markDouble(tc.id)
  result = expanded and not leaf

proc nodeRect*(): Rect = tc.lastNode
  ## The row of the node `beginNode` drew last (empty when it is scrolled
  ## out of sight): for a drop target, say.

proc endNode*() =
  ## Ends a `beginNode` (and its children).
  if tc.pathN > 0: dec tc.pathN

proc orderAt(s: string): int =
  ## (the place of the node `s` among this frame's, -1 none)
  for i in 0 ..< tc.orderN:
    if tc.order[i] == s: return i
  -1

proc endTree*() =
  ## Ends a `beginTree`: the keys that move the selection, scrolling to it.
  let none = orderAt(tc.newSel) < 0
  if tc.focused and none:
    # nothing selected: the focus shows on the tree itself
    dots(inset(tc.area, 2), th.fieldText)
  popClip()
  endView(tc.face)
  template st: untyped = state(tc.id)
  st.aux = tc.n
  let last = tc.orderN - 1
  if tc.focused and tc.enabled and canInput() and tc.orderN > 0:
    var at = max(0, orderAt(tc.newSel))
    var moved = true
    case ui.key
    of KeyUp: at = max(0, at - 1)
    of KeyDown: at = if none: 0 else: min(last, at + 1)
    of KeyHome: at = 0
    of KeyEnd: at = last
    of KeyPageUp: at = max(0, at - tc.vis + 1)
    of KeyPageDown: at = min(last, at + tc.vis - 1)
    else: moved = false
    if moved and not ui.keyUsed:
      ui.keyUsed = true
      tc.newSel = tc.order[at]
    elif ui.typed.len > 0:
      # type-ahead: the next node whose name starts with the letter
      let c = ui.typed[0].toLowerAscii
      for k in 1 .. tc.orderN:
        let i = (at + k) mod tc.orderN
        let name = tc.order[i].extractFilename
        if name.len > 0 and name[0].toLowerAscii == c:
          tc.newSel = tc.order[i]
          break
      ui.typed.setLen(0)
  # follow the selection: moved by the user here, or set by the app
  if tc.newSel != tc.sel[] or st.buf != tc.sel[]:
    let byUser = tc.newSel != tc.sel[]
    tc.sel[] = tc.newSel
    st.buf = tc.newSel
    ui.redraw = true
    let at = orderAt(tc.newSel)
    if at >= 0:
      let hi = max(0, tc.n * tc.rowH - tc.viewH)
      var y = st.scrollY
      if byUser:                     # moved here: it glides into view
        scrollShow(tc.id, y, at * tc.rowH, (at + 1) * tc.rowH, tc.viewH, hi)
      else:                          # set by the app: shown at once
        scrollStop(tc.id)
        y = clamp(clamp(y, (at + 1) * tc.rowH - tc.viewH, at * tc.rowH), 0, hi)
      st.scrollY = y
  if accessOn: accessEnd()
  ui.lastId = tc.id
  ui.lastRect = tc.whole

template tree*(sel: var string; rows: int; body: untyped) =
  ## A tree view; `sel` is the path ("Parent/Child") of the selected node.
  ## Inside, `branch` and `leaf` make the nodes.
  beginTree(sel, rows)
  body
  endTree()

template branch*(label: string; expanded: var bool; body: untyped) =
  ## A node with children, shown in `body` while `expanded`.
  if beginNode(label, expanded):
    body
  endNode()

template branch*(label: string; expanded: var bool; pic: Icon; id: string;
                 hasKids: bool; body: untyped) =
  ## A node with its own icon and identity (`id`, e.g. a folder's path);
  ## `body` runs only while it is open, so children can be loaded lazily.
  # (positional: a named `pic = pic` would put the argument on both sides)
  if beginNode(label, expanded, false, true, pic, id, hasKids):
    body
  endNode()

proc leaf*(label: string; icon = true; pic = Icon(); id = ""): bool {.discardable.} =
  ## A node without children; true when it was clicked.
  var closed = false
  discard beginNode(label, closed, leaf = true, icon = icon, pic = pic, id = id)
  result = tc.clicked.len > 0 and tc.pathN > 0 and tc.clicked == tc.path[tc.pathN - 1]
  endNode()

proc treeClicked*(): string =
  ## Inside or right after a `tree`: the node clicked this frame ("" if none).
  tc.clicked

# ---- icon view --------------------------------------------------------------------

proc iconView*(count: int; label: proc (i: int): string;
               picture: proc (i: int; r: Rect); sel: var int;
               marked: var seq[bool]; tile = 0; height = -1;
               tapActivates = false; checkboxes = false;
               enabled = true; picSize = 0; detail: proc (i: int): string = nil;
               dragItems = false; dropOk: proc (i: int): bool = nil;
               oneLine = false; columnWise = false): GridEvent {.discardable.} =
  ## Items as large pictures with their names under them, in rows (the
  ## "Large icons" view of a file manager); with `detail` as tiles: the
  ## picture at the left, the name and a line or two of `detail(i)` beside
  ## it. `picture(i, r)` draws item `i` into `r` (an icon, a thumbnail with
  ## `drawBitmap`). With `oneLine`, small tiles of one line each: the
  ## picture and the name beside it ("Small icons"); `columnWise` too, the
  ## items down columns that go on to the right, scrolled sideways
  ## (Explorer's "List"). Selection, keys, touch, selection rectangles (drag
  ## on the empty part), `dragItems` and `dropOk` work as in the
  ## multi-select `grid`; arrows move in two dimensions.
  result.sortColumn = -1
  result.row = -1
  result.hot = -1
  result.dropOver = -1
  if marked.len != count: marked.setLen(count)
  let tiles = detail != nil or oneLine
  let picS = if picSize > 0: dp(picSize) elif fingers(): dp(48) else: dp(32)
  let tw = dp(if tile > 0: tile elif tiles: 250 else: (if fingers(): 96 else: 76))
  let th2 = if oneLine: max(picS, FontH) + dp(if fingers(): 14 else: 6)
            elif tiles: max(picS + dp(10), 3 * FontH + dp(10))
            else: picS + 10 + 2 * FontH + 6
  let h = if height < 0: fillH() else: height
  let r = place(0, h, fill = true)
  let id = idOf(sel, "iconview")
  var st = state(id)
  var ex = state(id + 23)
  let area0 = inset(r, 1)
  # (`cw`: the items down columns, scrolled sideways -- `top` is then how
  # far it is scrolled to the right, `perRow` how many a column holds)
  let cw = columnWise and oneLine
  let perRow0 = if cw: max(1, area0.h div th2) else: max(1, area0.w div tw)
  let lines = (count + perRow0 - 1) div perRow0
  let bar = if cw: lines * tw > area0.w else: lines * th2 > area0.h
  let area = if not bar: area0
             elif cw: rect(area0.x, area0.y, area0.w, area0.h - barRoom())
             else: rect(area0.x, area0.y, area0.w - barRoom(), area0.h)
  let perRow = if cw: max(1, area.h div th2) else: max(1, area.w div tw)
  let rowsN = (count + perRow - 1) div perRow
  let maxTop = if cw: max(0, rowsN * tw - area.w) else: max(0, rowsN * th2 - area.h)
  var top = clamp(st.scrollY, 0, maxTop)      # (pixels)
  if bar:
    if cw:
      scrollBarFor(id + 9, id, viewBar(r, vert = false), false, top, maxTop, max(1, area.w - tw),
                   max(1, tw div 4), enabled, paint = not glassLook())
    else:
      scrollBarFor(id + 9, id, viewBar(r), true, top, maxTop, max(1, area.h - th2),
                   max(1, th2 div 2), enabled, paint = not glassLook())
  let hit = interact(id, area, enabled = enabled)
  if hit.focused: focusFrame(r)
  var nsel = sel
  var follow = ex.anchor != sel + 1          # moved by the app: show it
  let appMoved = follow                      # (at once; moved here: it glides)
  let shift = ShiftPressed in ui.mods
  let ctrl = CtrlPressed in ui.mods     # (a Mac's Cmd: its driver reports it as Ctrl)
  let gap = if tiles: 0 else: (area.w - perRow * tw) div max(1, perRow)
  let tww = if cw: tw elif tiles: area.w div perRow else: tw
  proc tileRect(i: int): Rect =
    if cw: rect(area.x + (i div perRow) * tww - top, area.y + (i mod perRow) * th2, tww, th2)
    else: rect(area.x + (i mod perRow) * (tww + gap) + gap div 2,
               area.y + (i div perRow) * th2 - top, tww, th2)
  proc indexAt(px, py: int): int =
    if cw:
      let c = (px - area.x + top) div max(1, tww)
      let rr = (py - area.y) div th2
      let i = c * perRow + rr
      return (if px >= area.x and rr >= 0 and rr < perRow and i >= 0 and i < count and
                 tileRect(i).contains(point(px, py)): i else: -1)
    let c = (px - area.x) div max(1, tww + gap)
    let rr = (py - area.y + top) div th2
    let i = rr * perRow + c
    if c >= 0 and c < perRow and i >= 0 and i < count and py >= area.y and
       tileRect(i).contains(point(px, py)): i else: -1
  if enabled and canInput():
    if CtrlPressed notin ui.mods:
      scrollWheel(id, top, maxTop, r, if cw: max(ItemH, tw div 3) else: max(ItemH, th2 * 2 div 3))
    scrollPan(id, top, maxTop, r, sideways = cw)
    if tapped(id, hit):
      let i = indexAt(ui.mx, ui.my)
      if not finger(): press = (id, i, ui.mx, ui.my, top, false)
      if i >= 0:
        let tr = tileRect(i)
        let onBox = checkboxes and ui.mx < tr.x + 20 and ui.my < tr.y + 20
        let selecting = onBox or (finger() and (checkboxes or anyMarked(marked)))
        if not marked[i] or ctrl or shift or selecting or finger():
          if listSelect(addr marked, nsel, ex, i, ctrl and not finger(),
                        shift and not finger(), selecting):
            result.selChanged = true
        elif nsel != i:
          # a click on a selected item keeps the selection (it may be dragged)
          nsel = i
          ex.caret = i
        if not selecting and (ui.clicks >= 2 or (finger() and tapActivates)):
          result.activated = true
          result.row = i
          markDouble(id)
      elif not ctrl and not shift and anyMarked(marked):
        clearMarks(marked)                           # a click on nothing
        result.selChanged = true
    # a click on an already selected item that did not become a drag: just it
    if press.id == id and press.row >= count: press.id = 0  # the items changed meanwhile
    if press.id == id and ui.released and not press.band and press.row >= 0 and
       not ctrl and not shift and marked[press.row]:
      var others = false
      for k, m in marked:
        if m and k != press.row: others = true
      if others:
        markRange(marked, press.row, press.row, false)
        result.selChanged = true
    # dragged from where the mouse went down: a drag and drop from an item,
    # a selection rectangle from the empty part
    if press.id == id and ui.mouseDown and ui.active == id:
      if abs(ui.mx - press.x) + abs(ui.my - press.y) > dp(6) or press.band:
        if press.row >= 0:
          if dragItems:
            result.dragStarted = true
            result.row = press.row
          press.id = 0
        else:
          if not press.band: bandBase = marked
          press.band = true
          let bx = if cw: press.x + (press.top - top) else: press.x
          let by = if cw: press.y else: press.y + (press.top - top)
          let band = rect(min(bx, ui.mx), min(by, ui.my), abs(ui.mx - bx) + 1,
                          abs(ui.my - by) + 1)
          if ctrl and bandBase.len == marked.len: marked = bandBase
          else: clearMarks(marked)
          let r0 = if cw: max(0, (band.x - area.x + top) div tww)
                   else: max(0, (band.y - area.y + top) div th2)
          let r1 = if cw: min(rowsN - 1, (band.x + band.w - area.x + top) div tww)
                   else: min(rowsN - 1, (band.y + band.h - area.y + top) div th2)
          for rr in r0 .. r1:
            for c in 0 ..< perRow:
              let i = rr * perRow + c
              if i < count and intersect(tileRect(i), band).w > 0 and
                 intersect(tileRect(i), band).h > 0:
                marked[i] = true
          result.selChanged = true
          # near an edge: it scrolls on, a little each frame
          let (at, lo, hi, unit) = if cw: (ui.mx, area.x, area.x + area.w, tww)
                                   else: (ui.my, area.y, area.y + area.h, th2)
          if at < lo + unit div 4 and top > 0:
            scrollStop(id)
            top = max(0, top - max(2, unit div 12))
            wakeIn(16)
          elif at > hi - unit div 4 and top < maxTop:
            scrollStop(id)
            top = min(maxTop, top + max(2, unit div 12))
            wakeIn(16)
    if press.id == id and not ui.mouseDown: press.id = 0
    if dragging() and mouseIn(area):
      let (at, lo, hi, unit) = if cw: (ui.mx, area.x, area.x + area.w, tww)
                               else: (ui.my, area.y, area.y + area.h, th2)
      if at < lo + unit div 4 and top > 0:
        scrollStop(id)
        top = max(0, top - max(2, unit div 16))
        wakeIn(16)
      elif at > hi - unit div 4 and top < maxTop:
        scrollStop(id)
        top = min(maxTop, top + max(2, unit div 16))
        wakeIn(16)
      let i = indexAt(ui.mx, ui.my)
      if dropOk != nil:
        if i >= 0 and dropOk(i):
          case dropTarget(tileRect(i))
          of dsOver: result.dropOver = i
          of dsDropped:
            result.dropped = true
            result.row = i
          else: discard
        elif dropOk(-1):
          case dropTarget(area)
          of dsOver: result.dropOver = -2
          of dsDropped:
            result.dropped = true
            result.row = -1
          else: discard
    elif not ui.mouseDown and canHover() and mouseIn(area):
      result.hot = indexAt(ui.mx, ui.my)
    if ui.menuKey and hit.focused and count > 0:
      let tr = tileRect(clamp(nsel, 0, count - 1))
      ui.mx = tr.x + tr.w div 2
      ui.my = clamp(tr.y + tr.h div 2, area.y + 1, area.y + area.h - 2)
    if ui.rpressed and mouseIn(area):
      let i = indexAt(ui.mx, ui.my)
      if i >= 0:
        if not marked[i]: markRange(marked, i, i, false)
        nsel = i
        ex.caret = i
        result.selChanged = true
        result.rightClicked = true
        result.row = i
        ui.focus = id
        if finger() and dragItems: press = (id, i, ui.mx, ui.my, top, false)
    if lifted() and press.id == id and press.row >= 0 and dragItems:
      result.dragStarted = true
      result.row = press.row
      press.id = 0
  if hit.focused and canInput() and count > 0:
    var moved = -1
    let cur = clamp(sel, 0, count - 1)
    let page = if cw: max(1, area.w div tww) * perRow else: max(1, area.h div th2) * perRow
    # (down columns: Up and Down the next one, Left and Right the next column)
    let (back, fwd, prevLine, nextLine) =
      if cw: (KeyUp, KeyDown, KeyLeft, KeyRight) else: (KeyLeft, KeyRight, KeyUp, KeyDown)
    let k = wayKey()
    if k == back: moved = max(0, cur - 1)
    elif k == fwd: moved = min(count - 1, cur + 1)
    elif k == prevLine: moved = if cur >= perRow: cur - perRow else: cur
    elif k == nextLine:
      moved = if cur + perRow < count: cur + perRow
              elif cw and cur div perRow < (count - 1) div perRow: count - 1
              else: cur
    case k
    of KeyLeft, KeyRight, KeyUp, KeyDown: discard
    of KeyPageUp: moved = max(0, cur - page)
    of KeyPageDown: moved = min(count - 1, cur + page)
    of KeyHome: moved = 0
    of KeyEnd: moved = count - 1
    of KeyEnter:
      if AltPressed notin ui.mods:
        result.activated = true
        result.row = cur
        markDouble(id)
        ui.keyUsed = true
    of KeySpace:
      # Space selects the current item, Ctrl+Space flips it
      if ctrl or not marked[cur]:
        marked[cur] = if ctrl: not marked[cur] else: true
        result.selChanged = true
        ui.keyUsed = true
    of KeyA:
      if ctrl:
        markRange(marked, 0, count - 1, false)
        result.selChanged = true
        ui.keyUsed = true
    else: discard
    if moved >= 0:
      ui.keyUsed = true
      follow = true
      if not ctrl:
        if shift: markRange(marked, ex.caret, moved, false)
        else:
          markRange(marked, moved, moved, false)
          ex.caret = moved
        result.selChanged = true
      nsel = moved
    if ui.typed.len > 0:
      let i = typeAhead(ex, count, cur, label)
      if i >= 0:
        nsel = i
        follow = true
        markRange(marked, i, i, false)
        ex.caret = i
        result.selChanged = true
  if accessPress != 0 and enabled:
    # (a screen reader picked an item)
    for i in 0 ..< count:
      if accessPress == accessSubId(id, i):
        accessPress = 0
        markRange(marked, i, i, false)
        ex.caret = i
        nsel = i
        follow = true
        result.selChanged = true
        ui.focus = id
        break
  if nsel != sel and nsel in 0 ..< count:
    sel = nsel
    result.selChanged = true
    follow = true
  if follow and sel in 0 ..< count:
    let unit = if cw: tww else: th2
    let view = if cw: area.w else: area.h
    let y = (sel div perRow) * unit
    if appMoved and not scrolling(id):
      top = clamp(clamp(top, y + unit - view, y), 0, maxTop)
    else:
      scrollShow(id, top, y, y + unit, view, maxTop)
  scrollTick(id, top, maxTop)
  ex.anchor = sel + 1
  st.scrollY = top
  state(id) = st
  state(id + 23) = ex
  # draw
  var face: ViewFace
  if glassLook():                                     # (0.99.49: the frame a list box has, round its bar too)
    face = beginView(r, th.field, enabled)
    if bar: scrollBarPaint(id + 9, viewBar(r, vert = not cw), not cw, top, maxTop,
                           (if cw: max(1, area.w - tw) else: max(1, area.h - th2)), enabled)
  else:
    fill(rect(r.x, r.y, area.w + 2, r.h), th.field)
    box(rect(r.x, r.y, area.w + 2, r.h), if enabled: th.edge else: th.gray)
  pushClip(area)
  let first = if cw: max(0, (top div tww) * perRow) else: max(0, (top div th2) * perRow)
  let last = if cw: min(count, ((top + area.w) div tww + 1) * perRow)
             else: min(count, ((top + area.h) div th2 + 1) * perRow)
  let small = style(size = 0.85)
  let glass = glassLook()
  for i in first ..< last:
    let tr = tileRect(i)
    let fg = if marked[i] and not glass: th.selectText elif enabled: th.fieldText else: th.gray
    if glass:
      # (0.99.49: the newer looks: the whole item on a round veil -- the accent's when chosen, a
      # line round the one the keys are on --, its words as they were)
      let hot = enabled and (result.hot == i or hovered(tr))
      if marked[i] or hot:
        let t = inset(tr, 2)
        let rad = float(min(dp(8), t.h div 3))
        roundRect(t, rad, if marked[i] and enabled: withAlpha(accentColor(), if hot: 62 else: 46)
                          else: withAlpha(th.fieldText, 16))
        if i == sel and hit.focused: roundFrame(t, rad, float(max(1, dp(1))), withAlpha(accentColor(), 150))
    if tiles:
      # the text highlighted when selected (as Program Manager did), the
      # picture left as it is
      if not glass and enabled and not marked[i] and (result.hot == i or hovered(tr)):
        fill(inset(tr, 2), hoverColor())
      let pr = rect(tr.x + dp(if oneLine: 3 else: 6), tr.y + (th2 - picS) div 2, picS, picS)
      picture(i, pr)
      let tx = pr.x + picS + dp(if oneLine: 5 else: 8)
      let tw2 = tr.x + tr.w - tx - dp(4)
      var y = if oneLine: tr.y + (th2 - FontH) div 2 else: tr.y + (th2 - 3 * FontH) div 2
      let name = ellipsize(label(i), tw2)
      var lines: seq[string]
      if detail != nil and not oneLine:
        for line in detail(i).split('\n'):
          if line.len > 0: lines.add ellipsize(line, tw2, small)
      var bw = textWidth(name)
      var bh = FontH
      for l in lines:
        if y + bh + FontH > tr.y + tr.h: break
        bw = max(bw, textWidth(l, small))
        bh += lineHeight(small) + 1
      let br = rect(tx - 2, y - 1, bw + 4, bh + 2)
      if marked[i] and not glass: fill(br, if enabled: th.select else: th.gray)
      text(tx, y, name, fg)
      y += FontH
      for line in lines:
        if y + FontH > tr.y + tr.h: break
        text(tx, y, line, if marked[i] and not glass: th.selectText else: secondaryText(), small)
        y += lineHeight(small) + 1
      if i == sel and hit.focused and not glass: dots(br, if marked[i]: th.selectText else: th.text)
    else:
      let pr = rect(tr.x + (tw - picS) div 2, tr.y + 6, picS, picS)
      if not glass and enabled and not marked[i] and (result.hot == i or hovered(tr)):
        fill(inset(tr, 2), hoverColor())
      picture(i, pr)
      let lines = wrapLines(label(i), tw - 6)
      var shown = lines
      if shown.len > 2:
        shown.setLen(2)
        shown[1] = ellipsize(shown[1] & " " & lines[2], tw - 6)
      var lw = 0
      for l in shown: lw = max(lw, textWidth(l))
      let lr = rect(tr.x + (tw - lw) div 2 - 2, pr.y + picS + 4, lw + 4,
                    shown.len * FontH + 2)
      if marked[i] and not glass:
        fill(lr, if enabled: th.select else: th.gray)
      for k, l in shown:
        text(tr.x + (tw - textWidth(l)) div 2, lr.y + 1 + k * FontH, l, fg)
      if i == sel and hit.focused and not glass: dots(lr, fg)
    if checkboxes:
      let bs = dp(13)
      checkbox(rect(tr.x + 3, tr.y + 3, bs, bs), marked[i], false, true)
    if result.dropOver == i: dropHighlight(inset(tr, 1))
  if press.id == id and press.band:
    let bx = if cw: press.x + (press.top - top) else: press.x
    let by = if cw: press.y else: press.y + (press.top - top)
    box(rect(min(bx, ui.mx), min(by, ui.my), abs(ui.mx - bx) + 1,
             abs(ui.my - by) + 1), th.select)
  if result.dropOver == -2: dropHighlight(area)
  popClip()
  endView(face)
  if accessOn:
    # (a list of the items in view)
    accessBegin(arList, "", area, id, (if enabled: {} else: {asDisabled}), takesLabel = true)
    for i in first ..< last:
      let k = accessNode(arListItem, label(i), id = accessSubId(id, i), r = tileRect(i),
                         states = (if marked[i]: {asSelected} else: {}),
                         help = (if detail != nil: detail(i).replace('\n', ' ') else: ""))
      accessItem(k, i + 1, count)
      if i == sel and hit.focused: accessFocus(k)
    accessEnd()
  ui.lastId = id
  ui.lastRect = r

# ---- breadcrumb (a path you can click) ---------------------------------------------

proc breadcrumb*(parts: openArray[string]; w = 0;
                 enabled = true): int {.discardable.} =
  ## The parts of a path as buttons in a row ("C: > Users > me"); returns
  ## the index of the part clicked, -1 if none. Parts that do not fit are
  ## folded into a "<<" button at the start. One stop of Tab: Left and Right
  ## go along its parts, Home and End to its ends, Enter or Space opens one.
  result = -1
  let r = place(if w > 0: w else: 0, EditH, fill = w <= 0)
  let id = makeId(fnv(parts.len, fnv("breadcrumb")))     # (idOf of them glued, not glued)
  let gid = id + 300
  var st = state(gid)
  let focused = enabled and parts.len > 0 and ui.focus == gid and canInput()
  if focused and st.aux == 0: st.caret = parts.high        # (the keys come to its last part)
  st.aux = ord(focused)
  st.caret = clamp(st.caret, 0, max(0, parts.high))
  if focused and not ui.keyUsed:
    case wayKey()
    of KeyLeft: st.caret = max(0, st.caret - 1); ui.keyUsed = true
    of KeyRight: st.caret = min(parts.high, st.caret + 1); ui.keyUsed = true
    of KeyHome: st.caret = 0; ui.keyUsed = true
    of KeyEnd: st.caret = parts.high; ui.keyUsed = true
    of KeySpace, KeyEnter:
      result = st.caret
      ui.keyUsed = true
    else: discard
  if focused: ui.takesEnter = true
  # (0.99.62: the newer looks' -- its parts on the page itself, quiet but for the last, a thin chevron between them,
  # a veil under the pointer --: 3.1's square box had stayed in them)
  let newer = glassLook()
  if not newer:
    fill(r, th.field)
    fieldFrame(r, enabled)
  template face(br: Rect; hit: untyped) =
    if newer: roundRect(br, float(min(dp(6), br.h div 2)), withAlpha(hereInk(), if hit.down: 30 else: 14))
    else:
      fill(br, th.face)
      if hit.down: sunken(br) else: raised(br, 1)
  # (on the page, a bar, a chosen row: in the ink of what it stands on)
  let soft = if newer: hereMuted() else: secondaryText()
  template between() =
    if newer: dropArrow(x + sepW div 2, r.y + r.h div 2, soft, dRight, 3)
    else: text(x, r.y + (r.h - FontH) div 2, sep, secondaryText())
  let sep = inWay(" > ")
  let sepW = textWidth(sep)
  let pad = if fingers(): 8 else: 4
  var widths {.global.}: seq[int]          # (0.99.16: its room reused, not made each frame)
  widths.setLen(0)
  for i, p in parts: widths.add textWidth(p, bold = i == parts.high) + 2 * pad
  var first = 0
  var total = 0
  for i in countdown(parts.high, 0):
    total += widths[i] + (if i < parts.high: sepW else: 0)
    if total > r.w - 8 - textWidth("<<") - 2 * pad - sepW:
      first = i + 1
      break
  first = min(first, max(0, parts.high))
  var x = r.x + 2
  pushClip(inset(r, 1))
  if accessOn: accessBegin(arToolBar, "", r, takesLabel = true)
  if first > 0:
    let br = rect(x, r.y + 2, textWidth("<<") + 2 * pad, r.h - 4)
    let hit = interact(id + 99, br, focusable = false, enabled = enabled, holdToo = true)
    if hit.showsHover or hit.down: face(br, hit)
    text(br.x + pad, r.y + (r.h - FontH) div 2, inWay("<<"), (if newer: soft else: th.fieldText), true)
    if focused and st.caret < first: focusDots(inset(br, 1))
    if accessOn: accessNode(arButton, "Back", id = id + 99, r = br)
    if hit.clicked: result = first - 1
    x += br.w
    between()
    x += sepW
  for i in first .. parts.high:
    let br = rect(x, r.y + 2, widths[i], r.h - 4)
    let hit = interact(id + uint32(i), br, focusable = false, enabled = enabled, holdToo = true)
    let lastOne = i == parts.high
    if hit.showsHover or hit.down: face(br, hit)
    text(br.x + pad, r.y + (r.h - FontH) div 2, parts[i],
         if not enabled: th.gray elif not newer: th.fieldText
         elif lastOne or hit.showsHover: hereInk() else: soft, lastOne)
    if focused and st.caret == i: focusDots(inset(br, 1))
    if accessOn:
      accessNode(arButton, parts[i], id = id + uint32(i), r = br,
                 states = (if enabled: {} else: {asDisabled}))
    if hit.clicked: result = i
    x += br.w
    if not lastOne:
      between()
      x += sepW
  popClip()
  if accessOn: accessEnd()
  state(gid) = st
  if enabled and parts.len > 0: discard tabStop(gid, r)
  ui.lastId = id
  ui.lastRect = r

# ---- picture view ----------------------------------------------------------------------

proc imageView*(b: Bitmap; zoom: var float; height = -1; w = 0) =
  ## A picture to look at: fitted into the view while `zoom` is 0, else
  ## `zoom` screen pixels per picture pixel (1.0: actual size). The wheel
  ## zooms about the point under the mouse (+ / - / 0 with the focus, about
  ## the middle), a double click or double tap
  ## goes between fitted and actual size, dragging (a finger, the arrow
  ## keys) moves it.
  let r = place(if w > 0: w else: 0, if height < 0: fillH() else: height,
                fill = w <= 0)
  let id = idOf(zoom, "imageview")
  var st = state(id)
  let hit = interact(id, r, focusable = true)
  fill(r, th.shadow)
  sunken(r)
  if b == nil or b.w <= 0:
    ui.lastRect = r
    return
  let inner = inset(r, 1)
  let s = float(pxScale)
  var dw, dh: int
  if zoom <= 0:
    let k = min(inner.w / b.w, inner.h / b.h)
    let k2 = min(k, 1.0 / s * float(max(1, int(k * s))))  # whole steps when small
    let kk = if k * s >= 1: k2 else: k
    dw = max(1, int(b.w.float * kk))
    dh = max(1, int(b.h.float * kk))
  else:
    dw = max(1, int(b.w.float * zoom / s))
    dh = max(1, int(b.h.float * zoom / s))
  var ox = st.scrollX
  var oy = st.scrollY
  if canInput():
    if mouseIn(r) and wheeled() and not ui.wheelUsed:
      ui.wheelUsed = true
      let cur = if zoom <= 0: dw.float * s / b.w.float else: zoom
      # (the point of the picture under the mouse stays under it)
      let fx = (ui.mx - (inner.x + max(0, (inner.w - dw) div 2) - ox)).float / dw.float
      let fy = (ui.my - (inner.y + max(0, (inner.h - dh) div 2) - oy)).float / dh.float
      zoom = clamp(cur * pow(1.25, clamp(wheelTurns(), -1.0, 1.0)), 0.05, 16.0)
      dw = max(1, int(b.w.float * zoom / s))
      dh = max(1, int(b.h.float * zoom / s))
      ox = int(fx * dw.float) - (ui.mx - inner.x - max(0, (inner.w - dw) div 2))
      oy = int(fy * dh.float) - (ui.my - inner.y - max(0, (inner.h - dh) div 2))
    if hit.focused and not ui.keyUsed:
      case wayKey()
      of KeyPlus, KeyEqual:
        zoom = clamp((if zoom <= 0: dw.float * s / b.w.float else: zoom) * 1.25, 0.05, 16.0)
        ui.keyUsed = true
      of KeyMinus:
        zoom = clamp((if zoom <= 0: dw.float * s / b.w.float else: zoom) * 0.8, 0.05, 16.0)
        ui.keyUsed = true
      of Key0: zoom = 0; ui.keyUsed = true
      of KeyLeft: ox -= dp(40); ui.keyUsed = true
      of KeyRight: ox += dp(40); ui.keyUsed = true
      of KeyUp: oy -= dp(40); ui.keyUsed = true
      of KeyDown: oy += dp(40); ui.keyUsed = true
      else: discard
    # a double click or a double tap: fitted <-> actual size
    if hit.clicked and ui.clicks >= 2:
      zoom = if zoom <= 0: 1.0 else: 0
      ui.redraw = true
    if ui.active == id and ui.mouseDown and not ui.pressed:
      ox += st.aux - ui.mx
      oy += st.aux2 - ui.my
    if panIn(r):
      ui.panUsed = true
      ox += ui.panX
      oy += ui.panY
    st.aux = ui.mx
    st.aux2 = ui.my
    if hit.down or ui.active == id: ui.dragsActive = not finger()
  ox = clamp(ox, 0, max(0, dw - inner.w))
  oy = clamp(oy, 0, max(0, dh - inner.h))
  st.scrollX = ox
  st.scrollY = oy
  state(id) = st
  let x = inner.x + max(0, (inner.w - dw) div 2) - ox
  let y = inner.y + max(0, (inner.h - dh) div 2) - oy
  pushClip(inner)
  drawBitmap(rect(x, y, dw, dh), b)
  popClip()
  if accessOn:
    accessNode(arImage, "", id = id, r = r,
               help = $b.w & " x " & $b.h & (if zoom > 0: ", " & $int(zoom * 100 + 0.5) & "%" else: ""))
  ui.lastId = id
  ui.lastRect = r

# ---- progress ---------------------------------------------------------------------------

proc progressBox*(open: var bool; title, message: string; value: float;
                  detail = ""; canCancel = true): bool =
  ## A modal box with a progress bar while `open`; true (once) when the
  ## user cancels (Cancel or Esc).
  let was = open
  if beginDialog(open, title, 340):
    paragraph message
    progress(clamp(value, 0.0, 1.0))
    if detail.len > 0:
      var d = detail
      while d.len > 4 and textWidth(d) > available():
        d = "..." & d[min(d.len, 8) .. ^1]
      label d, color = secondaryText()
    if canCancel:
      row:
        spring()
        if button("Cancel", isDefault = true):
          open = false
          result = true
    wakeIn(30)
    endDialog()
  if was and not open and not result: result = true

# ---- splitter ---------------------------------------------------------------

var splitStack: seq[tuple[r: Rect; pos: int; vert: bool; id: Id; focused: bool; grab: Rect]]

proc splitThick(r: Rect; vert: bool): int =
  ## (how thick a split's bar is; 0.99.56: a foldable's hinge across it, all of the hinge)
  result = if fingers(): dp(10) else: dp(5)
  if foldCrosses(r):
    let h = foldState().hinge
    if vert and h.w > h.h: result = max(result, h.h)
    elif not vert and h.h > h.w: result = max(result, h.w)

proc splitRects(r: Rect; pos: int; vert: bool): tuple[a, bar, b: Rect] =
  let k = splitThick(r, vert)
  if vert:
    (rect(r.x, r.y, r.w, pos), rect(r.x, r.y + pos, r.w, k),
     rect(r.x, r.y + pos + k, r.w, r.h - pos - k))
  else:
    (rect(r.x, r.y, pos, r.h), rect(r.x + pos, r.y, k, r.h),
     rect(r.x + pos + k, r.y, r.w - pos - k, r.h))

proc beginPane(id: Id; a: Rect) =
  ## A pane of a split: content taller than it scrolls (its own scroll bar,
  ## the wheel, a finger), as an MDI window's does.
  let st = state(id)
  let over = st.aux != 0                 # (it was taller last frame)
  # (0.99.47, Jamra: a pane at the page's own margin runs on over it to the window's edge, and up to
  # the foot of a bar right above it: a bar in it, a row's face, end where the window does)
  var clip = a
  let r0 = a.x + a.w
  if a.x <= ui.winX + ui.safe.left + Pad + 1: clip.x = min(a.x, ui.winX)
  let r1 = if r0 >= ui.winX + ui.w - ui.safe.right - Pad - 1: max(r0, ui.winX + ui.w) else: r0
  clip.w = r1 - clip.x
  if a.y + a.h >= ui.bottom - Pad - 1: clip.h = max(clip.h, ui.winY + ui.h - clip.y)
  if barFoot.frame == ui.frameNo and barFoot.y in a.y - Gap - dp(6) .. a.y:
    clip.h += clip.y - barFoot.y
    clip.y = barFoot.y
  pushClip(clip)
  beginClipped()
  ui.focusRect = rect(0, 0, 0, 0)
  pushFrame(rect(a.x, a.y - (if over: st.scrollY else: 0),
                 a.w - (if over: SbW else: 0), a.h))
  beginArea(id)                          # (F6 goes from pane to pane)

proc endPane(id: Id; a: Rect) =
  endArea()
  let ch = popFrame()
  endClipped()
  popClip()
  var st = state(id)
  # (a pixel or two over, from rounding, is not worth a scroll bar)
  let maxY = if ch - a.h > dp(2): ch - a.h else: 0
  var y = clamp(st.scrollY, 0, maxY)
  if maxY > 0 and paneCovered.frame == ui.frameNo and intersect(paneCovered.r, a).w > a.w div 2:
    discard                            # (0.99.47: a card over it, `paneSheet`)
  elif maxY > 0:
    scrollWheel(id, y, maxY, a, 3 * ItemH)
    scrollPan(id, y, maxY, a)
    scrollTick(id, y, maxY)
    let f = wantSeen()                 # Tab to a widget out of view
    if f.w > 0:
      if f.y < a.y: y = clamp(y - (a.y + Pad - f.y), 0, maxY)
      elif f.y + f.h > a.y + a.h: y = clamp(y + (f.y + f.h + Pad - (a.y + a.h)), 0, maxY)
    scrollBarFor(id + 9, id, rect(a.x + a.w - SbW, a.y, SbW, a.h), true, y, maxY,
                 max(ItemH, a.h - ItemH), ItemH)
  let over = ord(maxY > 0)
  if y != st.scrollY or over != st.aux:
    st.scrollY = y
    st.aux = over
    ui.redraw = true
  state(id) = st

type SplitLook* = enum
  ## (0.99.38) How the bars of `split`, `vsplit` and `sidePane` look.
  slRaised    ## 3.1's: a raised bar in the face's colour
  slQuiet     ## the window's colour, a small grip in its middle lit under the pointer and while
              ## it is dragged -- a reader's split between a list and a page (Jamra's)
  slAuto      ## (0.99.45, the default) the look's: 3.1's raised bar in Classic; in the newer
              ## looks the window's colour, a hairline along it and a grip always seen in its
              ## middle -- the accent's under the pointer and while dragged

var splitLookNow = slAuto
var splitGrab = 0             # (how far into the bar it was taken: it stays under the finger there)

proc setSplitLook*(look: SplitLook) =
  ## (0.99.38) The split bars' look from now on, the app's (`slAuto`: the look's, the default --
  ## 0.99.45; `slRaised` 3.1's in every look).
  splitLookNow = look

proc splitLook*(): SplitLook = splitLookNow
  ## (0.99.38) The split bars' look (`setSplitLook`).

proc beginSplit*(pos: var int; height: int; vertical = false; minFirst = 0; minSecond = 0;
                 design = false; label = "") =
  ## Starts two panes (see `split` / `vsplit`): the first one's widgets
  ## follow, then `splitNext`, the second's, and `endSplit`. A pane whose
  ## content is taller than it scrolls. (0.99.46) `minFirst`, `minSecond`: the least each side is
  ## left (30 pixels when 0); `design`: `pos` and both in design pixels -- the same share on every
  ## screen, and what an app keeps in its settings --, else logical ones; `label`: what a screen
  ## reader calls the bar. The bar is a stop of Tab and a slider to a screen reader: the arrows
  ## move it (Shift: further), Home and End to its ends; a finger takes it from 14 points beside it.
  let r = place(0, if height < 0: fillH() else: height, fill = true)
  let total = if vertical: r.h else: r.w
  let k = splitThick(r, vertical)
  template px(v: int): int = (if design: dp(v) else: v)
  # (0.99.46: when both leasts don't fit, the first side gives way)
  let least = if minFirst > 0: px(minFirst) else: 30
  let most = max(min(least, total - k), total - k - (if minSecond > 0: px(minSecond) else: 30))
  let before = pos
  var at = clamp(px(pos), min(least, most), most)
  # (0.99.44: a foldable half open, its fold across the split: the divider on the fold, each pane
  # on one side of it -- as a book's two pages; 0.99.56: it stays there, and `pos` as the app had it: the
  # phone open flat again, the panes are as they were)
  var onFold = -1
  if foldCrosses(r):
    let f = foldState()
    if not vertical and f.hinge.h > f.hinge.w: onFold = f.hinge.x + f.hinge.w div 2 - r.x - k div 2
    elif vertical and f.hinge.w > f.hinge.h: onFold = f.hinge.y + f.hinge.h div 2 - r.y - k div 2
  if onFold >= 0:
    onFold = clamp(onFold, min(least, most), most)
    at = onFold
  let id = idOf(pos, "split")
  let bar = splitRects(r, at, vertical).bar
  # (what takes the press: the bar and a little beside it -- a finger's 14 points each side, over
  # what the panes have there)
  let wide = if fingers() or fingersSeen: dp(14) else: dp(2)
  let grab = if vertical: rect(bar.x, bar.y - wide, bar.w, bar.h + 2 * wide)
             else: rect(bar.x - wide, bar.y, bar.w + 2 * wide, bar.h)
  let hit = interact(id, grab, focusable = false, drags = true)
  if onFold < 0 and (hit.hover or hit.dragging): ui.cursor = if vertical: curSizeNS else: curSizeWE
  if hit.dragging and onFold < 0:
    if ui.pressed:
      splitGrab = (if vertical: ui.my - r.y else: ui.mx - r.x) - at
      ui.focus = id
      ui.focusCues = false
    keepPress()
    at = clamp((if vertical: ui.my - r.y else: ui.mx - r.x) - splitGrab, min(least, most), most)
  # (the keyboard: a stop of its own, between its panes -- `splitNext` --, the arrows along it)
  let focused = ui.focus == id
  if focused and canInput() and not ui.keyUsed and onFold < 0:
    let step = dp(if ShiftPressed in ui.mods: 48 else: 12)
    let (less, more) = if vertical: (KeyUp, KeyDown) elif ui.rtl: (KeyRight, KeyLeft) else: (KeyLeft, KeyRight)
    var to = at
    if ui.key == less: to = at - step
    elif ui.key == more: to = at + step
    elif ui.key == KeyHome: to = 0
    elif ui.key == KeyEnd: to = total
    if to != at:
      ui.keyUsed = true
      ui.redraw = true
      at = clamp(to, min(least, most), most)
  if accessOn and accessValueFor(id):
    at = clamp(px(int(accessSet.num)), min(least, most), most)
  # (kept as the app has it: in design pixels a half of one is not a move)
  let kept = if onFold >= 0: pos
             elif design: (if at == clamp(dp(before), min(least, most), most): (if dp(before) == at: before else: at * 100 div max(1, dp(100)))
                         else: at * 100 div max(1, dp(100)))
             else: at
  if kept != pos: pos = kept
  if accessOn:
    accessNameOr(if label.len > 0: tr(label) else: tr("Split"))
    let n = accessNode(arSlider, value = $pos, id = id, r = bar)
    accessRange(n, float(if design: least * 100 div max(1, dp(100)) else: least),
                float(if design: most * 100 div max(1, dp(100)) else: most), float(pos))
  splitStack.add (r, at, vertical, id, focused, grab)
  beginPane(id + 101, splitRects(r, at, vertical).a)

proc splitNext*() =
  ## Ends the first pane of a `beginSplit` and starts the second.
  let t = splitStack[^1]
  let (a, bar, b) = splitRects(t.r, t.pos, t.vert)
  endPane(t.id + 101, a)
  tabStop(t.id, bar, first = false)
  if splitLookNow == slAuto and glassLook():
    # (0.99.45: the look's -- a hairline along it, a grip in its middle seen at rest, as a
    # finger needs it; lit under the pointer and while dragged)
    fill(bar, th.window)
    let line = if glossLook(): mixColor(th.window, th.text, 0.22) else: glassHair()
    if t.vert: hline(bar.x, bar.y + bar.h div 2, bar.w, line)
    else: vline(bar.x + bar.w div 2, bar.y, bar.h, line)
    let lit = ui.active == t.id or (canInput() and mouseIn(bar))
    let c = if lit: accentColor() else: mixColor(th.window, th.text, 0.36)
    let gl = if fingers(): dp(40) else: dp(32)
    let gt = max(3, min(dp(4), (if t.vert: bar.h else: bar.w) - 1))
    let g = if t.vert: rect(bar.x + (bar.w - gl) div 2, bar.y + (bar.h - gt) div 2, gl, gt)
            else: rect(bar.x + (bar.w - gt) div 2, bar.y + (bar.h - gl) div 2, gt, gl)
    roundRect(g, float(gt) / 2, c)
    if t.focused: focusHalo(g, float(gt) / 2, gap = dp(2))
  elif splitLookNow == slQuiet:
    fill(bar, th.window)
    let lit = ui.active == t.id or (canInput() and mouseIn(bar))
    let c = if lit: accentColor() else: mixColor(th.window, th.text, 0.28)
    let (gl, gt) = (dp(28), max(2, min(dp(3), (if t.vert: bar.h else: bar.w) - 2)))
    let g = if t.vert: rect(bar.x + (bar.w - gl) div 2, bar.y + (bar.h - gt) div 2, gl, gt)
            else: rect(bar.x + (bar.w - gt) div 2, bar.y + (bar.h - gl) div 2, gt, gl)
    roundRect(g, float(gt) / 2, c)
  else:
    fill(bar, th.face)
    raised(bar, 1)
    if t.focused: focusDots(bar)
  beginPane(t.id + 102, b)

proc endSplit*() =
  ## Ends a `beginSplit`.
  let t = splitStack.pop()
  endPane(t.id + 102, splitRects(t.r, t.pos, t.vert).b)
  # (0.99.46: its bar on top of what the panes have beside it: a finger's width of it is its)
  hitOnTop(t.id, t.grab)

template split*(pos: var int; height: int; left, right: untyped) =
  ## Two panes side by side; drag the bar between them (`pos` is its x).
  ##
  ## .. code-block:: nim
  ##   split(listW, 300):
  ##     listbox items, sel, rows = -1
  ##   do:
  ##     editArea text, lines = -1
  beginSplit(pos, height)
  left
  splitNext()
  right
  endSplit()

template split*(pos: var int; height, minLeft, minRight: int; left, right: untyped) =
  ## (0.99.46) `split` with the least each side is left: `pos` and both in design pixels, as a
  ## row's widths are -- `split(listW, -1, 240, 400): ... do: ...`: a list never under 240, the page
  ## beside it never under 400, on every screen.
  beginSplit(pos, height, minFirst = minLeft, minSecond = minRight, design = true)
  left
  splitNext()
  right
  endSplit()

template vsplit*(pos: var int; height, minUpper, minLower: int; upper, lower: untyped) =
  ## (0.99.46) `vsplit` with the least each side is left, all in design pixels.
  beginSplit(pos, height, true, minFirst = minUpper, minSecond = minLower, design = true)
  upper
  splitNext()
  lower
  endSplit()

template vsplit*(pos: var int; height: int; upper, lower: untyped) =
  ## Two panes above each other; drag the bar between them.
  beginSplit(pos, height, true)
  upper
  splitNext()
  lower
  endSplit()

proc splitBar*(): int =
  ## The thickness of the bar of `split` and `vsplit`.
  if fingers(): dp(10) else: dp(5)

proc paneBeside*(paneW: int; minMain = 320): bool =
  ## A pane `paneW` logical pixels wide fits beside content that needs
  ## `minMain` (not on phones held upright).
  not isCompact() and available() >= dp(paneW + minMain) + splitBar()

template sidePane*(show: bool; paneW, paneH: var int; main, pane: untyped) =
  ## `main` with a `pane` beside it (`paneW` wide, in design pixels) when
  ## there is room, else under it (`paneH` tall): the details pane of an
  ## explorer, the inspector of an editor. Dragging the bar between them
  ## changes `paneW` or `paneH` (keep them in the app's settings).
  ##
  ## .. code-block:: nim
  ##   sidePane(showDetails, detailsW, detailsH):
  ##     listbox items, sel, rows = -1
  ##   do:
  ##     factList(details(items[sel]))
  if not show:
    main
  elif paneBeside(paneW):
    let total = available()
    let wanted = max(dp(200), total - dp(paneW) - splitBar())
    # (0.99.42: the bar's place kept for `paneW` -- `keptCopy` --, not a copy made in the frame:
    # its place gave the bar its id)
    let at = addr keptCopy(paneW, wanted, "sidepane")
    split(at[], -1):
      main
    do:
      pane
    if at[] != wanted:
      paneW = max(120, int(float(total - at[] - splitBar()) / max(0.1, ui.k)))
  else:
    let total = fillH()
    let wanted = max(dp(120), total - dp(paneH) - splitBar())
    let at = addr keptCopy(paneH, wanted, "sidepane")
    vsplit(at[], total):
      main
    do:
      pane
    if at[] != wanted:
      paneH = clamp(int(float(total - at[] - splitBar()) / max(0.1, ui.k)), 60, 2000)

# ---- check list ----------------------------------------------------------------

proc checkList*(items: openArray[string]; checked: var seq[bool]; rows = 6;
                w = 0; enabled = true): bool {.discardable.} =
  ## A list with a check box on each item: a click, a tap or Space flips
  ## the item; Up, Down, Page Up, Page Down, Home, End move.
  if checked.len != items.len: checked.setLen(items.len)
  let rowH = max(ItemH, 16)
  let h = if rows < 0: fillH() else: rows * rowH + 2
  let r = place(if w > 0: w else: 0, h, fill = w <= 0)
  let id = idOf(checked, "checklist")
  var st = state(id)
  let n = items.len
  let viewH = max(1, r.h - 2)
  let vis = max(1, viewH div rowH)
  let maxOff = max(0, n * rowH - viewH)          # (scrolled by the pixel)
  var off = clamp(st.scrollY, 0, maxOff)
  let bar = maxOff > 0
  if bar:
    scrollBarFor(id + 9, id, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH), rowH, enabled,
                 paint = not glassLook())
  let area = if bar: rect(r.x, r.y, r.w - barRoom(), r.h) else: r
  let hit = interact(id, area, enabled = enabled)
  if hit.focused: focusFrame(r)
  var cur = clamp(st.caret, 0, max(0, n - 1))
  if accessPress != 0 and enabled:
    # (a screen reader pressed an item: it flips)
    for i in 0 ..< n:
      if accessPress == accessSubId(id, i):
        accessPress = 0
        cur = i
        checked[i] = not checked[i]
        result = true
        ui.focus = id
        break
  if enabled and canInput():
    scrollWheel(id, off, maxOff, r, 3 * rowH)
    scrollPan(id, off, maxOff, r)
    if tapped(id, hit):
      let i = (ui.my - r.y - 1 + off) div rowH
      if i >= 0 and i < n:
        cur = i
        checked[i] = not checked[i]
        result = true
        if not finger(): listSweep = (id, checked[i], i)
    if listSweep.id == id:
      # (0.99.49: the mouse dragged on over the others: they become what the first did)
      if not ui.mouseDown: listSweep.id = 0
      else:
        let to = clamp((ui.my - r.y - 1 + off) div rowH, 0, n - 1)
        for i in min(listSweep.row, to) .. max(listSweep.row, to):
          if i < n and checked[i] != listSweep.on:
            checked[i] = listSweep.on
            result = true
        listSweep.row = to
        cur = to
    if hit.focused and n > 0:
      case ui.key
      of KeyUp: cur = max(0, cur - 1); ui.keyUsed = true
      of KeyDown: cur = min(n - 1, cur + 1); ui.keyUsed = true
      of KeyHome: cur = 0; ui.keyUsed = true
      of KeyEnd: cur = n - 1; ui.keyUsed = true
      of KeyPageUp: cur = max(0, cur - vis + 1); ui.keyUsed = true
      of KeyPageDown: cur = min(n - 1, cur + vis - 1); ui.keyUsed = true
      of KeySpace:
        checked[cur] = not checked[cur]
        result = true
        ui.keyUsed = true
      else: discard
      if ui.keyUsed: scrollShow(id, off, cur * rowH, (cur + 1) * rowH, viewH, maxOff)
  scrollTick(id, off, maxOff)
  st.caret = cur
  st.scrollY = off
  state(id) = st
  let face = beginView((if glassLook(): r else: area), th.field, enabled)   # (0.99.49: round its bar too)
  if bar and glassLook(): scrollBarPaint(id + 9, viewBar(r), true, off, maxOff, max(rowH, viewH - rowH), enabled)
  pushClip(inset(area, 1))
  let top = off div rowH
  for i in top ..< min(n, top + vis + 2):
    let y = r.y + 1 + i * rowH - off
    let bs = dp(13)
    let b = rect(area.x + (if glassLook(): dp(9) else: 4), y + (rowH - bs) div 2, bs, bs)   # (0.99.49)
    checkbox(b, checked[i], false, enabled)
    text(b.x + bs + dp(6), y + (rowH - FontH) div 2, items[i],
         if enabled: th.fieldText else: th.gray)
    if hit.focused and i == cur:
      dots(rect(b.x + bs + dp(4), y + 1, textWidth(items[i]) + 4, rowH - 2), th.fieldText)
  popClip()
  endView(face)
  if accessOn:
    # (a list of check boxes)
    accessBegin(arList, "", area, id, (if enabled: {} else: {asDisabled}), takesLabel = true)
    for i in top ..< min(n, top + vis + 2):
      let k = accessNode(arCheckBox, items[i], id = accessSubId(id, i),
                         r = rect(area.x + 1, r.y + 1 + i * rowH - off, area.w - 2, rowH),
                         states = (if checked[i]: {asChecked} else: {}) +
                                  (if enabled: {} else: {asDisabled}))
      accessItem(k, i + 1, n)
      if hit.focused and i == cur: accessFocus(k)
    accessEnd()
  ui.lastId = id
  ui.lastRect = r                      # (0.99.49: all of it, its scroll bar too)

# ---- number fields -----------------------------------------------------------------

when not defined(js):
  proc cSnprintf(buf: cstring; n: csize_t; fmt: cstring): cint {.importc: "snprintf", header: "<stdio.h>",
                                                                  varargs.}

proc addNumber*(s: var string; v: float; decimals = 2; thousands = true) =
  ## (0.99.17) `formatNumber(v, decimals, thousands)` added to `s`, nothing made on the way: a
  ## grid's cells and a status line written in place each frame (`grid`'s `into`).
  case classify(v)
  of fcNan: (s.add "NaN"; return)
  of fcInf: (s.add "Inf"; return)
  of fcNegInf: (s.add "-Inf"; return)
  else: discard
  let d = clamp(decimals, 0, 12)
  var buf: array[400, char]          # (1e308 and 12 places fit)
  var n: int
  when defined(js):
    let t = formatFloat(abs(v), ffDecimal, d)
    n = min(t.len, buf.len)
    for i in 0 ..< n: buf[i] = t[i]
  else:
    # (formatFloat's own way: "%.<d>f")
    n = clamp(int(cSnprintf(cast[cstring](addr buf[0]), csize_t(buf.len), "%.*f", cint(d), abs(v))), 0,
              buf.len - 1)
  if n > 0 and buf[n - 1] == '.': dec n     # formatFloat(12, ffDecimal, 0) is "12."
  var dot = n
  for i in 0 ..< n:
    if buf[i] in {'.', ','}:                 # (a locale's comma: the point)
      buf[i] = '.'
      dot = i
      break
  if v < 0:
    for i in 0 ..< n:
      if buf[i] in {'1' .. '9'}:
        s.add '-'
        break
  for i in 0 ..< dot:
    if thousands and i > 0 and (dot - i) mod 3 == 0: s.add ','
    s.add buf[i]
  for i in dot ..< n: s.add buf[i]

proc formatNumber*(v: float; decimals = 2; thousands = true): string =
  ## 1234.5 -> "1,234.50". `decimals` is taken as 0 to 12; NaN and the
  ## infinities come out as "NaN", "Inf" and "-Inf". In place: `addNumber`.
  result = ""
  result.addNumber(v, decimals, thousands)

var numberText: string           # (parseNumber's, kept: a field with the focus reads its text each frame)

proc parseNumber*(s: string; v: var float): bool =
  ## Reads "1,234.50" (thousands separators ignored) into `v`; false (and
  ## `v` left alone) when it is not a number -- NaN and infinities are not.
  ## (0.99.17: nothing made to read it -- a number field with the focus read it every frame)
  var a = 0
  var b = s.high
  while a <= b and s[a] in Whitespace: inc a
  while b >= a and s[b] in Whitespace: dec b
  numberText.setLen(0)
  for i in a .. b:
    if s[i] != ',': numberText.add s[i]
  if numberText.len == 0: return false
  var x: float
  if parseutils.parseFloat(numberText, x) != numberText.len: return false
  if classify(x) in {fcNan, fcInf, fcNegInf}: return false
  v = x
  true

proc numberAt(id: Id; v: var float; decimals, w: int; lo, hi: float;
              thousands, enabled: bool; h = 0; uiFontH = 0): bool =
  let r = place(w, if h > 0: h else: EditH + (if uiFontH > 0: max(0, FontH - uiFontH) else: 0))
  let editId = id + 31
  # (0.99.17: its state where it is kept, not copied -- and the number made text again only when
  # it changed: a form of numbers made each one text every frame, at rest too)
  template st: untyped = state(id)
  let decimals = clamp(decimals, 0, 12)
  let shown = hash((cast[int64](v), decimals, thousands)) or 1
  if ui.focus != editId:
    if st.aux2 != shown or st.buf.len == 0:
      st.buf = formatNumber(v, decimals, thousands)
      st.aux2 = shown
  else:
    st.aux2 = 0                               # (typed in: made again when the focus leaves)
    # (`v` set by the app while the field has the focus -- a form cleared
    # after Add: the field shows it; what is being typed, a number not
    # taken yet, stays)
    var x: float
    if parseNumber(st.buf, x) and x >= lo and x <= hi and x != v:
      st.buf = formatNumber(v, decimals, false)
      st.aux = 2                              # (selected: typing replaces it)
  var buf = move st.buf
  if editAt(editId, buf, r, false, false, enabled,
            NumberSumChars + {'.', ','}, right = true):
    var x: float
    if evalNumber(buf, x) and x >= lo and x <= hi and x != v:
      v = x
      result = true
  # (the focus come, by a click or by Tab: the whole number selected, so
  # what is typed replaces it -- not "12.5" typed before "0.00")
  let focused = ui.focus == editId
  if not focused: st.aux = 0
  elif st.aux == 0: st.aux = 2                # (just come: select when the button is up)
  if st.aux == 2 and not ui.mouseDown:
    var es = state(editId)
    es.anchor = 0
    es.caret = buf.len
    state(editId) = es
    st.aux = 1
  st.buf = move buf

proc numberEdit*(v: var float; decimals = 2; w = 110; lo = NegInf;
                 hi = Inf; thousands = true;
                 enabled = true; h = 0; style = TextStyle()): bool {.discardable.} =
  ## A right-aligned number field; shows `decimals` places (0 to 12) and
  ## thousands separators when it does not have the focus. Only numbers
  ## from `lo` to `hi` are taken (true when `v` changed); a little sum typed
  ## ("12.5*4", `evalNumber`) is taken as the number it makes. Clicking or
  ## tabbing into it selects the number, so typing replaces it. `style`:
  ## its digits' (large, bold); the field grows with them, or to `h`.
  let uiFontH = FontH
  if not ui.nextKeyboard.set: textKeyboard(kbDecimal)           # (digits and the point)
  withTextStyle(style):
    result = numberAt(idOf(v, "number"), v, decimals, w, lo, hi, thousands, enabled, h, uiFontH)

proc intEdit*(v: var int; w = 80; lo = low(int); hi = high(int);
              thousands = false; enabled = true; h = 0;
              style = TextStyle()): bool {.discardable.} =
  ## A right-aligned whole-number field. Only whole numbers from `lo` to
  ## `hi` are taken (true when `v` changed); clicking or tabbing into it
  ## selects the number, so typing replaces it. `style` and `h` as
  ## `numberEdit`'s.
  var f = v.float
  let uiFontH = FontH
  if not ui.nextKeyboard.set: textKeyboard(if lo < 0: kbDecimal else: kbNumber)   # (digits)
  # (a float as large as high(int) is past it: it would not convert)
  withTextStyle(style):
    if numberAt(idOf(v, "int"), f, 0, w, lo.float, hi.float, thousands,
                enabled, h, uiFontH) and f == round(f) and f >= low(int).float and
       f < high(int).float:
      v = clamp(int(f), lo, hi)
      result = true

proc typeNumber*(id: Id; v: var int; w, lo, hi: int; start: bool): bool =
  ## (0.99.52, for a control whose number is typed after a press on it: `settingSlider`'s) A field `w` wide for
  ## `v`, the id given; `start`: it takes the keyboard now, its number selected. While it has it `ui.focus` is
  ## `id + 31`.
  if start:
    state(id).aux = 2
    state(id).aux2 = 0
    state(id).buf = ""
    ui.focus = id + 31
  var f = v.float
  if not ui.nextKeyboard.set: textKeyboard(if lo < 0: kbDecimal else: kbNumber)
  if numberAt(id, f, 0, w, lo.float, hi.float, false, true) and f == round(f):
    v = clamp(int(f), lo, hi)
    result = true

# ---- numbers dragged (0.99.34) -------------------------------------------------------

var dragFrom: tuple[id: Id; v: float; x: int; moved: bool]   # (the drag going on: one at a time)

proc axisColor*(label: string): Color =
  ## (0.99.34) The colour of an axis's tab (`dragNumber`): X red, Y green, Z blue, W and any other
  ## the accent's.
  case label.toUpperAscii
  of "X", "R": Color(r: 214, g: 64, b: 56, a: 255)
  of "Y", "G": Color(r: 72, g: 160, b: 64, a: 255)
  of "Z", "B": Color(r: 56, g: 112, b: 214, a: 255)
  else: accentColor()

proc dragNumberOf(v: var float; id: Id; speed: float; lo, hi: float; decimals, w: int;
                  label: string; enabled: bool): bool

proc dragNumber*(v: var float; speed = 0.1; lo = NegInf; hi = Inf; decimals = 2; w = 80;
                 label = ""; enabled = true): bool {.discardable.} =
  ## (0.99.34) A number dragged across: right more, left less, `speed` a pixel (Shift ten times
  ## as fast, Alt a tenth, Ctrl from one round number to the next: 0.99.49) -- a position's, a size's, a strength's, as an editor's inspector has
  ## them. A click without a drag (or Enter) types in it (`numberEdit`'s field: Enter or a click
  ## away takes it, Esc leaves it); with the keyboard the arrows step it. `label`: a tab at its
  ## left ("X": red, "Y": green, "Z": blue -- `axisColor`). Kept from `lo` to `hi`, shown and kept
  ## to `decimals` places. True when `v` changed.
  dragNumberOf(v, idOf(v, "dragnum"), speed, lo, hi, decimals, w, label, enabled)

proc dragNumberOf(v: var float; id: Id; speed: float; lo, hi: float; decimals, w: int;
                  label: string; enabled: bool): bool =
  ## (`dragNumber`, its id given: `dragNumbers`' each of its numbers', 0.99.40 -- not the address
  ## of the float it copies each into, which a build may move from frame to frame: the sanitizers'
  ## did, and a click on one was a press on another)
  let typeId = id + 7
  let editId = typeId + 31
  let d = clamp(decimals, 0, 12)
  let unit = pow(10.0, float(d))
  template kept(x: float): float = clamp(round(x * unit) / unit, lo, hi)
  if state(id).aux == 1:
    # (typed in: the number field, until Enter or Esc -- the keyboard back on the number to drag
    # -- or the focus leaves it)
    if ui.focus == editId or state(typeId).aux == 2:
      let had = ui.focus == editId
      if had: ui.takesEnter = true            # (Enter takes the number typed: the default button leaves it)
      let enter = had and not ui.keyUsed and ui.key in {KeyEnter, KeyEsc}
      if enter and ui.key == KeyEsc: ui.keyUsed = true       # (Esc: the number as it was typed so far)
      result = numberAt(typeId, v, d, w, lo, hi, false, enabled)
      if result: v = kept(v)
      if enter or (had and ui.focus == 0):
        ui.keyUsed = ui.keyUsed or enter
        ui.focus = id
        state(id).aux = 0
        ui.redraw = true
      return
    state(id).aux = 0
  let r = place(w, EditH)
  let hit = interact(id, r, enabled = enabled)
  if enabled and (hit.hover or ui.active == id): ui.cursor = curSizeWE
  var nv = v
  if enabled and hit.down and ui.pressed: dragFrom = (id, v, ui.mx, false)
  if enabled and dragFrom.id == id and hit.dragsAlong(id) and ui.mouseDown:
    let dx = ui.mx - dragFrom.x
    if abs(dx) > dp(2): dragFrom.moved = true
    if dragFrom.moved:
      let k = if ShiftPressed in ui.mods: 10.0 elif AltPressed in ui.mods: 0.1 else: 1.0
      nv = dragFrom.v + float(dx) * speed * k
      if CtrlPressed in ui.mods and speed > 0:
        # (0.99.49: Ctrl: from one round number to the next, ten steps apart)
        let q = speed * 10
        nv = round(nv / q) * q
      nv = kept(nv)
  if hit.focused: ui.takesEnter = true      # (Enter types in it: a default button leaves it, #9)
  if hit.clicked and dragFrom.id == id and not dragFrom.moved or
     (hit.focused and not ui.keyUsed and ui.key == KeyEnter):
    # (a click, not a drag: typed in, the number selected)
    ui.keyUsed = ui.keyUsed or ui.key == KeyEnter
    state(id).aux = 1
    state(typeId).aux = 2
    ui.focus = editId
    ui.redraw = true
  if not ui.mouseDown and dragFrom.id == id: dragFrom.id = 0
  if enabled and hit.focused and not ui.keyUsed:
    let step = max(speed, 1 / unit) * (if ShiftPressed in ui.mods: 10.0 else: 1.0)
    case wayKey()
    of KeyLeft, KeyDown: nv = kept(v - step); ui.keyUsed = true
    of KeyRight, KeyUp: nv = kept(v + step); ui.keyUsed = true
    of KeyHome:
      if lo > NegInf: nv = lo; ui.keyUsed = true
    of KeyEnd:
      if hi < Inf: nv = hi; ui.keyUsed = true
    else: discard
  if accessOn and enabled and accessValueFor(id): nv = kept(accessSet.num)
  if nv != v and nv == nv:
    v = nv
    result = true
  # (its face: a field, the axis's tab at its left, the number in its middle)
  fieldFace(r, if enabled: th.field else: th.window, enabled, hit.focused, hit.showsHover)
  var inner = r
  if label.len > 0:
    let tw = textWidth(label) + dp(8)
    let tab = rect(r.x + 2, r.y + 2, tw, r.h - 4)
    let c = if enabled: axisColor(label) else: th.gray
    if glassLook(): roundRect(tab, float(tab.h) / 2, c) else: fill(tab, c)
    text(tab.x + (tab.w - textWidth(label)) div 2, tab.y + (tab.h - FontH) div 2, label,
         inkOver(c, Color(r: 255, g: 255, b: 255, a: 255)), bold = true)
    inner.x = tab.x + tab.w
    inner.w = r.x + r.w - inner.x
  let s = formatNumber(v, d, false)
  pushClip(inset(r, 1))
  text(inner.x + (inner.w - textWidth(s)) div 2, r.y + (r.h - FontH) div 2, s,
       if enabled: th.fieldText else: th.gray)
  popClip()
  if hit.focused and not ui.touch: focusDots(inset(r, 2))
  if accessOn:
    let k = accessNode(arSpinButton, label, value = s, id = id, r = r,
                       states = (if enabled: {} else: {asDisabled}))
    accessRange(k, (if lo > NegInf: lo else: -1e9), (if hi < Inf: hi else: 1e9), v, max(speed, 1 / unit))

proc dragNumbers*[T: SomeFloat](v: var openArray[T]; speed = 0.1; lo = NegInf; hi = Inf;
                                decimals = 2; w = 0; labels = "XYZW"; enabled = true): bool {.discardable.} =
  ## (0.99.34) Two to four `dragNumber`s side by side, one for each of `v` -- a point's x and y, a
  ## size, a colour's or a rotation's x, y, z (and w) --, `labels`' letters on their tabs (""
  ## none), `w` the whole row's width (0: the room there is). True when any changed.
  let n = v.len
  if n == 0: return
  let gap = dp(4)
  let whole = if w > 0: w else: available()
  let each = max(dp(40), (whole - gap * (n - 1)) div n)
  row:
    for i in 0 ..< n:
      var x = float(v[i])
      let lab = if i < labels.len: $labels[i] else: ""
      withId(i):
        if dragNumberOf(x, idOf(v[i], "dragnum"), speed, lo, hi, decimals, each, lab, enabled):
          v[i] = T(x)
          result = true

# ---- auto-complete combo ------------------------------------------------------------

proc comboEdit*(text: var string; items: openArray[string]; w = 0;
                enabled = true): bool {.discardable.} =
  ## A text field that suggests matching `items` as you type (or lists
  ## them all from its button, Alt+Down, F4, or Enter when nothing was
  ## typed; F4, Alt+Up or Esc close it). Up/Down, Enter, Esc work in the
  ## list; none is picked until Down (or the mouse) points at one, so Enter
  ## on its own keeps what was typed -- and is then the app's or the default
  ## button's, as in any text box (0.99.50).
  let r = place(if w > 0: w else: 160, EditH)
  let id = idOf(text, "comboedit")
  let editId = id + 31
  var st = state(id)
  let field = rect(r.x, r.y, r.w - SbW + 1, r.h)
  let btn = rect(r.x + r.w - SbW, r.y, SbW, r.h)
  let live = canInput()          # before the list goes to the popup layer
  let home = layer()
  # (Enter opens its list, or picks: #9. After something was typed -- `anchor` 1 -- it is the text's: a
  # path typed whole in the path bar opened the list instead of going there, 0.99.50)
  if ui.focus != editId: st.anchor = 0
  if enabled and ui.focus == editId and (st.aux == 1 or st.anchor == 0): ui.takesEnter = true
  if enabled and takePressIn(btn):
    st.aux = 1 - st.aux
    st.aux2 = 1
    st.caret = -1
    ui.focus = editId
  elif enabled and live and ui.focus == editId and not ui.keyUsed and st.aux == 0 and
       ((ui.key == KeyDown and AltPressed in ui.mods) or ui.key == KeyF4 or
        (ui.key == KeyEnter and st.anchor == 0)):
    # (the whole list from the keyboard)
    st.aux = 1
    st.aux2 = 1
    st.caret = -1
    ui.keyUsed = true
    ui.redraw = true
  # (0.99.46: one box, its chevron in it, in the newer looks)
  let one = glassLook() and not glossLook() and not fieldStyle.styleOn
  if one: fieldFace(r, th.field, enabled, ui.focus == editId, hot = enabled and hovered(r))
  if editAt(editId, text, if one: rect(field.x + dp(8), field.y, field.w - dp(16), field.h) else: field,
            false, false, enabled, frameless = one):
    result = true
    st.aux = 1
    st.aux2 = 0
    st.caret = -1
    st.anchor = 1
  if ui.focus != editId: st.aux = 0
  var list: seq[int]
  if st.aux == 1:
    let q = unicode.toLower(text)
    for i, it in items:
      if st.aux2 == 1 or q.len == 0 or unicode.toLower(it).contains(q):
        list.add i
    if list.len == 0 or (list.len == 1 and items[list[0]] == text and
                         st.aux2 == 0):
      st.aux = 0
  if one:
    boxChevron(rect(r.x + r.w - dp(33), r.y + dp(4), dp(29), r.h - dp(8)), hovered(btn), st.aux == 1, enabled)
  else:
    buttonFace(btn, st.aux == 1, rounded = false, bevel = 1)
    let o = if st.aux == 1: 1 else: 0
    let c = if enabled: th.frame else: th.gray
    arrow(btn.x + btn.w div 2 + o, btn.y + btn.h div 2 - 2 + o, dDown, c)
    hline(btn.x + btn.w div 2 - 3 + o, btn.y + btn.h div 2 + 3 + o, 7, c)
  if st.aux == 1:
    let vis = min(list.len, 8)
    let viewH = vis * ItemH
    let maxOff = max(0, list.len * ItemH - viewH)   # (scrolled by the pixel)
    var hi = if st.caret < 0: -1 else: clamp(st.caret, 0, list.high)
    var off = clamp(st.scrollY, 0, maxOff)
    var pick = -1
    var keyMoved = false
    if ui.focus == editId and live and not ui.keyUsed and
       (dropKey() or (ui.key == KeyUp and AltPressed in ui.mods)):
      st.aux = 0                       # (F4, Alt+Down, Alt+Up close it, as Esc does)
      ui.keyUsed = true
      ui.redraw = true
    if ui.focus == editId and live and not ui.keyUsed:
      case ui.key
      of KeyDown: hi = min(list.high, hi + 1); ui.keyUsed = true; keyMoved = true
      of KeyUp: hi = max(-1, hi - 1); ui.keyUsed = true; keyMoved = true
      of KeyEnter:
        if hi >= 0:
          pick = list[hi]
          ui.keyUsed = true
        else: st.aux = 0               # Enter is for the text as typed
      of KeyEsc:
        st.aux = 0
        ui.keyUsed = true
      else: discard
    var pr = rect(r.x, r.y + r.h - 1, r.w, vis * ItemH + 2)
    if pr.y + pr.h > ui.h: pr.y = r.y - pr.h + 1
    pushLayer(LayerPopup)
    ui.overlayNow = pr
    ui.overlayLayerNow = home
    ui.overlayOwner = true
    if live:
      if ui.pressed: comboPanned = false
      scrollWheel(id, off, maxOff, pr, 3 * ItemH)
      if scrollPan(id, off, maxOff, pr): comboPanned = true   # (no pick on release)
    if live and mouseIn(pr):
      let i = (ui.my - pr.y - 1 + off) div ItemH
      if i >= 0 and i < list.len:
        if ui.mouseMoved: hi = i
        if (if finger(): ui.released and not comboPanned and not scrollCaught()
            else: ui.pressed):
          pick = list[i]
          ui.pressUsed = true
    elif ui.pressed and not mouseIn(r): st.aux = 0
    if keyMoved and hi >= 0:
      scrollShow(id, off, hi * ItemH, (hi + 1) * ItemH, viewH, maxOff)
    elif hi >= 0 and not scrolling(id) and not mouseIn(pr):
      off = clamp(clamp(off, (hi + 1) * ItemH - viewH, hi * ItemH), 0, maxOff)
    scrollTick(id, off, maxOff)
    if st.aux == 1:
      dropFace(pr)                       # (0.99.46: the look's own, as `combo`'s)
      pushClip(inset(pr, 1))
      let top = off div ItemH
      let inX = if one and lumenLook(): dp(16) elif glassLook(): dp(8) else: 2
      for k in top ..< min(list.len, top + vis + 1):
        let ir = rect(pr.x + 1, pr.y + 1 + k * ItemH - off, pr.w - 2, ItemH)
        if k == hi:
          if glassLook(): selectFill(ir, glow = true) else: fill(ir, th.select)
        text(ir.x + inX, itemTextY(ir.y), items[list[k]],
             if k != hi: th.fieldText elif glassLook(): selectInk(glow = true) else: th.selectText)
      popClip()
      if accessOn:
        # (the open list and the items it shows; a screen reader's press
        # on one picks it)
        accessBegin(arList, id = id, r = pr)
        for k in top ..< min(list.len, top + vis + 1):
          let iid = accessSubId(id, k)
          if accessPress != 0 and accessPress == iid:
            accessPress = 0
            pick = list[k]
          let n = accessNode(arListItem, items[list[k]], id = iid,
                             r = rect(pr.x + 1, pr.y + 1 + k * ItemH - off, pr.w - 2, ItemH),
                             states = (if k == hi: {asSelected} else: {}))
          accessItem(n, k + 1, list.len)
        accessEnd()
    ui.overlayOwner = false
    popLayer()
    st.caret = hi
    st.scrollY = off
    if pick >= 0:
      text = items[pick]
      st.aux = 0
      st.anchor = 0
      result = true
      var es = state(editId)
      es.caret = text.len
      es.anchor = text.len
      state(editId) = es
  if accessOn:
    # (its box says it has a list, and whether it is open)
    for k in countdown(accessTree.high, max(0, accessTree.len - 64)):
      if accessTree[k].id == uint32(editId):
        accessTree[k].states.incl asExpandable
        if st.aux == 1: accessTree[k].states.incl asExpanded
        break
  state(id) = st
  ui.lastId = editId
  ui.lastRect = r

# ---- forms and links ------------------------------------------------------------

var
  formLabelW* = 100    ## the label column of `field`s (logical pixels)
  formAuto, formMax: int
  ## Width of the label column of `field` rows.

proc fieldLabel(s: string) = label(s)

template field*(label: string; body: untyped) =
  ## A form row: `label` in a label column, then the control(s). In a
  ## narrow space (a phone) the label goes above the control instead.
  formMax = max(formMax, labelWidth(label))
  let lw = if formLabelW > 0: formLabelW else: formAuto
  if available() < lw + dp(200):
    fieldLabel(label)
    beginRow([-1])
  else:
    beginRowPx([lw, -1])
    fieldLabel(label)
  body
  endRow()

# (`[S: string]`: only a call that writes `caption =` goes there, one with a text alone to the other)
template field*[S: string](caption: S; body: untyped) {.deprecated: "write `label =` (gone in 1.0)".} =
  ## `field` with its parameter's name of before 0.99.55.
  field(label = caption): body

template form*(labelWidth: int; body: untyped) =
  ## `field` rows with a label column `labelWidth` design pixels wide, or,
  ## with 0, as wide as the widest label.
  let savedW = formLabelW
  let savedAuto = formAuto
  let savedMax = formMax
  let formId = idOf("form")
  formLabelW = dp(labelWidth)
  formAuto = max(dp(40), state(formId).aux)
  formMax = 0
  body
  if formMax != state(formId).aux:
    state(formId).aux = formMax
    ui.redraw = true
  formLabelW = savedW
  formAuto = savedAuto
  formMax = savedMax

proc link*(label: string; enabled = true; url = ""): bool {.discardable.} =
  ## Underlined clickable text; true when clicked (or Enter/Space). In `linkStyle` (0.99.43): its
  ## `ink`, `selectedInk` under the pointer, its `text`. `url` (0.99.48): opened by itself when it
  ## is clicked -- `link("The manual", url = "https://...")` --, and in a web page a real link, with
  ## the browser's menu for it.
  let ls = linkStyle.styleOn
  let st = linkStyle.text
  let tw = if ls: textWidth(label, st) else: textWidth(label)
  let r = place(tw + 2, (if ls: lineHeight(st) else: FontH) + 2)
  let id = idOf(label)
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    if hit.hover and canHover(): ui.cursor = curHand
    spaceKey(id, hit)
    if hit.focused: ui.takesEnter = true   # (as a button: before a default button too)
    if hit.focused and keyHit(KeyEnter): hit.clicked = true
  let c = if not enabled: th.gray
          elif ls and hit.hover and linkStyle.selectedInk.a != 0: linkStyle.selectedInk
          elif ls and linkStyle.ink.a != 0: linkStyle.ink
          else: readsHere(th.link)
  if ls:
    text(r.x + 1, r.y + 1, label, c, st)
    hline(r.x + 1, r.y + 1 + lineHeight(st) - max(1, dp(2)), tw, c)
  else:
    text(r.x + 1, r.y + 1, label, c)
    hline(r.x + 1, r.y + FontAscent + 2, tw, c)
  if hit.focused: focusDots(r)
  if accessOn:
    accessNode(arLink, label, id = id, r = r, states = (if enabled: {} else: {asDisabled}))
  if enabled and url.len > 0:
    noteLink(r, url)
    if hit.clicked: openLink(url)
  hit.clicked

proc link*[S: string](caption: S; enabled = true; url = ""): bool {.discardable, deprecated: "write `label =` (gone in 1.0)".} =
  ## `link` with its parameter's name of before 0.99.55.
  link(label = caption, enabled, url)

# ---- dialogs ---------------------------------------------------------------------

proc buttonRow*(labels: openArray[string]): int =
  ## Buttons right-aligned in a row (the first is the default); returns
  ## which was clicked (1-based), 0 if none.
  beginRow()
  spring()
  for i, b in labels:
    if button(b, isDefault = i == 0): result = i + 1
  endRow()

proc inputBox*(open: var bool; title, prompt: string; text: var string;
               password = false; width = 320): int =
  ## Asks for one line of text while `open`; returns 1 for OK, 2 for
  ## Cancel or Esc (once, closing it).
  let was = open
  if beginDialog(open, title, width):
    paragraph prompt
    accessName(plainName(tr(prompt)))     # (the box is read by the question it answers)
    edit(text, password = password)
    space 2
    result = buttonRow(["OK", "Cancel"])
    if result != 0: open = false
    endDialog()
  if was and not open and result == 0: result = 2

type SaveChoice* = enum
  ## What the user said to "Save changes?" (`saveChangesBox`).
  scNone,        ## not answered (yet)
  scSave,        ## save them, then go on (close, open the other document)
  scDiscard,     ## don't save: lose them and go on
  scCancel       ## don't go on: stay with the document as it is

proc saveChangesBox*(open: var bool; name: string): SaveChoice =
  ## The question before work is lost, while `open`: "Do you want to save the changes to
  ## “Report”?" -- Yes, No and Cancel in Classic; Save, Don't Save and Cancel, with what is at
  ## stake under it, in the newer looks. Esc is Cancel. Ask it when the document closes, the app
  ## quits or another document replaces it -- and only then: work saved by itself (on a phone)
  ## needs no question.
  let shown = if name.len > 0: name else: "Untitled"
  let n = if glassLook():
            msgBox(open, ui.title, "Do you want to save the changes you made to \u201C" & shown &
                   "\u201D?\nYour changes will be lost if you don't save them.",
                   ["&Save", "Do&n't Save", "Cancel"], miWarning)
          else:
            msgBox(open, ui.title, "Do you want to save the changes to \u201C" & shown & "\u201D?",
                   ["&Yes", "&No", "Cancel"], miWarning)
  result = case n
           of 1: scSave
           of 2: scDiscard
           of 3: scCancel
           else: scNone

var guardAsking: bool   # (`closeGuard`'s question shown)

proc closeGuard*(dirty: bool; name: string; save: proc (): bool {.closure.} = nil): bool {.discardable.} =
  ## Call once a frame, after the window's content: when the user closes the window (its close
  ## button, Alt+F4, Exit) while `dirty`, the app asks `saveChangesBox` instead of closing. Save
  ## calls `save` -- true when it saved: the app closes; false (no file picked, the disk full):
  ## it stays --, Don't Save closes, Cancel stays. True in the frame the app is to close.
  if dirty and closeRequested():
    cancelClose()
    guardAsking = true
  if guardAsking:
    case saveChangesBox(guardAsking, name)
    of scSave:
      if save == nil or save():
        quitApp()
        result = true
    of scDiscard:
      quitApp()
      result = true
    else: discard

type FileMode* = enum
  ## What a file dialog is for.
  fmOpen        ## pick a file that is there
  fmSave        ## name a file to write
  fmFolder      ## pick a folder (`filePicker`)

when defined(wasm):
  var webPicking = ""       # (the dialog waiting for the browser's file chooser)

  proc webFileDialog*(open: var bool; path: var string; mode: FileMode;
                      patterns: openArray[string]; key: string): bool =
    ## A web page's Open and Save As (`fileDialog`, `filePicker` call it):
    ## opening asks the browser's own file chooser (the file comes in
    ## `/tmp/opened`); saving answers at once with a path in `/downloads`,
    ## and what the app writes there is handed to the user when it is done
    ## (the browser's Save As, or a download).
    if not open:
      if webPicking == key: webPicking = ""
      return false
    case mode
    of fmSave:
      let name = if path.len > 0 and not path.endsWith("/") and not dirExists(path):
                   path.extractFilename
                 else: "Untitled"
      path = "/downloads/" & name
      open = false
      true
    of fmOpen:
      if webPicking != key:
        webPicking = key
        var accept = ""
        var unknown = false
        for p in patterns:
          let ext = p.replace("*", "")
          if ext.startsWith(".") and '"' notin ext and '\\' notin ext:
            accept.add (if accept.len > 0: "," else: "") & ext
            # (a phone's browser hands its picker MIME types, not names: one it has
            # no type for -- a PSD, an IDML -- is "application/octet-stream" there,
            # and left out unless that is asked for too)
            if ext.toLowerAscii notin [".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg", ".pdf",
                                       ".txt", ".html", ".htm", ".csv", ".json", ".zip", ".mp3", ".mp4",
                                       ".heic", ".heif", ".avif", ".tif", ".tiff"]:
              unknown = true
        if unknown: accept.add ",application/octet-stream"
        discard systemCall("pick", "{\"accept\":\"" & accept & "\"}")
        return false
      let r = systemCall("pick.result", "")
      if r.len == 0 or r == "\0": return false
      webPicking = ""
      open = false
      if r == "\x01": return false
      path = r.split('\n')[0]
      true
    of fmFolder:
      false

var fdlg: tuple[opened: bool; dir, name, msg: string; files, dirs,
                drives: seq[string]; fileSel, dirSel, filterIdx, driveIdx: int;
                custom: string]

proc patternsOf(filter: string): seq[string] =
  ## "Text Files (*.txt;*.md)" -> @["*.txt", "*.md"].
  let a = filter.find('(')
  let b = filter.rfind(')')
  let inner = if a >= 0 and b > a: filter[a + 1 ..< b] else: filter
  for p in inner.split({';', ',', ' '}):
    if p.len > 0: result.add p.toLowerAscii

proc globMatch(name, pat: string): bool =
  if pat == "*.*" or pat == "*": return true
  var i = 0
  var j = 0
  var star = -1
  var mark = 0
  let n = name.toLowerAscii
  while i < n.len:
    if j < pat.len and (pat[j] == '?' or pat[j] == n[i]):
      inc i
      inc j
    elif j < pat.len and pat[j] == '*':
      star = j
      mark = i
      inc j
    elif star >= 0:
      j = star + 1
      inc mark
      i = mark
    else:
      return false
  while j < pat.len and pat[j] == '*': inc j
  j == pat.len

proc rescan(filters: openArray[string]) =
  fdlg.files.setLen(0)
  fdlg.dirs.setLen(0)
  let pats = if fdlg.custom.len > 0: @[fdlg.custom]
             elif filters.len > 0: patternsOf(filters[clamp(fdlg.filterIdx, 0, filters.high)])
             else: @["*.*"]
  if fdlg.dir.parentDir != fdlg.dir and fdlg.dir.parentDir.len > 0:
    fdlg.dirs.add ".."
  try:
    for kind, p in walkDir(fdlg.dir, relative = true):
      if p.len == 0 or p[0] == '.': continue
      case kind
      of pcDir, pcLinkToDir: fdlg.dirs.add p
      of pcFile, pcLinkToFile:
        for pat in pats:
          if globMatch(p, pat):
            fdlg.files.add p
            break
  except OSError:
    fdlg.msg = "Cannot read this folder."
  fdlg.files.sort(proc (a, b: string): int = cmp(a.toLowerAscii, b.toLowerAscii))
  if fdlg.dirs.len > 1:
    fdlg.dirs.sort(proc (a, b: string): int =
      if a == "..": -1 elif b == "..": 1 else: cmp(a.toLowerAscii, b.toLowerAscii))
  fdlg.fileSel = -1
  fdlg.dirSel = -1

const phone = androidApp or defined(ios)

proc startDir(): string =
  ## Where the dialog opens: phones, the app's own folder (the only one it
  ## may write to); desktops, the folder the program was started in when
  ## that is the user's own (a terminal's), else the home folder -- the
  ## Finder, the Start menu and a desktop's menu start programs in /,
  ## System32 or the program's folder.
  when phone: dataDir("")
  else:
    let home = getHomeDir().normalizedPath
    let cur = getCurrentDir().normalizedPath
    when defined(windows):
      if cur.toLowerAscii.startsWith(home.toLowerAscii): cur else: home
    else:
      if cur == home or cur.startsWith(home & "/"): cur else: home

proc downloadsDir*(): string =
  ## The user's Downloads folder (where the system keeps it: XDG's on Linux
  ## and the BSDs, in the user's language; Windows' Known Folder, moved to
  ## another drive or not; "Download" on a phone's storage), else the home
  ## folder: where Save As starts for a file that came from elsewhere (an
  ## attachment, a download).
  when androidApp:
    for p in ["/storage/emulated/0/Download", "/sdcard/Download"]:
      if dirExists(p): return p
    return dataDir("")
  else:
    let p = standardFolder("downloads")
    if p.len > 0 and dirExists(p): return p
    for sub in ["Downloads", "Download"]:
      if dirExists(getHomeDir() / sub): return getHomeDir() / sub
    getHomeDir()

proc listDrives(): seq[string] =
  when defined(windows):
    for c in 'A' .. 'Z':
      if dirExists($c & ":\\"): result.add $c & ":"
  elif phone:
    result.add dataDir("")
  else:
    result.add "/"
    result.add getHomeDir()

proc shortDir(d: string; maxW: int): string =
  result = d
  while result.len > 4 and textWidth(result) > maxW:
    result = "..." & result[min(result.len - 1, 4) .. ^1]

proc fileDialog*(open: var bool; path: var string; mode = fmOpen;
                 filters: openArray[string] = ["All Files (*.*)"];
                 title = ""): bool =
  ## The 3.1 Open / Save As dialog while `open`. Returns true once, with
  ## `path` set, when the user confirms a file. (In a web page: the
  ## browser's file chooser, and Save As through `/downloads`. On Android
  ## and iOS after `systemFiles(true)`: the system's own file picker --
  ## `retroui/systemfiles`.)
  when defined(wasm):
    if mode != fmFolder:
      var pats: seq[string]
      for f in filters: pats.add patternsOf(f)
      return webFileDialog(open, path, mode, pats, "fileDialog")
  else:
    # (a phone, when the app asked for it: the system's own picker)
    if mode != fmFolder and systemFilesOn():
      if not open: return systemFileDialog(open, path, mode == fmSave, "fileDialog:" & title)
      var pats: seq[string]
      for f in filters:
        for p in patternsOf(f): pats.add p
      return systemFileDialog(open, path, mode == fmSave, "fileDialog:" & title, pats)
    if mode == fmFolder and systemFoldersOn():
      return systemFolderDialog(open, path, "fileDialog:" & title)
    pumpSystemFiles()
  if not open:
    fdlg.opened = false
    return false
  if not fdlg.opened:
    fdlg.opened = true
    fdlg.msg = ""
    fdlg.custom = ""
    fdlg.filterIdx = 0
    if path.len > 0 and dirExists(path):
      fdlg.dir = path
      fdlg.name = ""
    elif path.len > 0:
      fdlg.dir = if path.parentDir.len > 0: path.parentDir else: startDir()
      fdlg.name = path.extractFilename
    else:
      fdlg.dir = startDir()
      fdlg.name = ""
    fdlg.dir = absolutePath(fdlg.dir)
    fdlg.drives = listDrives()
    fdlg.driveIdx = 0
    rescan(filters)
  template enter(d: string) =
    fdlg.dir = normalizedPath(d)
    fdlg.msg = ""
    rescan(filters)
  template accept() =
    let n = fdlg.name.strip
    if n.contains('*') or n.contains('?'):
      fdlg.custom = n.toLowerAscii
      rescan(filters)
    elif n.len > 0:
      let full = if isAbsolute(n): n else: fdlg.dir / n
      if dirExists(full):
        enter(full)
        fdlg.name = ""
      elif mode == fmOpen and not fileExists(full):
        fdlg.msg = n & ": file not found."
      else:
        path = full
        open = false
        result = true
  let ttl = if title.len > 0: title elif mode == fmOpen: "Open" elif mode == fmFolder: "Choose a Folder"
            else: "Save As"
  if beginDialog(open, ttl, 440):
    row([-1, 170]):
      col:
        label "File &Name:"
        edit fdlg.name
        if listbox(fdlg.files, fdlg.fileSel, rows = 8):
          fdlg.name = fdlg.files[fdlg.fileSel]
        if doubleClicked(): accept()
        label "List Files of &Type:"
        if combo(filters, fdlg.filterIdx, w = available()):
          fdlg.custom = ""
          rescan(filters)
      col:
        label "&Directories:"
        label shortDir(fdlg.dir, 160)
        discard listbox(fdlg.dirs, fdlg.dirSel, rows = 8)
        if doubleClicked() and fdlg.dirSel >= 0:
          let d = fdlg.dirs[fdlg.dirSel]
          enter(if d == "..": fdlg.dir.parentDir else: fdlg.dir / d)
        label "Dri&ves:"
        if combo(fdlg.drives, fdlg.driveIdx, w = available()):
          enter(fdlg.drives[fdlg.driveIdx] & (when defined(windows): "\\" else: ""))
    if fdlg.msg.len > 0: label fdlg.msg, color = readsHere(badColor())
    case buttonRow(["OK", "Cancel"])
    of 1: accept()
    of 2: open = false
    else: discard
    endDialog()
