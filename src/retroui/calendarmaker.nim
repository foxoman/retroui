## Calendars to print, as a layout program's calendar wizard makes them (0.90): a month's grid in
## the Gregorian or the Hijri calendar, in English or Arabic -- the other calendar's dates small
## in each day, the weekend shaded --, and that month laid out on a page as layers that stay
## editable: its title, the days' names, the days, the grid's lines, a frame for a photo.
##
## .. code-block:: nim
##   let m = calendarMonth(2027, 3, CalendarOptions(system: calHijri, arabic: true, showOther: true))
##   d.addCalendarPage(m, rect(0, 0, d.w, d.h), CalendarLook(photo: true))
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[times, strutils]
import gfx, photo, photoshapes, textengine, hijri

type
  CalendarSystem* = enum
    ## Which calendar the months are of.
    calGregorian = "Gregorian", calHijri = "Hijri"

  CalendarOptions* = object
    ## How a month is made.
    system*: CalendarSystem
    arabic*: bool             ## its names and digits in Arabic
    firstDay*: WeekDay        ## the week starts on (dMon, dSun, dSat...)
    showOther*: bool          ## the other calendar's date small in each day
    weekend*: set[WeekDay]    ## the days shaded ({}: Friday and Saturday in Arabic, else Saturday and Sunday)

  CalendarDay* = object
    ## A day of a month's grid (empty: `day` 0).
    day*: int                 ## its date in the month's calendar
    other*: string            ## its date in the other one ("" when not shown): "17" or "Rajab 1"
    weekend*: bool
    today*: bool

  CalendarMonth* = object
    ## A month's grid: six weeks of seven days.
    title*, subtitle*: string ## "March 2027"; the other calendar's months ("Sha'ban -- Ramadan 1448")
    weekdays*: array[7, string]   ## the days' names, from the first day of the week
    days*: array[42, CalendarDay]
    weeks*: int               ## how many of the six rows it needs (4 to 6)

  CalendarLook* = object
    ## How a month is laid on a page.
    photo*: bool              ## a frame for a photo above the grid (half the page)
    family*: string           ## the font ("": the document's own)
    ink*, accent*, shade*: uint32   ## the text, the title and the weekend's color, the weekend's ground
    lines*: bool              ## the grid's lines

const
  daysEn = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
  monthsEn = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
              "October", "November", "December"]

proc digits(s: string; arabic: bool): string = (if arabic: arabicDigits(s) else: s)

proc daysIn(y, m: int): int =
  getDaysInMonth(Month(m), y)

proc hijriLength(y, m: int): int =
  ## (how many days the Hijri month has: 29 or 30)
  let a = fromHijri(y, m, 1)
  let (ny, nm) = if m == 12: (y + 1, 1) else: (y, m + 1)
  let b = fromHijri(ny, nm, 1)
  let da = dateTime(a.year, Month(a.month), a.day, zone = utc())
  let db = dateTime(b.year, Month(b.month), b.day, zone = utc())
  int((db - da).inDays)

