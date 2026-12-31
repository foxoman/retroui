## The parts of today's web apps, for every platform (0.99.44): buttons joined in a group, a text
## box with parts before and after it, a one-time code's boxes, a phone number with its country,
## a choice of several shown as chips, a card shown while the pointer rests on what it is about,
## a site's menu of panels, any area pressed as a whole, the light-or-dark switch, a picture cut
## to a shape, words marked as with a marker, a state's dot or pill, a box that keeps its shape,
## slides swiped with their dots -- and the steps of a task each in its own state.
##
## .. code-block:: nim
##   import retroui, retroui/parts
##   case buttonGroup(["Copy", "Paste", "Cut"])
##   of 0: copy()
##   else: discard
##   inputGroup(site, lead = "https://", trail = ".com")
##   if otpEdit(code, 6): verify(code)
##   discard phoneEdit(country, number)
##   multiSelect(["Breakfast", "Parking", "Pool"], wanted)
##   statusPill("Step 2/5", stInfo)
##   stepTrack(["Install", "Build", "Test"], [ssDone, ssWorking, ssWaiting], ["15.0s", "", ""])
##
## Each is drawn the look's way (and the app's: `buttonStyle`, `fieldStyle`, `chipStyle`...),
## reached by Tab, read by screen readers.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, strutils, tables]
import gfx, core, widgets, mobile, nerdicons
from pixelicons import inWay
import uirelays/input

template th: untyped = ui.theme

proc darkNow(): bool {.inline.} = lumaOfColor(th.window) < 128

proc partRadius(r: Rect): float =
  ## (a part's corners: the app's button style's, the Web look's, a rounded look's, square in 3.1)
  if buttonStyle.styleOn: styleRadius(buttonStyle, r)
  elif lumenLook(): lumenRadius(r)
  elif glassLook(): float(min(dp(8), r.h div 2))
  else: 0.0

proc partLine(): Color =
  ## (the line round a part)
  if buttonStyle.styleOn and buttonStyle.border.a != 0: buttonStyle.border
  elif lumenLook(): lumenColor(liStroke)
  elif glassLook(): (if th.edge.a != 0: th.edge else: th.line)
  else: th.frame

proc partFace(r: Rect; hot, down: bool; chosen = false) =
  ## (a part's face: the app's button style, the newer looks' card, 3.1's button)
  if buttonStyle.styleOn: styledFace(buttonStyle, r, down, hot, chosen)
  elif lumenLook(): lumenButton(r, down, hot, chosen)
  elif glassLook():
    let rad = partRadius(r)
    let f = if chosen: mixColor(th.field, accentColor(), 0.14)
            elif down: mixColor(th.field, th.text, 0.12)
            elif hot: mixColor(th.field, th.text, 0.06)
            else: th.field
    roundRect(r, rad, f)
    roundFrame(r, rad, 1, partLine())
  else: buttonFace(r, down or chosen, hot = hot)

proc popupFace(r: Rect) =
  ## (a card over the page -- a hover card, a menu's panel --: the app's menu style, the newer
  ## looks' rounded card with its shadow, 3.1's square one with its frame)
  if menuStyle.styleOn:
    styledFace(menuStyle, r)
  elif lumenLook(): dropFace(r)
  elif glassLook():
    let rad = float(dp(10))
    roundRect(rect(r.x, r.y + 2, r.w, r.h), rad, withAlpha(color(0, 0, 0), 30))
    roundRect(r, rad, th.field)
    roundFrame(r, rad, 1, if th.edge.a != 0: th.edge else: th.line)
  else:
    fill(rect(r.x + 2, r.y + 2, r.w, r.h), th.shadow)
    fill(r, th.field)
    box(r, th.frame)

proc partInk(enabled = true): Color =
  if not enabled: th.gray
  elif buttonStyle.styleOn and buttonStyle.ink.a != 0: buttonStyle.ink
  else: th.text

# ---- buttons joined -----------------------------------------------------------------------------

proc buttonGroup*(labels: openArray[string]; w = 0; enabled = true; key = ""): int =
  ## (0.99.44) Buttons joined in one row, each its own action -- Copy, Paste, Cut -- (a choice of
  ## one is `segmented`): the one clicked, -1 none. `w` its width (0: its labels'). Each is reached
  ## by Tab, Alt and its letter press it.
  result = -1
  if labels.len == 0: return
  let pad = dp(14)
  let strong = not lumenLook()
  var widths = newSeq[int](labels.len)
  var total = 0
  for i, s in labels:
    widths[i] = labelWidth(s, strong) + 2 * pad
    total += widths[i]
  if w > 0:
    let extra = (w - total) div labels.len
    for x in widths.mitems: x = max(dp(24), x + extra)
    total = 0
    for x in widths: total += x
  let r = place(total, CtrlH)
  let rad = partRadius(r)
  # (the group: one outline, the parts' faces inside it, a line between them)
  if glassLook() or buttonStyle.styleOn:
    if lumenLook() and not buttonStyle.styleOn: lumenButton(r, enabled = enabled)
    else: roundRect(r, rad, if buttonStyle.styleOn: buttonStyle.face.color else: th.field)
  var x = r.x
  if accessOn: accessBegin(arGroup, "", r, makeId(fnv(key, fnv(labels[0], static(fnv("bgroup:"))))))
  for i, s in labels:
    let br = rect(x, r.y, widths[i], r.h)
    let id = makeId(fnv(i, fnv(s, fnv(key, static(fnv("bgroup:"))))))
    let hit = control(id, br, arButton, s, enabled = enabled)
    if glassLook() or buttonStyle.styleOn:
      if hit.down or (enabled and hit.hover):
        pushClip(intersect(br, clipRect()))
        roundRect(r, rad, if hit.down: mixColor(th.field, th.text, 0.12) else: mixColor(th.field, th.text, 0.06))
        popClip()
      if i > 0: vline(br.x, br.y + 1, br.h - 2, partLine())
    else:
      buttonFace(br, hit.down, hot = enabled and hit.hover)
    let tw = labelWidth(s, strong)
    drawLabel(br.x + (br.w - tw) div 2, br.y + (br.h - FontH) div 2, s, partInk(enabled), strong)
    if hit.focused: focusDots(inset(br, 2))
    if (hit.clicked or (enabled and mnemonicHit(s))) and enabled: result = i
    x += widths[i]
  if (glassLook() and not lumenLook()) or buttonStyle.styleOn: roundFrame(r, rad, 1, partLine())
  if accessOn: accessEnd()
  ui.lastRect = r

# ---- a text box with parts before and after it --------------------------------------------------

type InputGroupEvent* = object
  ## (0.99.44) What an `inputGroup` did this frame.
  changed*: bool        ## its text changed
  acted*: bool          ## its `action` button was pressed (or Enter in it)