proc calendarMonth*(year, month: int; o: CalendarOptions; today = (0, 0, 0)): CalendarMonth =
  ## Month `month` of `year` in calendar `o.system` (a Hijri year and month for `calHijri`):
  ## its title, the days' names from `o.firstDay`, its days in their weeks, `today` (a Gregorian
  ## year, month, day) marked.
  let wk = if o.weekend != {}: o.weekend elif o.arabic: {dFri, dSat} else: {dSat, dSun}
  for k in 0 .. 6:
    let wd = WeekDay((ord(o.firstDay) + k) mod 7)
    result.weekdays[k] = if o.arabic: arabicDayName(wd) else: daysEn[ord(wd)]
  # (the first day's Gregorian date, and the month's length)
  var g0: tuple[year, month, day: int]
  var n: int
  if o.system == calHijri:
    g0 = fromHijri(year, month, 1)
    n = hijriLength(year, month)
    result.title = (if o.arabic: hijriMonthName(month) & " " & digits($year, true) & " هـ"
                    else: hijriMonthName(month, false) & " " & $year & " AH")
  else:
    g0 = (year, month, 1)
    n = daysIn(year, month)
    result.title = (if o.arabic: arabicMonthName(month) & " " & digits($year, true)
                    else: monthsEn[month - 1] & " " & $year)
  let first = dateTime(g0.year, Month(g0.month), g0.day, zone = utc())
  let lead = (ord(first.weekday) - ord(o.firstDay) + 7) mod 7
  # (the other calendar's months the days fall in)
  var others: seq[string]
  for i in 0 ..< n:
    let t = first + initDuration(days = i)
    let k = lead + i
    var c = CalendarDay(day: i + 1, weekend: t.weekday in wk,
                        today: (t.year, ord(t.month), int(t.monthday)) == today)
    if o.system == calHijri:
      let nm = if o.arabic: arabicMonthName(ord(t.month)) else: monthsEn[ord(t.month) - 1]
      if o.showOther: c.other = digits($t.monthday, o.arabic)
      let tag = nm & " " & digits($t.year, o.arabic)
      if tag notin others: others.add tag
      if o.showOther and t.monthday == 1: c.other = (if o.arabic: digits("1", true) & " " & nm else: nm[0 .. 2] & " 1")
    else:
      let h = toHijri(t.year, ord(t.month), t.monthday)
      let nm = hijriMonthName(h.month, o.arabic)
      if o.showOther:
        c.other = if h.day == 1: (if o.arabic: digits("1", true) & " " & nm else: nm & " 1")
                  else: digits($h.day, o.arabic)
      let tag = nm & " " & digits($h.year, o.arabic) & (if o.arabic: " هـ" else: " AH")
      if tag notin others: others.add tag
    result.days[k] = c
  result.subtitle = others.join(if o.arabic: " – " else: " – ")
  result.weeks = (lead + n + 6) div 7