proc inputGroup*(s: var string; lead = ""; trail = ""; action = ""; placeholder = ""; w = 0;
                 enabled = true; key = ""): InputGroupEvent {.discardable.} =
  ## (0.99.44) A text box with parts in it: `lead` before the text ("https://", a glyph `nfSearch`),
  ## `trail` after it (".com", "OMR"), and a button at its end (`action`: "Go", a glyph). The text
  ## typed is `s`. `w` its width (0: the row's).
  let r = place(w, EditH, fill = w <= 0)
  let face = if fieldStyle.styleOn: fieldStyle.face.color else: th.field
  let rad = if fieldStyle.styleOn: styleRadius(fieldStyle, r) elif glassLook(): fieldRadius(r) else: 0.0
  let lumen = lumenLook() and not fieldStyle.styleOn
  if lumen: lumenField(r, ui.focus == makeId(fnv(key, fnv(lead, fnv(trail, static(fnv("igroup:")))))), enabled and hovered(r), enabled)
  else: roundRect(r, rad, face)
  let quiet = if lumen: secondaryText() else: mixColor(th.fieldText, face, 0.45)
  var x = r.x + dp(10)
  if lead.len > 0:
    let lw = textWidth(lead)
    text(x, r.y + (r.h - FontH) div 2, lead, quiet)
    x += lw + dp(4)
  var right = r.x + r.w - dp(8)
  var ab: Rect
  if action.len > 0:
    let aw = labelWidth(action, true) + dp(18)
    ab = rect(r.x + r.w - aw - dp(3), r.y + dp(3), aw, r.h - dp(6))
    right = ab.x - dp(4)
  if trail.len > 0:
    let tw = textWidth(trail)
    right -= tw
    text(right, r.y + (r.h - FontH) div 2, trail, quiet)
    right -= dp(4)
  let id = makeId(fnv(key, fnv(lead, fnv(trail, static(fnv("igroup:"))))))
  let er = rect(x, r.y, max(dp(20), right - x), r.h)
  result.changed = editAt(id, s, er, multi = false, pass = false, enabled = enabled, frameless = true)
  let focused = ui.focus == id
  if s.len == 0 and placeholder.len > 0 and not focused:
    text(er.x + 2, r.y + (r.h - FontH) div 2, placeholder, quiet)
  if focused:
    ui.takesEnter = true      # (Enter is its action's: a default button drawn before leaves it)
    if keyHit(KeyEnter): result.acted = true
  if action.len > 0:
    let hit = control(makeId(fnv(action, uint32(id))), ab, arButton, action, enabled = enabled)
    let br = float(min(dp(6), ab.h div 2))
    if hit.down or (enabled and hit.hover):
      roundRect(ab, br, mixColor(face, th.fieldText, if hit.down: 0.14 else: 0.07))
    let aw = labelWidth(action, true)
    drawLabel(ab.x + (ab.w - aw) div 2, ab.y + (ab.h - FontH) div 2, action,
              if enabled: th.fieldText else: th.gray, true)
    if hit.focused: focusDots(inset(ab, 1))
    if hit.clicked: result.acted = true
  # (its line: the field's, the ring while it has the keys)
  let line = if fieldStyle.styleOn and fieldStyle.border.a != 0: fieldStyle.border
             elif glassLook(): (if th.edge.a != 0: th.edge else: th.line) else: th.frame
  if lumen: discard
  elif glassLook() or fieldStyle.styleOn:
    roundFrame(r, rad, 1, line)
    if focused and enabled:
      let ring = if fieldStyle.styleOn and fieldStyle.selected.color.a != 0: fieldStyle.selected.color
                 else: accentColor()
      roundFrame(inset(r, -2), rad + 2, 2, withAlpha(ring, 110))
  else: fieldFrame(r, enabled)
  ui.lastId = id
  ui.lastRect = r

# ---- a one-time code ----------------------------------------------------------------------------

var otpMoved: tuple[id: Id; len, t: int]   # (the code box whose caret moved last, and when)

proc otpEdit*(code: var string; digits = 6; enabled = true; key = ""; secret = false): bool {.discardable.} =
  ## (0.99.44) A one-time code's boxes, `digits` of them: digits typed fill them in turn (a code
  ## pasted, all at once), Backspace takes the last back; a phone's keyboard of digits comes up.
  ## True when the code was just completed -- `code.len == digits` -- so the app checks it then.
  ## `secret` shows dots.
  let gap = dp(8)
  let bw = max(EditH, dp(36))
  let r = place(digits * bw + (digits - 1) * gap, max(EditH, dp(40)))
  let id = makeId(fnv(key, fnv(digits, static(fnv("otp:")))))
  let hit = control(id, r, arTextField, "Code", value = (if secret: "" else: code), enabled = enabled)
  let was = code.len
  if hit.focused and enabled:
    ui.takesText = true
    ui.keyboard = kbNumber
    for c in ui.typed:
      if c in Digits and code.len < digits: code.add c
    if canInput() and not ui.keyUsed:
      if ui.key == KeyBackspace and code.len > 0:
        code.setLen(code.len - 1)
        ui.keyUsed = true
      elif ui.key == KeyV and CtrlPressed in ui.mods:
        for c in getClipboardText():
          if c in Digits and code.len < digits: code.add c
        ui.keyUsed = true
  if code.len > digits: code.setLen(digits)
  result = code.len == digits and was != digits
  # (its caret blinks a while after it last moved, then stays, as a text box's: no frames for a
  # code nobody is typing)
  if not hit.focused:
    if otpMoved.id == id: otpMoved.id = Id(0)
  elif otpMoved.id != id or otpMoved.len != code.len: otpMoved = (id, code.len, ui.now)
  let since = ui.now - otpMoved.t
  let blinking = hit.focused and ui.active31 and since < CaretBlinkFor
  let rad = if fieldStyle.styleOn: float(min(dp(int(fieldStyle.radius)), bw div 2))
            elif lumenLook(): lumenRadius(r) elif glassLook(): float(dp(8)) else: 0.0
  let face = if fieldStyle.styleOn: fieldStyle.face.color else: th.field
  let line = if fieldStyle.styleOn and fieldStyle.border.a != 0: fieldStyle.border
             elif glassLook(): (if th.edge.a != 0: th.edge else: th.line) else: th.frame
  let st = style(bold = true, size = 1.2)
  for i in 0 ..< digits:
    # (0.99.59: from the left in a right-to-left interface too, as a code is written)
    let b = rect(r.x + (if mirrorsNow(): digits - 1 - i else: i) * (bw + gap), r.y, bw, r.h)
    roundRect(b, rad, face)
    let now = hit.focused and (i == code.len or (i == digits - 1 and code.len == digits))
    if glassLook() or fieldStyle.styleOn:
      roundFrame(b, rad, (if now: 2.0 else: 1.0), if now: accentColor() else: line)
    else:
      fieldFrame(b, enabled)
      if now: box(inset(b, 2), accentColor())
    if i < code.len:
      let c = if secret: "\u2022" else: code[i .. i]
      let tw = textWidth(c, st)
      text(b.x + (b.w - tw) div 2, b.y + (b.h - lineHeight(st)) div 2, c,
           if enabled: th.fieldText else: th.gray, st)
    elif now and (not blinking or (since div 530) mod 2 == 0):
      vline(b.x + b.w div 2, b.y + b.h div 4, b.h div 2, th.fieldText)
  if blinking: wakeIn(min(530 - since mod 530, CaretBlinkFor - since))
  ui.lastId = id
  ui.lastRect = r

# ---- a phone number with its country --------------------------------------------------------------

const phoneCountries* = [
  ("Oman", "OM", "+968"), ("United Arab Emirates", "AE", "+971"), ("Saudi Arabia", "SA", "+966"),
  ("Qatar", "QA", "+974"), ("Bahrain", "BH", "+973"), ("Kuwait", "KW", "+965"),
  ("Egypt", "EG", "+20"), ("Jordan", "JO", "+962"), ("Lebanon", "LB", "+961"),
  ("Iraq", "IQ", "+964"), ("Yemen", "YE", "+967"), ("Morocco", "MA", "+212"),
  ("Algeria", "DZ", "+213"), ("Tunisia", "TN", "+216"), ("Sudan", "SD", "+249"),
  ("Turkey", "TR", "+90"), ("Iran", "IR", "+98"), ("Pakistan", "PK", "+92"),
  ("India", "IN", "+91"), ("Bangladesh", "BD", "+880"), ("Sri Lanka", "LK", "+94"),
  ("Nepal", "NP", "+977"), ("Philippines", "PH", "+63"), ("Indonesia", "ID", "+62"),
  ("Malaysia", "MY", "+60"), ("Singapore", "SG", "+65"), ("Thailand", "TH", "+66"),
  ("Vietnam", "VN", "+84"), ("China", "CN", "+86"), ("Japan", "JP", "+81"),
  ("South Korea", "KR", "+82"), ("Australia", "AU", "+61"), ("New Zealand", "NZ", "+64"),
  ("United Kingdom", "GB", "+44"), ("Ireland", "IE", "+353"), ("France", "FR", "+33"),
  ("Germany", "DE", "+49"), ("Italy", "IT", "+39"), ("Spain", "ES", "+34"),
  ("Portugal", "PT", "+351"), ("Netherlands", "NL", "+31"), ("Belgium", "BE", "+32"),
  ("Switzerland", "CH", "+41"), ("Austria", "AT", "+43"), ("Sweden", "SE", "+46"),
  ("Norway", "NO", "+47"), ("Denmark", "DK", "+45"), ("Finland", "FI", "+358"),
  ("Poland", "PL", "+48"), ("Greece", "GR", "+30"), ("Russia", "RU", "+7"),
  ("Ukraine", "UA", "+380"), ("United States", "US", "+1"), ("Canada", "CA", "+1"),
  ("Mexico", "MX", "+52"), ("Brazil", "BR", "+55"), ("Argentina", "AR", "+54"),
  ("South Africa", "ZA", "+27"), ("Nigeria", "NG", "+234"), ("Kenya", "KE", "+254"),
  ("Ethiopia", "ET", "+251"), ("Tanzania", "TZ", "+255")]
  ## (0.99.44) `phoneEdit`'s countries: their names, ISO codes and calling codes.

proc phoneNumber*(country: int; number: string): string =
  ## (0.99.44) The whole number of a `phoneEdit` -- its country's code and the digits typed:
  ## "+96891234567".
  result = phoneCountries[clamp(country, 0, phoneCountries.high)][2]
  for c in number:
    if c in Digits: result.add c

proc phoneEdit*(country: var int; number: var string; w = 0; enabled = true; key = ""): bool {.discardable.} =
  ## (0.99.44) A phone number with its country: the country picked from a list of them by its
  ## code ("+968 OM"), the number typed after it, a phone's keyboard for it. True when either
  ## changed. The whole number: `phoneNumber(country, number)`.
  country = clamp(country, 0, phoneCountries.high)
  var labels {.global.}: seq[string]
  if labels.len == 0:
    for c in phoneCountries: labels.add c[2] & "  " & c[0]
  row:
    var c = country
    if combo(labels, c, w = dp(108), enabled = enabled):
      country = c
      result = true
    textKeyboard(kbPhone)
    if w > 0:
      if edit(number, w = max(dp(80), w - dp(108) - Gap), enabled = enabled): result = true
    else:
      if edit(number, enabled = enabled): result = true

# ---- a choice of several, shown as chips ----------------------------------------------------------

var multiOpen: tuple[id: Id; open: bool; checks: seq[bool]]
  ## (the `multiSelect` open now -- one at a time --, its check boxes: kept from frame to frame, the
  ## popover's and theirs bound to them)

proc multiSelect*(options: openArray[string]; chosen: var seq[int]; placeholder = "Choose...";
                  w = 0; enabled = true; key = ""): bool {.discardable.} =
  ## (0.99.44) A box of the options chosen, each a chip with an x to take it out; a click on the
  ## box opens the list of them all, a check box each. `chosen` the indexes chosen, in the
  ## order they were. True when it changed.
  let id = makeId(fnv(key, fnv(options.len, static(fnv("multi:")))))
  let r = place(w, EditH, fill = w <= 0)
  let hit = control(id, r, arComboBox, placeholder, enabled = enabled)
  let open = multiOpen.id == id and multiOpen.open
  if glassLook() or lumenLook() or buttonStyle.styleOn: partFace(r, enabled and hit.hover and not open, false)
  else:
    fill(r, th.field)                  # (3.1's: a box to pick in, as a drop-down's)
    box(r, th.edge)
  var x = r.x + dp(6)
  # (0.99.46: a chip inside its box, whose height is the look's -- 3.1's is lower than a chip was)
  let ch = min(dp(22), r.h - dp(4))
  let cy = r.y + (r.h - ch) div 2
  var gone = -1
  if chosen.len == 0:
    text(r.x + dp(10), r.y + (r.h - FontH) div 2, placeholder, secondaryText())
  for k, i in chosen:
    if i < 0 or i >= options.len: continue
    let s = options[i]
    let cw = textWidth(s) + dp(30)
    if x + cw > r.x + r.w - dp(24):
      text(x, r.y + (r.h - FontH) div 2, "+" & $(chosen.len - k), secondaryText())
      break
    let c = rect(x, cy, cw, ch)
    roundRect(c, float(if glassLook() or lumenLook(): dp(6) else: dp(2)), if chipStyle.styleOn: chipStyle.face.color else: mixColor(th.field, th.text, 0.08))
    text(c.x + dp(8), c.y + (c.h - FontH) div 2, s, th.text)
    let xr = rect(c.x + c.w - dp(20), c.y, dp(18), c.h)
    let xh = interact(makeId(fnv(i, uint32(id))), xr, focusable = false, enabled = enabled)
    text(xr.x + (xr.w - textWidth(nfTimes)) div 2, xr.y + (xr.h - FontH) div 2, nfTimes,
         if not enabled: th.gray elif xh.hover: th.text else: secondaryText())
    if xh.clicked: gone = k
    x += cw + dp(4)
  dropArrow(r.x + r.w - dp(14), r.y + r.h div 2, if enabled: secondaryText() else: th.gray)
  if hit.focused: focusDots(inset(r, 2))
  if gone >= 0:
    chosen.delete(gone)
    result = true
  elif hit.clicked and enabled:
    multiOpen = (id, not open, @[])
  if multiOpen.id == id:
    multiOpen.checks.setLen(options.len)
    for i in 0 ..< options.len: multiOpen.checks[i] = i in chosen
    popover(multiOpen.open, r, max(dp(200), r.w)):
      for i, s in options:
        if checkbox(s, multiOpen.checks[i]):
          if multiOpen.checks[i]: chosen.add i
          else: chosen.delete(chosen.find(i))
          result = true
  ui.lastId = id
  ui.lastRect = r