proc addCalendarPage*(d: Doc; m: CalendarMonth; box: Rect; look: CalendarLook; arabic = false): seq[Layer] =
  ## Month `m` laid in `box` of `d` as layers that stay editable -- its title and the other
  ## calendar's months under it, the days' names, each day's date (the other calendar's small
  ## beside it), the grid's lines and the weekend shaded, a frame for a photo above when
  ## `look.photo` --; the layers made (the frame first). Arabic: the week from right to left.
  let ink = if look.ink != 0: look.ink else: 0xFF202020'u32
  let accent = if look.accent != 0: look.accent else: 0xFF9B2335'u32
  let shade = if look.shade != 0: look.shade else: 0xFFF1EEE8'u32
  var top = box.y.float
  let x0 = box.x.float
  let w = box.w.float
  let unit = min(w, box.h.float) / 40
  if look.photo:
    let ph = box.h.float * 0.48
    var sd = ShapeData(fill: solidPaint(0xFFD6D3CC'u32), stroke: solidPaint(0xFFB8B4AA'u32), strokeWidth: 1,
                       kind: "Rectangle")
    sd.path = rectPath(x0, top, x0 + w, top + ph)
    result.add d.addShapeLayer(sd, "Frame " & $1)
    top += ph + unit
  proc style(size: float; color: uint32; bold = false): CharStyle =
    result = defaultStyle()
    if look.family.len > 0: result.family = look.family
    result.size = float32(size)
    result.color = color
    if bold: result.style = "Bold"
  proc text(s: string; x, y, bw: float; st: CharStyle; align = textLeft): Layer =
    var t = newText(s, st)
    t.x = float32(x)
    t.y = float32(y)
    t.boxW = float32(bw)
    t.boxH = float32(st.size * 1.5)
    t.para.align = align
    d.addTextLayer(t)
  let al = if arabic: textRight else: textLeft
  result.add text(m.title, x0, top, w, style(unit * 2.6, accent, true), al)
  top += unit * 3.6
  if m.subtitle.len > 0:
    result.add text(m.subtitle, x0, top, w, style(unit * 1.1, ink), al)
    top += unit * 2.0
  # (the grid: what is left, seven columns, a row of names and the weeks)
  let cw = w / 7
  let nameH = unit * 2
  let gridTop = top + nameH
  let rows = max(4, m.weeks)
  let rh = (box.y.float + box.h.float - gridTop) / rows.float
  proc colX(k: int): float = (if arabic: x0 + float(6 - k) * cw else: x0 + float(k) * cw)
  # (the weekend's days shaded: one shape)
  var shadeP = Path()
  for i in 0 ..< rows * 7:
    let c = m.days[i]
    if c.day > 0 and c.weekend:
      let x = colX(i mod 7)
      let y = gridTop + float(i div 7) * rh
      shadeP.subs.add rectPath(x, y, x + cw, y + rh).subs[0]
  if shadeP.subs.len > 0:
    result.add d.addShapeLayer(ShapeData(path: shadeP, fill: solidPaint(shade)), "Weekend")
  if look.lines:
    var gl = Path()
    for r in 0 .. rows:
      let y = gridTop + float(r) * rh
      gl.subs.add SubPath(pts: @[PathPoint(p: (x0, y), inH: (x0, y), outH: (x0, y)),
                                 PathPoint(p: (x0 + w, y), inH: (x0 + w, y), outH: (x0 + w, y))])
    for k in 0 .. 7:
      let x = x0 + float(k) * cw
      gl.subs.add SubPath(pts: @[PathPoint(p: (x, gridTop), inH: (x, gridTop), outH: (x, gridTop)),
                                 PathPoint(p: (x, gridTop + rows.float * rh), inH: (x, gridTop + rows.float * rh),
                                           outH: (x, gridTop + rows.float * rh))])
    result.add d.addShapeLayer(ShapeData(path: gl, stroke: solidPaint(0xFFBDB8AE'u32), strokeWidth: max(1.0, unit / 12)),
                               "Grid")
  # (the days' names, the days, the other calendar's dates: a text each, its columns tab stops --
  # few layers, every date still text; right to left the stops count from the right)
  let pad = unit * 0.5
  proc tabbed(tabs: seq[TabStop]; boxY: float; align: TextAlign): TextData =
    result = TextData(antialias: true, x: float32(x0), y: float32(boxY), boxW: float32(w),
                      boxH: float32(rows.float * rh + unit * 2))
    result.para.tabs = tabs
    result.para.align = align
    if arabic: result.para.rtl = 2
  var nameTabs, dayTabs, otherTabs: seq[TabStop]
  for k in 0 .. 6:
    nameTabs.add TabStop(pos: float32(k.float * cw + cw / 2), align: tabCenter)
    dayTabs.add TabStop(pos: float32(k.float * cw + pad), align: tabLeft)
    otherTabs.add TabStop(pos: float32((k + 1).float * cw - pad), align: tabRight)
  var names = tabbed(nameTabs, top, if arabic: textRight else: textLeft)
  for k in 0 .. 6:
    let nm = if arabic: m.weekdays[k] else: m.weekdays[k][0 .. 2]
    names.spans.add TextSpan(text: "\t" & nm, style: style(unit * 0.95, accent, true))
  result.add d.addTextLayer(names)
  var days = tabbed(dayTabs, gridTop + pad, if arabic: textRight else: textLeft)
  var others = tabbed(otherTabs, gridTop + rh - unit * 1.6, if arabic: textRight else: textLeft)
  var anyOther = false
  for r in 0 ..< rows:
    for k in 0 .. 6:
      let c = m.days[r * 7 + k]
      var bs = style(unit * 1.5, if c.today: accent else: ink, c.today)
      bs.leading = float32(rh)
      var ss = style(unit * 0.75, 0xFF7A746A'u32)
      ss.leading = float32(rh)
      days.spans.add TextSpan(text: "\t" & (if c.day > 0: digits($c.day, arabic) else: ""), style: bs)
      others.spans.add TextSpan(text: "\t" & c.other, style: ss)
      if c.other.len > 0: anyOther = true
    if r < rows - 1:
      var bs = style(unit * 1.5, ink)
      bs.leading = float32(rh)
      var ss = style(unit * 0.75, 0xFF7A746A'u32)
      ss.leading = float32(rh)
      days.spans.add TextSpan(text: "\n", style: bs)
      others.spans.add TextSpan(text: "\n", style: ss)
  result.add d.addTextLayer(days)
  if anyOther: result.add d.addTextLayer(others)