# ---- a card while the pointer rests on it --------------------------------------------------------

var hoverCardFor: tuple[id: Id; since: int; shown: bool; r: Rect]

proc beginHoverCard*(w = 280; h = 120; delayMs = 500): bool =
  ## (0.99.44) Starts a card about the control drawn last (`ui.lastRect`): shown under it once
  ## the pointer has rested on it `delayMs`, kept while the pointer is on it or on the card, on a
  ## touch screen held. True while it shows -- draw its content, then `endHoverCard`. See
  ## `hoverCard`.
  let id = ui.lastId
  let a = ui.lastRect
  let over = canInput() and mouseIn(a)
  let onCard = hoverCardFor.id == id and hoverCardFor.shown and canInput() and
               hoverCardFor.r.contains(point(ui.mx, ui.my))
  if over or onCard:
    if hoverCardFor.id != id: hoverCardFor = (id, ui.now, false, Rect())
    if not hoverCardFor.shown and (ui.now - hoverCardFor.since >= delayMs or longPressed()):
      hoverCardFor.shown = true
    if not hoverCardFor.shown: wakeIn(delayMs - (ui.now - hoverCardFor.since) + 5)
  elif hoverCardFor.id == id:
    hoverCardFor = (Id(0), 0, false, Rect())
  if not (hoverCardFor.id == id and hoverCardFor.shown): return false
  let ww = min(dp(w), ui.w - dp(16))
  var x = clamp(a.x, dp(8), max(dp(8), ui.w - ww - dp(8)))
  var y = a.y + a.h + dp(6)
  if y + dp(h) > ui.h - dp(8): y = max(dp(8), a.y - dp(h) - dp(6))
  let r = rect(x, y, ww, dp(h))
  hoverCardFor.r = r
  pushLayer(LayerTip)
  if cardStyle.styleOn: styledFace(cardStyle, r)
  else:
    popupFace(r)
  pushFrame(rect(r.x + dp(12), r.y + dp(12), r.w - dp(24), r.h - dp(24)))
  true

proc endHoverCard*() =
  ## (0.99.44) Ends a `beginHoverCard`.
  discard popFrame()
  popLayer()

template hoverCard*(w, h: int; body: untyped) =
  ## (0.99.44) A card about the control drawn just before -- a person's name, a link, an avatar --
  ## shown while the pointer rests on it (half a second), on a touch screen while it is held:
  ##
  ## .. code-block:: nim
  ##   link("@foxoman")
  ##   hoverCard(280, 110):
  ##     label "Sultan Al Isaiee", bold = true
  ##     label "Retro Nim UI's maker"
  if beginHoverCard(w, h):
    try:
      body
    finally:
      endHoverCard()

# ---- a site's menu of panels ---------------------------------------------------------------------

var navMenuState: tuple[id: Id; open: int; card: Rect; leftAt: int]

proc navMenu*(items: openArray[string]; key = ""): int =
  ## (0.99.44) A site's menu across its top: its places, each with a chevron; the pointer on one
  ## opens its panel under it (a click on a touch screen; with the focus, Enter or Space) and it
  ## stays while the pointer is on the place or the panel; Esc or a click elsewhere closes it. The
  ## place whose panel is open, -1 none: draw it with `navPanel`.
  let id = makeId(fnv(key, fnv(items.len, static(fnv("navmenu:")))))
  let r = place(0, CtrlH + dp(4), fill = true)
  if navMenuState.id != id: navMenuState = (id, -1, Rect(), 0)
  var x = r.x
  var overAny = false
  for i, s in items:
    let tw = labelWidth(s, true) + dp(28)
    let ir = rect(x, r.y + dp(2), tw, CtrlH)
    let hit = control(makeId(fnv(i, uint32(id))), ir, arMenuItem, s)
    let open = navMenuState.open == i
    if hit.hover or open:
      roundRect(ir, float(dp(6)), withAlpha(hereInk(), if open: 21 else: 13))
    drawLabel(ir.x + dp(10), ir.y + (ir.h - FontH) div 2, s, hereInk(), true)
    text(ir.x + ir.w - dp(16), ir.y + (ir.h - FontH) div 2, nfChevronDown, hereMuted())
    if hit.focused: focusDots(inset(ir, 1))
    if hit.hover and not ui.touch:
      navMenuState.open = i
      navMenuState.card = Rect()
      overAny = true
    if hit.clicked: navMenuState.open = (if open and ui.touch: -1 else: i)
    if hit.hover: overAny = true
    x += tw + dp(2)
  let onCard = navMenuState.card.w > 0 and mouseIn(navMenuState.card)
  if not overAny and not onCard and navMenuState.open >= 0 and not ui.touch:
    # (the pointer gone from both: let go a moment after, so it may cross the gap between them)
    if navMenuState.leftAt == 0: navMenuState.leftAt = ui.now
    if ui.now - navMenuState.leftAt > 250: navMenuState.open = -1
    else: wakeIn(260)
  else: navMenuState.leftAt = 0
  if navMenuState.open >= 0 and (keyHit(KeyEsc) or (ui.pressed and not onCard and not mouseIn(r))):
    navMenuState.open = -1
  ui.lastRect = r
  navMenuState.open

proc beginNavPanel*(w = 420; h = 200): bool =
  ## (0.99.44) Starts the open place's panel of `navMenu` under it: true while it shows -- its
  ## links and words in it, then `endNavPanel`.
  if navMenuState.open < 0: return false
  let below = ui.lastRect
  let r = rect(below.x, below.y + below.h + dp(4), min(dp(w), ui.w - below.x - dp(8)), dp(h))
  navMenuState.card = r
  pushLayer(LayerDialog)
  popupFace(r)
  pushFrame(rect(r.x + dp(14), r.y + dp(12), r.w - dp(28), r.h - dp(24)))
  true

proc endNavPanel*() =
  ## (0.99.44) Ends a `beginNavPanel`.
  discard popFrame()
  popLayer()

template navPanel*(w, h: int; body: untyped) =
  ## (0.99.44) The panel of the place open in the `navMenu` drawn just before.
  if beginNavPanel(w, h):
    try:
      body
    finally:
      endNavPanel()

# ---- any area pressed as a whole -----------------------------------------------------------------

var pressStack: seq[tuple[id: Id; r: Rect]]

proc beginPressable*(key: string; h: int; w = 0): Rect =
  ## (0.99.44) Starts an area pressed as a whole -- a card, a row of a picture and words --, `h`
  ## high (`w` 0: the row's width): its place, to draw in. `endPressable` says it was clicked.
  let r = place(w, h, fill = w <= 0)
  let id = makeId(fnv(key, static(fnv("pressable:"))))
  pressStack.add (id, r)
  pushFrame(r)
  r

proc endPressable*(label = ""): bool =
  ## (0.99.44) Ends a `beginPressable`: what it holds pressed and lit as a whole -- a shade over
  ## it held, a lighter one under the pointer --, reached by Tab, a button to screen readers.
  ## True when it was clicked or tapped.
  discard popFrame()
  let (id, r) = pressStack.pop()
  let hit = control(id, r, arButton, label)
  let rad = if cardStyle.styleOn: styleRadius(cardStyle, r) elif glassLook(): float(dp(12)) else: 0.0
  if hit.down: roundRect(r, rad, withAlpha(th.text, 30))
  elif hit.hover and not ui.touch: roundRect(r, rad, withAlpha(th.text, 12))
  if hit.focused: focusDots(r)
  ui.lastRect = r
  hit.clicked

template pressable*(key: string; h: int; clicked: var bool; body: untyped) =
  ## (0.99.44) An area pressed as a whole -- whatever `body` draws in it --; `clicked` true when
  ## it was clicked or tapped:
  ##
  ## .. code-block:: nim
  ##   var tapped = false
  ##   pressable("hotel:" & h.id, dp(64), tapped):
  ##     label h.name, bold = true
  ##     label h.city
  ##   if tapped: open(h)
  discard beginPressable(key, h)
  try:
    body
  finally:
    clicked = endPressable()

# ---- light, dark, the system's ------------------------------------------------------------------

proc themeToggle*(mode: var int; key = ""): bool {.discardable.} =
  ## (0.99.44) The light-or-dark button: a sun (a moon in the dark), a click opens Light, Dark
  ## and System -- `mode` 1, 2 and 0. True when it changed; the app shows it:
  ## `schemePair(light, dark, followSystem = mode == 0, useDark = mode == 2)`.
  let g = if darkNow(): nfMoon else: nfSun
  let tk = "theme-toggle:" & key
  if toolButton(g, "Light or dark"):
    openPopupMenu(tk, ui.lastRect.x, ui.lastRect.y + ui.lastRect.h)
  if beginPopupMenuFor(tk):
    if menuItem("&Light", checked = mode == 1) and mode != 1: (mode, result) = (1, true)
    if menuItem("&Dark", checked = mode == 2) and mode != 2: (mode, result) = (2, true)
    if menuItem("&System", checked = mode == 0) and mode != 0: (mode, result) = (0, true)
    endMenu()

# ---- a picture cut to a shape --------------------------------------------------------------------

type MaskShape* = enum
  ## (0.99.44) The shapes `maskedPicture` cuts a picture to.
  mkCircle, mkSquircle, mkRounded, mkHexagon, mkTriangle, mkStar, mkHeart, mkDiamond

var maskKept: Table[uint64, Bitmap]

proc inShape(s: MaskShape; x, y: float): bool =
  ## (a point of the unit square, -1 .. 1 both ways, inside the shape)
  case s
  of mkHexagon:
    let ax = abs(x)
    let ay = abs(y)
    ay <= 0.866 and ax <= 1.0 - ay / (2 * 0.866) * 1.0 and ax * 0.866 + ay * 0.5 <= 0.866
  of mkTriangle: y >= -0.9 and y <= 0.85 and abs(x) <= (y + 0.9) / 1.75 * 1.0
  of mkDiamond: abs(x) + abs(y) <= 1.0
  of mkHeart:
    let yy = -y * 1.1 + 0.15
    let xx = x * 1.15
    let a = xx * xx + yy * yy - 1.0
    a * a * a - xx * xx * yy * yy * yy <= 0
  of mkStar:
    let a = arctan2(y, x)
    let d = sqrt(x * x + y * y)
    let k = (a + PI / 2) * 5 / (2 * PI)
    let f = abs(k - floor(k) - 0.5) * 2     # (0 at a point, 1 between them)
    d <= 0.42 + 0.58 * (1 - f)
  else: x * x + y * y <= 1.0

proc maskedPicture*(pic: Bitmap; w, h: int; shape = mkCircle) =
  ## (0.99.44) `pic` drawn `w` x `h` cut to `shape` -- a circle, a squircle, a rounded square, a
  ## hexagon, a triangle, a star, a heart, a diamond -- placed in the layout. A circle's and a
  ## rounded one's are drawn as they are; the others' a copy cut once and kept.
  let r = place(w, h)
  if pic == nil: return
  case shape
  of mkCircle: drawBitmap(r, pic, float(min(r.w, r.h)) / 2)
  of mkSquircle: drawBitmap(r, pic, float(min(r.w, r.h)) * 0.42, squircle = true)
  of mkRounded: drawBitmap(r, pic, float(min(r.w, r.h)) * 0.18)
  else:
    if pic.format != bfArgb32 or pic.px.len < pic.w * pic.h:
      drawBitmap(r, pic, float(min(r.w, r.h)) / 2)
      return
    let k = uint64(cast[uint](pic)) xor (uint64(ord(shape)) shl 56) xor (uint64(pic.w) shl 32) xor uint64(pic.h)
    var m = maskKept.getOrDefault(k)
    if m == nil:
      m = newBitmap(pic.w, pic.h)
      let sx = 2.0 / float(pic.w)
      let sy = 2.0 / float(pic.h)
      for y in 0 ..< pic.h:
        for x in 0 ..< pic.w:
          # (four samples a pixel: its edge smooth)
          var n = 0
          for (dx, dy) in [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)]:
            if inShape(shape, (float(x) + dx) * sx - 1, (float(y) + dy) * sy - 1): inc n
          let p = pic.px[y * pic.w + x]
          let a = (p shr 24) * uint32(n) div 4
          m.px[y * pic.w + x] = (a shl 24) or (p and 0xFFFFFF'u32)
      m.opaque = false
      if maskKept.len > 64: maskKept.clear()
      maskKept[k] = m
    drawBitmap(r, m)

# ---- words marked --------------------------------------------------------------------------------

proc marker*(s: string; c = Color(); bold = false) =
  ## (0.99.44) Words marked as with a marker pen -- a band of color behind their lower two thirds,
  ## its ends a little ragged -- placed as a label: `marker("sold out")`, `marker("41 OMR",
  ## goodColor())`. Its color: a yellow by default, softer on a dark window.
  let ink = if c.a != 0: c elif darkNow(): color(122, 102, 20) else: color(255, 226, 90)
  let st = style(bold = bold)
  let w = textWidth(s, st)
  let r = place(w + dp(6), FontH + dp(2))
  let band = rect(r.x, r.y + r.h div 3, r.w, r.h * 2 div 3 - 1)
  roundRect(band, float(dp(2)), withAlpha(ink, if darkNow(): 200 else: 170))
  # (the pen's ends: a little past the band, thinner)
  roundRect(rect(band.x - dp(2), band.y + dp(1), dp(4), band.h - dp(2)), float(dp(2)), withAlpha(ink, 120))
  roundRect(rect(band.x + band.w - dp(2), band.y + dp(2), dp(4), band.h - dp(3)), float(dp(2)), withAlpha(ink, 110))
  text(r.x + dp(3), r.y + (r.h - FontH) div 2, s, inkOver(mixColor(th.window, ink, 0.75)), st)
  if accessOn: accessNode(arLabel, s, r = r)
  ui.lastRect = r

# ---- a state: a dot, a pill ----------------------------------------------------------------------

type StatusTone* = enum
  ## (0.99.44) What a `statusDot` or a `statusPill` says, by its color.
  stNeutral, stInfo, stGood, stWarn, stBad, stWorking

proc toneColor(t: StatusTone): Color =
  case t
  of stNeutral: th.gray
  of stInfo, stWorking: schemeOr(th.info, if darkNow(): color(129, 140, 248) else: color(79, 70, 229))
  of stGood: goodColor()
  of stWarn: warnColor()
  of stBad: badColor()

proc statusDot*(s: string; tone = stGood) =
  ## (0.99.44) A dot of the state's color and its word -- "Online", "Busy", "Offline" --; while
  ## working (`stWorking`) the dot breathes.
  let st = style(size = smallText(0.9))
  let d = dp(8)
  let r = place(d + dp(6) + textWidth(s, st), FontH)
  let c = toneColor(tone)
  let cx = float(r.x + d div 2)
  let cy = float(r.y + r.h div 2)
  if tone == stWorking:
    let t = float(ui.now mod 1600) / 1600
    disc(cx, cy, float(d) / 2 + t * float(d) * 0.6, withAlpha(c, int(90 * (1 - t))))
    wakeIn(40)
  disc(cx, cy, float(d) / 2, c)
  text(r.x + d + dp(6), r.y + (r.h - lineHeight(st)) div 2, s, hereInk(), st)
  if accessOn: accessNode(arLabel, s, r = r)
  ui.lastRect = r

proc statusPill*(s: string; tone = stInfo; glyph = "") =
  ## (0.99.44) A state in a small pill -- "Step 2/5", "Failed", "Released" --: its color's pale one
  ## behind it, a line of it round it, a dot (or `glyph`: `nfCheck`, `nfTimes`) and the words in it.
  ## In Classic a square label, white in a black line.
  let st = style(bold = true, size = smallText(0.78))
  let c = toneColor(tone)
  let g = if glyph.len > 0: glyph else: "\u25CF"
  let gst = style(size = smallText(if glyph.len > 0: 0.78 else: 0.5))
  let gw = textWidth(g, gst)
  let tw = textWidth(s, st)
  var r = place(gw + tw + dp(20), dp(22))
  r.w = min(r.w, gw + tw + dp(20))         # (in a form's field, a row's wide cell: its own width)
  let back = if glassLook(): mixColor(th.window, c, if darkNow(): 0.22 else: 0.1) else: th.field
  if glassLook():
    roundRect(r, float(r.h) / 2, back)
    roundFrame(r, float(r.h) / 2, 1, mixColor(th.window, c, if darkNow(): 0.5 else: 0.3))
  else:
    # (0.99.49: Classic's has 3.1's corners: a white label in a line)
    fill(r, back)
    box(r, th.edge)
  let ink = readsOn(c, back)
  text(r.x + dp(8), r.y + (r.h - lineHeight(gst)) div 2, g, ink, gst)
  text(r.x + dp(8) + gw + dp(4), r.y + (r.h - lineHeight(st)) div 2, s, ink, st)
  if accessOn: accessNode(arLabel, s, r = r)
  ui.lastRect = r

# ---- a box that keeps its shape ------------------------------------------------------------------

proc aspectBox*(ratio: float; w = 0): Rect =
  ## (0.99.44) A place as wide as the row (or `w`), as high as `ratio` says -- 16 / 9, 4 / 3, 1 --:
  ## a picture's, a video's, a map's. Draw in it, or `pushFrame` it for controls.
  let ww = if w > 0: w else: available()
  place(ww, max(1, int(float(ww) / max(0.01, ratio))))

template aspectBox*(ratio: float; body: untyped) =
  ## (0.99.44) `body` laid out in a place of the row's width that keeps `ratio`.
  let aspectR = aspectBox(ratio)
  pushFrame(aspectR)
  try:
    body
  finally:
    discard popFrame()

# ---- slides --------------------------------------------------------------------------------------

type CarouselState* = object
  ## (0.99.44) A `carousel`'s place: the slide shown, and how far a finger has moved it.
  slide*: int
  drag: int
  t0: int
  fromX: float
  at: Rect             # (its place this frame)

proc beginCarousel*(c: var CarouselState; count, h: int; key = ""): Rect =
  ## (0.99.44) Starts a carousel `h` high of `count` slides: the slide's place to draw it in
  ## (`c.slide` the one shown). `endCarousel` draws its arrows and dots, takes a finger's swipe
  ## and the arrow keys.
  c.slide = clamp(c.slide, 0, max(0, count - 1))
  let r = place(0, h, fill = true)
  let id = makeId(fnv(key, static(fnv("carousel:"))))
  var hit = interact(id, r, focusable = true, sideways = true)
  if hit.sideways: c.drag = hit.dx
  if hit.swiped == sdLeft and c.slide < count - 1:
    inc c.slide
    (c.t0, c.fromX) = (ui.now, float(r.w + c.drag))
  elif hit.swiped == sdRight and c.slide > 0:
    dec c.slide
    (c.t0, c.fromX) = (ui.now, float(-r.w + c.drag))
  elif hit.swiped != sdNone or not ui.mouseDown:
    if c.drag != 0 and not ui.mouseDown: (c.t0, c.fromX) = (ui.now, float(c.drag))
    c.drag = 0
  if hit.focused and canInput():
    if keyHit(wayKey(KeyLeft)) and c.slide > 0: (dec c.slide; (c.t0, c.fromX) = (ui.now, -float(r.w)))
    elif keyHit(wayKey(KeyRight)) and c.slide < count - 1: (inc c.slide; (c.t0, c.fromX) = (ui.now, float(r.w)))
  # (gliding to its place after a swipe or an arrow: 260 ms)
  var off = float(c.drag)
  let t = (ui.now - c.t0)
  if c.t0 > 0 and t < 260 and c.drag == 0:
    let k = 1 - pow(1 - float(t) / 260, 3)
    off = c.fromX * (1 - k)
    wakeIn(16)
  let sr = rect(r.x + int(off), r.y, r.w, r.h)
  c.at = r
  pushClip(intersect(r, clipRect()))
  pushFrame(sr)
  r

proc endCarousel*(c: var CarouselState; count: int) =
  ## (0.99.44) Ends a `beginCarousel`: the arrows at its sides (none on a touch screen), the dots
  ## under it.
  discard popFrame()
  popClip()
  let r = c.at
  if not ui.touch and count > 1:
    let d = dp(32)
    for (dir, g) in [(-1, inWay(nfChevronLeft)), (1, inWay(nfChevronRight))]:
      let ok = (dir < 0 and c.slide > 0) or (dir > 0 and c.slide < count - 1)
      if not ok: continue
      let ar = rect(if dir < 0: r.x + dp(8) else: r.x + r.w - d - dp(8), r.y + (r.h - d) div 2, d, d)
      let hit = interact(makeId(fnv(dir, static(fnv("carousel-arrow:")))), ar, focusable = false)
      disc(float(ar.x + d div 2), float(ar.y + d div 2), float(d) / 2, withAlpha(th.field, 230))
      ring(float(ar.x + d div 2), float(ar.y + d div 2), float(d) / 2, 1, if th.edge.a != 0: th.edge else: th.line)
      text(ar.x + (d - textWidth(g)) div 2, ar.y + (d - FontH) div 2, g, if hit.hover: th.text else: th.gray)
      if hit.clicked:
        c.slide += dir
        (c.t0, c.fromX) = (ui.now, float(dir * r.w))
  var p = c.slide
  if pageDots(p, count):
    (c.t0, c.fromX) = (ui.now, float((p - c.slide) * r.w))
    c.slide = p

template carousel*(c: var CarouselState; count, h: int; body: untyped) =
  ## (0.99.44) Slides swiped across -- a finger's swipe, the arrows at its sides, the dots under it,
  ## Left and Right --, `count` of them `h` high; `body` draws the one shown, `c.slide`:
  ##
  ## .. code-block:: nim
  ##   carousel(rooms, photos.len, dp(200)):
  ##     drawBitmapCover(place(0, dp(200), fill = true), photos[rooms.slide])
  discard beginCarousel(c, count, h)
  try:
    body
  finally:
    endCarousel(c, count)

# ---- the steps of a task, each in its state -------------------------------------------------------

type StepState* = enum
  ## (0.99.44) A step's state in a `stepTrack`.
  ssWaiting, ssWorking, ssDone, ssFailed, ssSkipped

proc stepTrack*(steps: openArray[string]; states: openArray[StepState]; notes: openArray[string] = [];
                key = ""): int {.discardable.} =
  ## (0.99.44) The steps of a task -- a release's install, build, test, scan, deploy -- each in its
  ## state: waiting a ring, at work a ring going round, done a pale green one with a tick, failed a
  ## pale red one with a cross, skipped a dash; the line between two the color of the one before
  ## it. Under each its name, and its note (its time: "15.0s"), in mono. The step clicked (one done
  ## or failed), -1 none.
  result = -1
  if steps.len == 0: return
  let d = dp(28)
  let hasNotes = notes.len > 0
  let nst = style(mono = true, size = smallText(0.8))
  let r = place(0, d + dp(6) + FontH + (if hasNotes: lineHeight(nst) + dp(2) else: 0), fill = true)
  let slot = r.w div steps.len
  let good = goodColor()
  let bad = badColor()
  let work = accentColor()
  let quiet = mixColor(th.window, th.text, 0.18)
  if accessOn: accessBegin(arList, "", r, makeId(fnv(key, static(fnv("steptrack:")))))
  for i, s in steps:
    let state = if i < states.len: states[i] else: ssWaiting
    let cx = r.x + slot * i + slot div 2
    let cy = r.y + d div 2
    if i < steps.high:
      let nx = r.x + slot * (i + 1) + slot div 2
      let lc = case state
               of ssDone: good
               of ssFailed: bad
               of ssWorking: work
               else: quiet
      let x0 = float(cx + d div 2 + dp(3))
      let x1 = float(nx - d div 2 - dp(3))
      thickLine(x0, float(cy), x1, float(cy), float(max(1, dp(2))), quiet)
      if state in {ssDone, ssFailed}: thickLine(x0, float(cy), x1, float(cy), float(max(1, dp(2))), lc)
      elif state == ssWorking:
        thickLine(x0, float(cy), x0 + (x1 - x0) * 0.35, float(cy), float(max(1, dp(2))), lc)
    let id = makeId(fnv(i, fnv(s, fnv(key, static(fnv("step:"))))))
    let cr = rect(cx - d div 2, r.y, d, d)
    let hit = interact(id, cr, focusable = false, enabled = state in {ssDone, ssFailed})
    if hit.clicked: result = i
    let fx = float(cx)
    let fy = float(cy)
    let rad = float(d) / 2
    case state
    of ssWaiting:
      disc(fx, fy, rad, th.field)
      ring(fx, fy, rad - 0.5, 1.2, quiet)
    of ssWorking:
      disc(fx, fy, rad + float(dp(3)), withAlpha(work, 30))
      disc(fx, fy, rad, mixColor(th.field, work, 0.08))
      ring(fx, fy, rad - 0.5, 1.2, withAlpha(work, 90))
      let a0 = float(ui.now mod 1000) / 1000 * 2 * PI
      arc(fx, fy, rad - float(dp(5)), a0, a0 + PI * 1.3, float(max(2, dp(2))), work)
      wakeIn(33)
    of ssDone:
      disc(fx, fy, rad, mixColor(th.field, good, 0.14))
      ring(fx, fy, rad - 0.5, 1.2, mixColor(th.field, good, 0.45))
      let k = rad * 0.32
      let w = max(1.6, float(dp(2)))
      checkStroke(fx, fy, k, w, good)
    of ssFailed:
      disc(fx, fy, rad, mixColor(th.field, bad, 0.14))
      ring(fx, fy, rad - 0.5, 1.2, mixColor(th.field, bad, 0.45))
      let k = rad * 0.28
      let w = max(1.6, float(dp(2)))
      thickLine(fx - k, fy - k, fx + k, fy + k, w, bad)
      thickLine(fx - k, fy + k, fx + k, fy - k, w, bad)
    of ssSkipped:
      disc(fx, fy, rad, th.field)
      ring(fx, fy, rad - 0.5, 1.2, quiet)
      thickLine(fx - rad * 0.3, fy, fx + rad * 0.3, fy, max(1.6, float(dp(2))), th.gray)
    let now = state == ssWorking
    let lw = textWidth(s, now)
    text(cx - lw div 2, r.y + d + dp(6), s, (if state == ssWaiting: hereMuted() else: hereInk()), now)
    if hasNotes and i < notes.len and notes[i].len > 0:
      let nw = textWidth(notes[i], nst)
      text(cx - nw div 2, r.y + d + dp(6) + FontH + dp(2), notes[i], hereMuted(), nst)
    if accessOn:
      let k = accessNode(arListItem, s, value = $state, id = id, r = cr,
                         states = (if now: {asSelected} else: {}))
      accessItem(k, i + 1, steps.len)
  if accessOn: accessEnd()
  ui.lastRect = r

# ---- a message's box: one line that grows (0.99.45) ------------------------------------------------

type ComposerEvent* = object
  ## (0.99.45) What happened in a `composer` this frame.
  sent*: bool          ## Enter (Shift+Enter is a new line) or its send button: `text` is to send
  text*: string        ## ... what was in the box -- the box is empty again
  attach*: bool        ## its + pressed (a file, a picture: the app's to ask)
  stop*: bool          ## its stop button pressed, while `busy`

var composerLines: Table[Id, tuple[sig: uint32; w, n: int]]
  # (each box's lines at its width, made again only when its text or width changes: none at rest)

proc composer*(s: var string; placeholder = "Message"; maxLines = 6; busy = false; attach = true;
               w = 0; enabled = true; key = ""): ComposerEvent {.discardable.} =
  ## (0.99.45) The box a message is written in, as today's chat apps have it: one line 44 points
  ## high -- not a tall box waiting --, growing a line at a time as the words wrap, to `maxLines`
  ## (then it scrolls); a + at its start (`attach`), the send button at its end, filled when
  ## there is something to send; Enter sends, Shift+Enter starts a line, a phone's keyboard says
  ## Send. `busy` (an answer coming): the send button is a stop button. The text sent comes in
  ## `text`, the box emptied.
  ##
  ## .. code-block:: nim
  ##   let e = composer(draft, "Ask anything", busy = chat.busy)
  ##   if e.sent: chat.send(e.text)
  ##   if e.stop: chat.stop()
  let id = makeId(fnv(key, static(fnv("composer"))))
  let total = if w > 0: w else: layoutWidth()
  let bs = max(dp(28), FontH + dp(10))           # (its round buttons)
  let pad = dp(8)
  let tx0 = pad + (if attach: bs + dp(6) else: dp(6))
  let tw = max(dp(40), total - tx0 - bs - pad - dp(8))
  let sig = fnv(s, uint32(tw))
  var kept = composerLines.getOrDefault(id, (0'u32, -1, 1))
  if kept.sig != sig or kept.w != tw:
    kept = (sig, tw, max(1, wrappedLines(s, tw - 8).len + ord(s.endsWith('\n'))))
    composerLines[id] = kept
  let lines = clamp(kept.n, 1, max(1, maxLines))
  let h = max(dp(44), lines * FontH + dp(20))
  let r = place(total, h, fill = w <= 0)
  let face = if fieldStyle.styleOn: fieldStyle.face.color else: th.field
  let rad = if fieldStyle.styleOn: styleRadius(fieldStyle, r)
            elif glassLook(): float(min(dp(22), r.h div 2)) else: 0.0
  roundRect(r, rad, face)
  let quiet = mixColor(th.fieldText, face, 0.45)
  let by = r.y + r.h - pad - bs + dp(2)          # (the buttons at the last line, as it grows)
  if attach:
    let ab = rect(r.x + pad, by, bs, bs)
    let hit = control(makeId(fnv("attach", uint32(id))), ab, arButton, "Attach", enabled = enabled)
    if hit.down or (enabled and showsHover(hit)):
      roundRect(ab, float(bs) / 2, mixColor(face, th.fieldText, if hit.down: 0.14 else: 0.07))
    let k = bs * 5 div 8
    image(ab.x + (bs - k) div 2, ab.y + (bs - k) div 2, glyphIcon(nfPlus, if enabled: quiet else: th.gray, k))
    if hit.focused: focusDots(inset(ab, 1))
    if hit.clicked: result.attach = true
  let er = if lines == 1: rect(r.x + tx0, r.y + (r.h - FontH - dp(6)) div 2, tw, FontH + dp(6))
           else: rect(r.x + tx0, r.y + dp(8), tw, r.h - dp(16))
  let focused = ui.focus == id and enabled
  var send = false
  if focused:
    ui.takesEnter = true                         # (Enter is the box's: a default button leaves it)
    if ui.key == KeyEnter and ShiftPressed notin ui.mods and keyHit(KeyEnter):
      send = s.strip.len > 0 and not busy        # (used: not a new line -- Shift+Enter is one)
  accessNameOr(placeholder)
  textKeyboard(kbText, keSend)                   # (a phone's keyboard: Send)
  discard editAt(id, s, er, multi = true, pass = false, enabled = enabled, frameless = true, wrap = true)
  if placeholder.len > 0 and hintShows(id, s):
    text(er.x + dp(3), er.y + dp(3), placeholder, quiet)
  # (the send button: filled when there is something to send; a stop button while busy)
  let sb = rect(r.x + r.w - pad - bs, by, bs, bs)
  let can = enabled and (busy or s.strip.len > 0)
  let hit = control(makeId(fnv("send", uint32(id))), sb, arButton, (if busy: "Stop" else: "Send"),
                    enabled = can)
  let fillC = if can: accentColor() else: mixColor(face, th.fieldText, 0.16)
  let inkC = if can: accentInk() else: quiet
  if glassLook() or fieldStyle.styleOn:
    roundRect(sb, float(bs) / 2, if hit.down: mixColor(fillC, color(0, 0, 0), 0.15) else: fillC)
  else:
    buttonFace(sb, hit.down, 1)
  let k = bs * 9 div 16
  image(sb.x + (bs - k) div 2, sb.y + (bs - k) div 2,
        glyphIcon(if busy: nfSquare else: nfArrowUp, (if glassLook() or fieldStyle.styleOn: inkC else: th.text), k))
  if hit.focused: focusDots(inset(sb, 1))
  if hit.clicked:
    if busy: result.stop = true
    else: send = s.strip.len > 0
  if send:
    result.sent = true
    result.text = s
    s = ""
    ui.focus = id                                # (the keys stay in the box for the next one)
  # (its line, and the ring while it has the keys)
  let line = if fieldStyle.styleOn and fieldStyle.border.a != 0: fieldStyle.border
             elif glassLook(): (if th.edge.a != 0: th.edge else: th.line) else: th.frame
  if glassLook() or fieldStyle.styleOn:
    roundFrame(r, rad, 1, line)
    if focused:
      let ring = if fieldStyle.styleOn and fieldStyle.selected.color.a != 0: fieldStyle.selected.color
                 else: accentColor()
      roundFrame(inset(r, -2), rad + 2, 2, withAlpha(ring, 110))
  else: fieldFrame(r, enabled)
  ui.lastId = id
  ui.lastRect = r

# ---- at work: three dots and a word (0.99.45) -------------------------------------------------------

proc workingDots*(label = "Working"; small = true) =
  ## (0.99.45) Something at work -- an answer being written, a page loading --: three dots that
  ## brighten in turn and `label` after them, in a line of its own (a chat's "••• Working"). It
  ## moves only while it is drawn, and not at all when less movement is asked.
  let st = if small: style(size = smallText(0.9)) else: TextStyle()
  let lh = lineHeight(st)
  let d = max(3, lh div 5)
  let gap = d * 3
  let dotsW = gap * 2 + d * 2
  let lw = if label.len > 0: textWidth(label, st) + dp(8) else: 0
  let r = place(dotsW + lw, lh + dp(4))
  let ink = hereMuted()
  let phase = if smoothScrolling: float(ui.now mod 1200) / 1200.0 else: 1.0
  for i in 0 .. 2:
    let p = phase - float(i) * 0.18
    let lit = if p >= 0 and p < 0.45: sin(p / 0.45 * PI) else: 0.0
    disc(float(r.x + d + i * gap), float(r.y + r.h div 2), float(d), withAlpha(ink, 90 + int(165 * lit)))
  if label.len > 0: text(r.x + dotsW + dp(8), r.y + (r.h - lh) div 2, label, ink, st)
  if accessOn: accessNode(arLabel, (if label.len > 0: label else: "Working"), id = 0, r = r)
  if smoothScrolling: wakeIn(33)
  ui.lastId = 0
  ui.lastRect = r
