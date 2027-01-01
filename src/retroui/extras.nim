## More widgets: icons, search box, switch, segmented buttons, expander,
## card, chips, badges, star rating, busy spinner, toasts, color and time
## pickers, a fast line viewer for big texts (logs, hex dumps), settings
## rows, avatars, steps, banners, pages, a bottom navigation bar, a
## floating action button, sparklines, progress rings, empty and busy
## states, and label / value lists.

import std/[strutils, math, tables, hashes, json, os]
import wholefile
import std/unicode except strip   # (its strip cuts letters: docs/nim-bugs.md)
import core, widgets, business, platform, nerdicons, pixelicons, lru
from widgets {.all.} import toolWordRoom
import uirelays/input

template th: untyped = ui.theme

proc orText(c: Color): Color {.inline.} =
  bareInk(c)

# ---- icons and labels ------------------------------------------------------------------

proc icon*(glyph: string; color = Color(); size = 1.0): Rect {.discardable.} =
  ## An icon of the icon font (`nfStar`...) as a widget, `size` times the
  ## text size; returns where it is.
  let st = style(size = size)
  result = place(textWidth(glyph, st), lineHeight(st))
  ui.lastId = 0
  ui.lastRect = result
  text(result.x, result.y, glyph, orText(color), st)

proc iconLabel*(glyph, s: string; color = Color(); iconColor = Color();
                bold = false) =
  ## An icon followed by a label: `iconLabel(nfFolder, "Documents")`.
  let gw = textWidth(glyph)
  let tw = labelWidth(s, bold)
  let r = place(gw + dp(6) + tw, FontH)
  ui.lastId = 0
  ui.lastRect = r
  text(r.x, r.y, glyph, if iconColor.a == 0: orText(color) else: iconColor)
  drawLabel(r.x + gw + dp(6), r.y, s, orText(color), bold)

proc heading*(s: string; level = 1; color = Color()) =
  ## A title in large bold text (level 1 largest .. 4). (0.99.38) Wrapped at its words when it is
  ## wider than its room, as `label(s, size)` is -- a long title was cut (Jamra's stories).
  let size = case level
    of 1: 1.6
    of 2: 1.35
    of 3: 1.15
    else: 1.0
  let st = style(bold = true, size = size)
  let shown = tr(s)
  if textWidth(shown, st) > cellRoom() and cellRoom() > dp(40):
    label(s, size, bold = true, color = color)
    return
  let s = shown
  # (taller by what its marks reach out of the line: vowelled Arabic -- `inkReach`)
  let reach = inkReach(s, st)
  let r = place(textWidth(s, st), lineHeight(st) + reach.above + reach.below)
  ui.lastId = 0
  ui.lastRect = r
  text(r.x, r.y + reach.above, s, orText(color), st)

proc styledText*(s: string; st: TextStyle; color = Color()) =
  ## One line of text in any style (`style(italic = true, size = 1.2)`), taller by what its marks
  ## reach out of the line (vowelled Arabic: `inkReach`).
  let reach = inkReach(s, st)
  let r = place(textWidth(s, st), lineHeight(st) + reach.above + reach.below)
  ui.lastId = 0
  ui.lastRect = r
  text(r.x, r.y + reach.above, s, orText(color), st)

# ---- search box ------------------------------------------------------------------------

proc searchBox*(s: var string; placeholder = "Search"; w = 0;
                enabled = true): bool {.discardable.} =
  ## A text box with a magnifier and a clear button; true when the text
  ## changed. Esc clears it. (On a phone its keyboard's Enter says Search. 0.99.59: true too when the word its keyboard still
  ## holds did: look for `withWord(s)`, as one types.)
  if not ui.nextKeyboard.set: textKeyboard(kbText, keSearch)
  let r = place(if w > 0: w else: 0, EditH, fill = w <= 0)
  let id = idOf(s, "search")
  let gl = glassLook() or fieldStyle.styleOn      # (the app's `fieldStyle`: drawn as Glass's)
  # (the phone looks, 0.93: the magnifier as big as the line's letters, in the middle of the
  # capsule's round end -- as far from its end as from its top --, the text a little after it)
  let isz = if gl: max(dp(10), FontH * 4 div 5) else: 0
  let ip = if gl: max(dp(3), (r.h - isz) div 2) else: 0
  let iw = if gl: ip + isz + dp(6) else: r.h
  # (0.99.59: the button there for a word a phone's keyboard still holds, and while it is pressed)
  let cw = if s.len > 0 or (ui.focus == id and ui.composing.len > 0) or ui.active == id + 5: r.h else: 0
  if gl:
    # (Glass, Harmony: a text box's capsule -- `fieldFace`, its ring outside it while it has the
    # keys; Gloss: a capsule cut into its bar, as phones had it then)
    if styledField(r, enabled, enabled and ui.focus == id, hot = hovered(r)): discard
    elif glossLook():
      # (iOS 6's: a steel line round it, a shadow inside along its top)
      let rad = float(r.h) / 2
      roundRect(r, rad, if lumaOfColor(th.window) < 128: color(0, 0, 0) else: glossTint(color(124, 143, 164)))
      roundRect(inset(r, 1), rad - 1, th.field)
    else: fieldFace(r, th.field, enabled, enabled and ui.focus == id)
    let k = float(isz)
    let x0 = float(r.x + ip)
    let rho = k * 0.34
    let cx = x0 + k * 0.42
    let cy = float(r.y) + float(r.h) / 2 - k * 0.08
    let sw = max(1.5, k / 11)
    let ink = if modernGlass(): mixColor(th.fieldText, th.field, 0.12) else: mixColor(th.fieldText, th.field, 0.45)   # (0.99.46: iOS's, dark)
    ring(cx, cy, rho, sw, ink)
    thickLine(cx + rho * 0.6, cy + rho * 0.6, x0 + k * 0.92, cy + k * 0.5, sw * 1.2, ink)
  else:
    fill(r, th.field)
    fieldFrame(r, enabled)
    let glass = retroOr(pxSearch, nfSearch)
    let gw = textWidth(glass)
    text(r.x + (iw - gw) div 2, r.y + (r.h - FontH) div 2, glass, hintInk())
  # (Glass: the text's box inside the field's hairline, not over it)
  # (its text's box ends where the capsule's round end begins: its face is a rectangle)
  let er = if gl: rect(r.x + iw - 3, r.y + 1,
                      r.w - iw + 3 - cw - 1 - (if cw > 0: 0 else: r.h div 2 + 1), r.h - 2)
           else: rect(r.x + iw - 4, r.y, r.w - iw + 4 - cw, r.h)
  if accessOn: accessNameOr(tr(placeholder))
  result = editAt(id, s, er, false, false, enabled, frameless = true)
  let word = if ui.focus == id and ui.composing.len > 0: cast[int](hash(ui.composing) or 1) else: 0
  if state(id + 6).aux != word:
    var kept = state(id + 6)
    kept.aux = word
    state(id + 6) = kept
    result = true
  if not gl: fieldFrame(r, enabled)
  elif glossLook() and not fieldStyle.styleOn: glossTopShade(inset(r, 1), float(r.h) / 2 - 1, [87, 41, 15])
  if hintShows(id, s):
    pushClip(inset(er, 1))
    # (as it is when nothing translates: `tr` gives a copy of a text that is not a literal)
    if translating(): text(er.x + 3, r.y + (r.h - FontH) div 2, tr(placeholder), hintInk())
    else: text(er.x + 3, r.y + (r.h - FontH) div 2, placeholder, hintInk())
    popClip()
  if cw > 0:
    let cr = rect(r.x + r.w - cw, r.y, cw, r.h)
    let hit = interact(id + 5, cr, focusable = false, enabled = enabled, holdToo = true)
    if accessOn: accessNode(arButton, "Clear", id = id + 5, r = cr, states = accessStates(enabled))
    let xw = textWidth(nfTimesCircle)
    text(cr.x + (cw - xw) div 2, cr.y + (cr.h - FontH) div 2, nfTimesCircle,
         if hit.showsHover: th.fieldText else: hintInk())
    if hit.clicked or (ui.focus == id and keyHit(KeyEsc)):
      s = ""
      ui.focus = id
      keyboardForget()
      result = true

# ---- a field with its label and caption; a one-time code's boxes (0.93) ---------------------------

proc quietInk*(bg = Color()): Color =
  ## Secondary words -- a field's caption, a note under a row -- quieter than the text but still
  ## read clearly on `bg` (the window when not given): the text's color moved toward `bg` only
  ## as far as 4.5 to 1 allows.
  let bg = if bg.a == 0: ui.theme.window else: bg
  let goal = if moreContrast: 7.0 else: 4.5      # (more contrast asked: 7 to 1, 0.95)
  var k = 0.55
  result = mixColor(ui.theme.text, bg, k)
  while contrastOf(result, bg) < goal and k > 0:
    k -= 0.05
    result = mixColor(ui.theme.text, bg, max(0.0, k))

proc badInk(): Color =
  ## (words saying something is wrong: the scheme's red, darker on a light window -- lighter on
  ## a dark one -- until it reads clearly there)
  let a = badColor()
  let toward = if lumaOfColor(ui.theme.window) < 128: color(255, 255, 255) else: color(0, 0, 0)
  result = a
  var k = 0.0
  while contrastOf(result, ui.theme.window) < 4.5 and k < 0.8:
    k += 0.05
    result = mixColor(a, toward, k)

var fieldsCheckedAt = -9

proc checkFields*() =
  ## Every `inputField` with a `check` or `required` shows what is wrong now, those not yet left
  ## too -- the form's Save pressed (0.94): its errors in their places, the rest kept as typed.
  fieldsCheckedAt = ui.frameNo

proc inputField*(label: string; s: var string; caption = ""; icon = ""; error = "";
                 hint = ""; password = false; enabled = true; w = 0;
                 check: proc (s: string): string = nil; required = false): bool {.discardable.} =
  ## A text box with what goes with it, as phones draw a form's field (0.93): its `label` over
  ## it, an `icon` (a glyph: `nfEnvelope`...) in its start, a `caption` under it -- a hint of what to
  ## type, in quieter words -- and `error` in the caption's place when what is typed is not
  ## right (the box ringed in red). The label and the caption start where the icon does, a
  ## little room between them and the box (`lookGap`); `password`: dots, and an eye at its end
  ## to show what is typed. True when the text changed. In the phone looks the box is a capsule
  ## drawn with shadows, its ring outside it while it has the keys; in the 3.1 look a sunk box.
  ##
  ## `check` says what is wrong with what is typed ("" nothing), as forms should (0.94): not
  ## while the first characters go in, but once the box is left; from then on at every change,
  ## so the message goes as soon as it is put right. `required`: the label marked with a star,
  ## and left empty "Required". A screen reader hears the message when it comes. An empty box
  ## left is not wrong yet; `checkFields()` -- on Save -- shows every message.
  let id = idOf(s, "inputfield:" & label)
  let g = lookGap()
  let gl = glassLook() and not glossLook()
  let lst = style(size = 0.92)
  let cst = style(size = 0.86)
  let lh = if label.len > 0: lineHeight(lst) else: 0
  # (its own check: once the box has been left, then at every change -- 0.94)
  var vst = state(id + 12)             # (aux: left once; aux2: the message said)
  # (left with something typed in it -- an empty one is not wrong yet --, or the form saved)
  if ui.focus != id and vst.anchor == 1 and enabled and s.len > 0: vst.aux = 1
  if fieldsCheckedAt >= ui.frameNo - 1: vst.aux = 1
  vst.anchor = ord(ui.focus == id)
  var why = error
  if why.len == 0 and vst.aux == 1:
    if required and s.strip.len == 0: why = tr("Required")
    elif check != nil: why = check(s)
  if accessOn and why.len > 0 and vst.aux2 == 0: accessAnnounce(tr(label) & ": " & why)
  vst.aux2 = ord(why.len > 0)
  state(id + 12) = vst
  let error = why
  let note = if error.len > 0: error else: caption
  let ch = if note.len > 0: lineHeight(cst) else: 0
  let total = lh + (if lh > 0: g else: 0) + EditH + (if ch > 0: g + ch else: 0)
  let whole = place(if w > 0: w else: 0, total, fill = w <= 0)
  let fr = rect(whole.x, whole.y + lh + (if lh > 0: g else: 0), whole.w, EditH)
  # (the icon as big as the line's letters, in the middle of the capsule's end)
  let isz = if icon.len > 0: max(dp(10), FontH * 4 div 5) else: 0
  let ip = if icon.len == 0: 0 elif gl: max(dp(3), (fr.h - isz) div 2) else: dp(5)
  let indent = if icon.len > 0: ip else: textInset(fr)
  let tw = if password: fr.h else: 0                  # (the eye's room at its end)
  var st = state(id + 11)          # (its own: the box's text state is `editAt`'s)
  let shown = password and st.aux2 == 1
  # the label
  if lh > 0:
    let lx = whole.x + (if gl or icon.len > 0: indent else: 0)
    text(lx, whole.y, tr(label), if enabled: hereInk() else: hereMuted(), lst)
    if required:
      text(lx + textWidth(tr(label), lst) + dp(2), whole.y, "*", readsHere(badInk(), 4.0), lst)
  # the box
  let focused = enabled and ui.focus == id
  let bad = error.len > 0 and enabled
  fieldFace(fr, ui.theme.field, enabled, focused, hot = enabled and hovered(fr))
  if bad:
    if glassLook():
      let (rr, sm) = smoothShape(fr, fieldRadius(fr))
      roundFrame(fr, rr, float(max(1, dp(1))) * 1.5, badColor(), sm)
    else: box(fr, badColor())
  if icon.len > 0:
    let ink = if bad: badColor() elif enabled: mixColor(ui.theme.fieldText, ui.theme.field, 0.4)
              else: ui.theme.gray
    image(fr.x + ip, fr.y + (fr.h - isz) div 2, glyphIcon(icon, ink, isz))
  # the text: inside the box, after the icon, short of the eye (a little in from the box's top and
  # foot, so its face stays in a capsule's round ends)
  let tx = if icon.len > 0: fr.x + ip + isz + dp(6) else: fr.x + textInset(fr)
  let vy = max(1, fr.h div 10)
  let er = rect(tx - 3, fr.y + vy, fr.x + fr.w - tw - (if tw > 0: 0 else: max(dp(3), indent)) - (tx - 3),
                fr.h - 2 * vy)
  if accessOn: accessNameOr(tr(label) & (if required: ", " & tr("required") else: ""))
  if password: textKeyboard(kbPassword)
  result = editAt(id, s, er, false, password and not shown, enabled, frameless = true)
  if hint.len > 0 and hintShows(id, s):
    pushClip(er)
    text(tx, fr.y + (fr.h - FontH) div 2, tr(hint), hintInk())
    popClip()
  if password:
    let eye = rect(fr.x + fr.w - tw, fr.y, tw, fr.h)
    let hit = interact(id + 7, eye, focusable = false, enabled = enabled)
    if accessOn:
      accessNode(arToggleButton, if shown: "Hide password" else: "Show password", id = id + 7, r = eye,
                 states = accessStates(enabled) + (if shown: {asPressed} else: {}))
    let gs = max(dp(10), FontH * 4 div 5)
    image(eye.x + (eye.w - gs) div 2, eye.y + (eye.h - gs) div 2,
          glyphIcon(if shown: nfEyeSlash else: nfEye,
                    if hit.showsHover: ui.theme.fieldText else: mixColor(ui.theme.fieldText, ui.theme.field, 0.4), gs))
    if hit.clicked:
      st.aux2 = if shown: 0 else: 1
      ui.focus = id
      ui.redraw = true
  state(id + 11) = st
  # the caption, or what is wrong
  if ch > 0:
    let ny = fr.y + fr.h + g
    text(whole.x + (if gl or icon.len > 0: indent else: 0), ny,
         ellipsize(tr(note), whole.w - indent, cst),
         if bad: readsHere(badInk(), 4.0) else: hereMuted(), cst)
  ui.lastId = id
  ui.lastRect = whole

var codeTyped: Table[Id, int]   # (when each code box was last typed in: its caret blinks a while from there)

proc codeInput*(s: var string; digits = 6; numeric = true; enabled = true;
                label = "Code"): bool {.discardable.} =
  ## A one-time code's boxes (0.93): `digits` of them in a row, the code `s` a character in
  ## each -- typed, each fills the next box; Backspace empties the last; a code pasted (Ctrl+V)
  ## fills them all. `numeric`: digits only, and a phone's keyboard of digits. One stop for Tab;
  ## true when the code changed (it is whole when `s.len == digits`).
  let id = idOf(s, "code:" & label)
  let sBefore = s
  let gap = dp(8)
  let avail = cellRoom()
  let bw = max(FontH + dp(6), min(EditH + dp(8), (avail - gap * (digits - 1)) div max(1, digits)))
  let bh = max(EditH + dp(8), bw * 6 div 5)
  let r = place(bw * digits + gap * (digits - 1), bh)
  var hit = interact(id, r, enabled = enabled)
  let focused = enabled and ui.focus == id
  if hit.clicked: ui.focus = id
  var t = s
  if t.len > digits: t.setLen(digits)
  if focused and canInput():
    ui.takesText = true
    ui.editsText = true
    ui.keyboard = if numeric: kbNumber else: kbText
    ui.keyboardEnter = keDone
    template take(src: string) =
      for c in src:
        if t.len >= digits: break
        if numeric and c notin {'0' .. '9'}: continue
        if not numeric and c notin {'0' .. '9', 'A' .. 'Z', 'a' .. 'z'}: continue
        t.add (if numeric: c else: toUpperAscii(c))
    if ui.typed.len > 0:
      take(ui.typed)
      ui.typed.setLen(0)
    if not ui.keyUsed:
      if ui.key == KeyBackspace and t.len > 0:
        t.setLen(t.len - 1)
        ui.keyUsed = true
      elif ui.key == KeyV and (CtrlPressed in ui.mods or GuiPressed in ui.mods):
        t.setLen(0)
        take(getClipboardText())
        ui.keyUsed = true
      elif ui.key == KeyEsc and t.len > 0:
        t.setLen(0)
        ui.keyUsed = true
  if t != s:
    s = t
    result = true
  let st = style(bold = true, size = 1.25)
  if s != sBefore or not codeTyped.hasKey(id): codeTyped[id] = ui.now
  let typedAt = codeTyped[id]
  for i in 0 ..< digits:
    # (0.99.59: from the left in a right-to-left interface too, as a code is written)
    let b = rect(r.x + (if mirrorsNow(): digits - 1 - i else: i) * (bw + gap), r.y, bw, bh)
    let cur = focused and (i == t.len or (t.len == digits and i == digits - 1))
    let rad = if glassLook() and not glossLook(): float(min(dp(12), bw div 3)) elif glassLook(): float(dp(6)) else: 0.0
    if glossLook(): fieldFace(b, ui.theme.field, enabled, cur)
    elif glassLook():
      if flatLook(): roundRect(b, rad, flatVeil(hot = hit.showsHover))
      else: liftedFace(b, ui.theme.field, rad, sunk = true)
      if cur: focusHalo(b, rad)
    else:
      fill(b, ui.theme.field)
      fieldFrame(b, enabled)
      if cur: box(inset(b, -2), ui.theme.text)
    if i < t.len:
      let c = $t[i]
      let cw = textWidth(c, st)
      text(b.x + (bw - cw) div 2, b.y + (bh - lineHeight(st)) div 2, c,
           if enabled: ui.theme.fieldText else: ui.theme.gray, st)
    elif cur and ((ui.now div 530) mod 2 == 0 or ui.now - typedAt >= CaretBlinkFor):
      # (the caret, blinking in the box the next character goes in)
      fill(rect(b.x + bw div 2 - max(1, dp(1)) div 2, b.y + (bh - FontH) div 2, max(1, dp(1)) + 1, FontH),
           ui.theme.fieldText)
  # (it blinks a while after a digit was typed, then stays: no frames for a box nobody types in)
  if focused and ui.now - typedAt < CaretBlinkFor:
    wakeInShown(r, min(530 - ui.now mod 530, CaretBlinkFor - (ui.now - typedAt)), "a caret blinking")
  if accessOn:
    accessNode(arTextField, label, value = t, id = id, r = r, states = accessStates(enabled),
               help = $digits & " characters")
  ui.lastId = id
  ui.lastRect = r

type DropZone* = object
  ## What happened to a `dropZone` this frame.
  files*: seq[string]  ## the files dropped on it: from the system's file manager, or a drag of
                       ## the app's own (`startDrag` of its `kind`)
  browse*: bool        ## it was clicked or tapped (Enter or Space with the focus): show a file
                       ## dialog (`openFileDialog`)
  over*: bool          ## a drag of the app's own is over it now

proc dropZone*(label = "Drop files here or browse"; hint = ""; h = 0; kind = "files";
               enabled = true): DropZone {.discardable.} =
  ## A place to drop files (0.93): a box of dashes as wide as the row, an arrow going up in it,
  ## `label` and under it `hint` -- what files, how big. A drag of the app's own over it (one of
  ## `kind`) makes it solid and says "Release to drop"; files let go on it -- from the system's
  ## file manager too -- come back in `files`. Clicked or tapped: `browse`, for the app's file
  ## dialog. One stop for Tab.
  let id = idOfLabel("dropzone:", label, kind)
  let lst = style(bold = true)
  let hst = style(size = 0.86)
  let hh = if h > 0: h else: max(dp(120), FontH * 3 + dp(56))
  let r = place(0, hh, fill = true)
  var hit = interact(id, r, enabled = enabled)
  if enabled: spaceKey(id, hit)
  result.browse = hit.clicked and enabled
  case dropTarget(r, kind, enabled)
  of dsOver: result.over = true
  of dsDropped: result.files = ui.drag.items
  else: discard
  if enabled:
    let sys = fileDropTarget(r)
    if sys.len > 0: result.files = sys
  let gl = glassLook()
  let dark = lumaOfColor(ui.theme.window) < 128
  let rad = if gl: float(min(dp(14), r.h div 2)) else: 0.0
  let lw = float(max(1, dp(1))) * (if gl: 1.5 else: 1.0)
  if result.over:
    roundRect(r, rad, mixColor(ui.theme.window, ui.theme.text, if dark: 0.12 else: 0.07))
    roundFrame(r, rad, float(max(2, dp(2))), ui.theme.text)
  else:
    let back = if not enabled: ui.theme.window
               elif hit.down: mixColor(ui.theme.window, ui.theme.text, 0.08)
               elif hit.showsHover: mixColor(ui.theme.window, ui.theme.text, 0.04)
               else: mixColor(ui.theme.window, ui.theme.field, 0.5)
    roundRect(r, rad, back)
    dashedRoundFrame(r, rad, lw, mixColor(ui.theme.window, ui.theme.text, if enabled: 0.4 else: 0.2))
  let ink = if enabled: ui.theme.text else: ui.theme.gray
  let isz = max(dp(16), FontH)
  let words = if result.over: tr("Release to drop") else: tr(label)
  let lines = (if hint.len > 0: 2 else: 1)
  let blockH = isz + dp(8) + lineHeight(lst) + (if lines > 1: dp(2) + lineHeight(hst) else: 0)
  var y = r.y + (r.h - blockH) div 2
  image(r.x + (r.w - isz) div 2, y, glyphIcon(nfUpload, ink, isz))
  y += isz + dp(8)
  let lw2 = textWidth(words, lst)
  text(r.x + (r.w - min(lw2, r.w - dp(16))) div 2, y, ellipsizeKept(words, r.w - dp(16), lst)[], ink, lst)
  y += lineHeight(lst) + dp(2)
  if hint.len > 0:
    let t = tr(hint)
    let tw = textWidth(t, hst)
    text(r.x + (r.w - min(tw, r.w - dp(16))) div 2, y, ellipsizeKept(t, r.w - dp(16), hst)[], quietInk(), hst)
  if hit.focused: focusDots(if gl: r else: inset(r, 3))
  if accessOn:
    accessNode(arButton, tr(label), id = id, r = r, states = accessStates(enabled),
               help = if hint.len > 0: tr(hint) else: "")
  ui.lastId = id
  ui.lastRect = r

# ---- switch, segmented buttons --------------------------------------------------------

proc switchSize*(): tuple[w, h: int] =
  ## The size of a switch's slot (bigger on touch screens).
  ## (Gloss: wider, room for its ON and OFF)
  if lumenLook(): return (dp(40), dp(20))        # (0.99.46: WinUI's)
  let h = if glossLook(): (if fingers(): dp(27) else: max(dp(18), FontH + 3))
          elif modernGlass(): (if fingers(): dp(28) else: max(dp(18), FontH + 2))
          elif fingers(): dp(24) else: max(dp(16), FontH + 1)
  # (0.99.46, Glass: iOS's 63 by 28)
  let w = if glossLook(): h * 77 div 27 elif modernGlass(): h * 63 div 28 else: h * 2 + h div 3
  (w, h)

proc drawSwitch*(track: Rect; on, enabled: bool; down = false; thumbX = -1) =
  ## A slide switch in the manner of Windows 3.1: a black-edged slot, navy
  ## on the "on" side with the IEC "I", white with the "O" when off, and a
  ## raised gray thumb with grip lines (at `thumbX` while it is slid). (Glass: a capsule, the
  ## highlight when on, a round white knob.) `switchStyle`, when on, draws it instead (0.99.51: with
  ## its `keepLook`, the look does in its colors).
  let st = lookTinted(switchStyle, 2)
  let off = if st.keepLook: st.face else: Paint()
  let tint = if st.keepLook: st.knob.color else: Color()
  let accentWas = ui.theme.accent
  if st.keepLook and st.selected.color.a != 0: ui.theme.accent = st.selected.color
  defer: ui.theme.accent = accentWas
  if st.styleDraws:
    let s = st
    let inner = inset(track, max(2, dp(2)))
    let kd = inner.h
    let kx = if thumbX >= 0: clamp(thumbX, inner.x, inner.x + inner.w - kd)
             elif on: inner.x + inner.w - kd else: inner.x
    styledFace(s, track, chosen = enabled and (kx > inner.x + 1 or on and thumbX < 0))
    styledKnob(s, float(kx) + kd / 2, float(inner.y) + kd / 2, kd / 2, down)
    if not enabled: roundRect(track, styleRadius(s, track), withAlpha(th.window, 120))
    return
  if lumenLook():
    # (0.99.46: its knob on its way across a quarter of a second, or where a finger holds it)
    let kd = track.h - 2
    let at = if thumbX >= 0: float(thumbX - track.x - 1) / float(max(1, track.w - 2 - kd))
             else: lumenTo(uint32(track.x * 73 + track.y * 7919), if on: 1.0 else: 0.0, 250)
    lumenSwitch(track, if thumbX >= 0: at > 0.5 else: on, at, enabled and canHover() and mouseIn(track),
                down or thumbX >= 0, enabled, off.color, tint)
    return
  if glossLook():
    # (iOS 6's: a capsule, the blue part with ON, the light gray with OFF, each lighter along
    # its foot, a shadow inside along its top; a round knob as tall as the switch between them,
    # lighter at its foot, a light ring in it)
    let dark = lumaOfColor(th.window) < 128
    let kd = track.h
    let kx = if thumbX >= 0: clamp(thumbX, track.x, track.x + track.w - kd)
             elif on: track.x + track.w - kd else: track.x
    let rad = float(track.h) / 2
    roundRect(track, rad, if dark: color(0, 0, 0) else: color(125, 125, 125))
    let inner = inset(track, 1)
    let ir = max(0.0, rad - 1)
    let mid = kx + kd div 2
    let st = style(bold = true, size = if fingers(): 1.07 else: 0.9)
    let ty = track.y + (track.h - lineHeight(st)) div 2
    # (the light along its foot: 16 of its 27)
    let gh = max(2, inner.h * 16 div 27)
    let glow = rect(inner.x + 1, inner.y + inner.h - gh, inner.w - 2, gh)
    pushClip(rect(track.x, track.y, max(0, mid - track.x), track.h))
    let blue = glossTint(color(0, 127, 234))
    roundRect(inner, ir, blue)
    roundRectShaded(glow, float(gh) / 2, mixColor(blue, color(255, 255, 255), 0.1),
                    mixColor(blue, color(255, 255, 255), 0.5))
    let onW = kx - track.x
    if onW > kd div 3:
      let tw = textWidth("ON", st)
      text(track.x + (onW - tw) div 2, ty - 1, "ON", withAlpha(color(0, 0, 0), 64), st)
      text(track.x + (onW - tw) div 2, ty, "ON", color(255, 255, 255), st)
    popClip()
    pushClip(rect(mid, track.y, max(0, track.x + track.w - mid), track.h))
    let gray = if off.color.a != 0: solidOver(off.color, th.window) elif dark: color(58, 58, 62) else: color(238, 238, 238)
    roundRect(inner, ir, gray)
    roundRect(glow, float(gh) / 2, mixColor(gray, color(255, 255, 255), if dark: 0.12 else: 0.4))
    let offX = kx + kd
    let offW = track.x + track.w - offX
    if offW > kd div 3:
      let tw = textWidth("OFF", st)
      text(offX + (offW - tw) div 2, ty, "OFF", if dark: color(170, 170, 176) else: color(123, 123, 123), st)
    popClip()
    # (its inside shaded along its top: bands round its edge, darkest at the top)
    pushClip(rect(inner.x, inner.y, inner.w, max(1, inner.h div 6)))
    for k in 1 .. 4: roundFrame(inner, ir, float(k), withAlpha(color(0, 0, 0), 32))
    popClip()
    let cx = float(kx) + kd / 2
    let cy = float(track.y) + kd / 2
    disc(cx, cy, kd / 2 + 1, withAlpha(color(0, 0, 0), 51))
    disc(cx, cy, kd / 2, if dark: color(0, 0, 0) else: color(97, 97, 97))
    if tint.a != 0:
      discShaded(cx, cy, kd / 2 - 1, mixColor(tint, color(0, 0, 0), if down: 0.24 else: 0.16),
                 mixColor(tint, color(255, 255, 255), 0.35))
    elif down: discShaded(cx, cy, kd / 2 - 1, color(190, 190, 190), color(232, 232, 232))
    else: discShaded(cx, cy, kd / 2 - 1, color(208, 208, 208), color(252, 252, 252))
    ring(cx, cy, kd / 2 - 1, 1, withAlpha(color(255, 255, 255), 153))
    if not enabled:
      roundRect(track, rad, withAlpha(th.window, 130))
    return
  if glassLook():
    let inner = inset(track, 1)
    let kd = inner.h
    let kx = if thumbX >= 0: clamp(thumbX, inner.x, inner.x + inner.w - kd)
             elif on: inner.x + inner.w - kd else: inner.x
    let onPart = kx > inner.x + 1 or on
    if flatLook():
      # (Harmony: the track one color -- the highlight on, the text's gray off --, a white knob
      # a little inside it)
      let rad = float(track.h) / 2
      roundRect(track, rad, if enabled and onPart: accentColor()
                            elif onPart: mixColor(accentColor(), th.window, 0.6)
                            elif off.color.a != 0: off.color
                            else: withAlpha(th.text, (if lumaOfColor(th.window) < 128: 64 else: 46) div
                                                     (if enabled: 1 else: 2)))
      let g = max(1, dp(2)) - 1
      let kr = float(kd) / 2 - float(g)
      let knob = if tint.a != 0: tint else: color(255, 255, 255)
      disc(float(kx) + float(kd) / 2, float(inner.y) + float(kd) / 2, kr,
           if not enabled: mixColor(color(255, 255, 255), th.window, 0.4)
           elif down: mixColor(knob, th.text, 0.08) else: knob)
      return
    if liquidLook():
      # (0.99.44, Liquid Glass: green when on, a quiet gray off; an oblong white knob two pixels
      # in -- a lens of clear glass while it is held)
      let rad = float(track.h) / 2
      # (0.99.46: iOS's gray over what it is on -- a card, not the window)
      let offC = if off.color.a != 0: off.color elif lumaOfColor(th.window) < 128: withAlpha(color(235, 235, 245), 77)
                 else: withAlpha(color(60, 60, 67), 77)
      let onC = if st.keepLook and st.selected.color.a != 0: st.selected.color else: liquidOn()
      let g = max(1, dp(2))
      let kh = max(2, track.h - 2 * g)
      let kw = min(int(float(kh) * 1.54), track.w * 62 div 100)
      let lx = if thumbX >= 0: clamp(thumbX, track.x + g, track.x + track.w - g - kw)
               elif on: track.x + track.w - g - kw else: track.x + g
      let lit = lx > track.x + g + 1 or on
      roundRect(track, rad, if lit and enabled: onC elif lit: mixColor(onC, th.window, 0.5)
                            elif enabled: offC else: withAlpha(offC, 38))
      if moreContrast: roundFrame(track, rad, float(max(1, dp(1))), withAlpha(th.text, 120))
      glassKnob(rect(lx, track.y + g, kw, kh), down, enabled, tint)
      return
    if enabled and onPart and modernGlass(): glassBlue(track, float(track.h) / 2, glow = false)
    elif enabled and onPart: glassAccent(track, float(track.h) / 2)
    elif off.color.a != 0: fillPaint(track, float(track.h) / 2, off)
    else: glassWell(track, float(track.h) / 2, mixColor(th.window, th.text, if enabled: 0.14 else: 0.07))
    let k = rect(kx, inner.y, kd, kd)
    glassKnob(k, down, enabled, tint)
    return
  let inner = inset(track, 1)
  let tw = inner.w div 2
  let tx = if thumbX >= 0: clamp(thumbX, inner.x, inner.x + inner.w - tw)
           elif on: inner.x + inner.w - tw else: inner.x
  # the slot: navy left of the thumb (the "on" part), white right of it
  let onW = tx - inner.x
  fill(rect(inner.x, inner.y, onW, inner.h),
       if not enabled: th.face elif st.keepLook and st.selected.color.a != 0: st.selected.color else: th.select)
  fill(rect(tx + tw, inner.y, inner.x + inner.w - tx - tw, inner.h),
       if not enabled: th.face elif off.color.a != 0: off.color else: th.field)
  box(track, if enabled: th.frame else: th.gray)
  # the symbols: "I" on the navy part, "O" on the white part
  let sh = max(4, inner.h * 9 div 20)
  if onW >= tw div 2:
    let cx = inner.x + onW div 2
    fill(rect(cx - max(1, inner.h div 14), inner.y + (inner.h - sh) div 2,
              max(2, inner.h div 7), sh), if enabled: th.selectText else: th.gray)
  let offW = inner.x + inner.w - tx - tw
  if offW >= tw div 2:
    let cx = float(tx + tw) + offW / 2
    let cy = float(inner.y) + inner.h / 2
    ring(cx, cy, sh / 2, max(1.2, inner.h / 12), if enabled: th.shadow else: th.gray)
  # the thumb: a raised 3.1 button with three grip lines
  let t = rect(tx, inner.y, tw, inner.h)
  fill(t, if tint.a != 0 and enabled: tint else: th.face)
  if tx > inner.x: vline(t.x, t.y, t.h, th.frame)
  if tx + tw < inner.x + inner.w: vline(t.x + t.w - 1, t.y, t.h, th.frame)
  let b = rect(t.x + (if tx > inner.x: 1 else: 0), t.y,
               t.w - (if tx > inner.x: 1 else: 0) - (if tx + tw < inner.x + inner.w: 1 else: 0), t.h)
  let o = if down: 1 else: 0
  if down:
    hline(b.x, b.y, b.w, th.shadow)
    vline(b.x, b.y, b.h, th.shadow)
  else:
    raised(b, if b.h >= dp(20): 2 else: 1)
  let gh = max(3, b.h * 2 div 5)
  let gx = b.x + b.w div 2 - 3 + o
  let gy = b.y + (b.h - gh) div 2 + o
  for k in 0 .. 2:
    vline(gx + k * 3, gy, gh, if enabled: th.shadow else: th.gray)
    vline(gx + k * 3 + 1, gy, gh, th.light)

proc switchAt*(id: Id; track: Rect; v: var bool; hit: var Hit;
               enabled = true): bool =
  ## The behavior of a slide switch at `track` (`hit`: the interaction of
  ## the widget it is part of, which may be bigger): a click or a tap flips
  ## it, the thumb can be slid with the mouse or a finger, Space flips it,
  ## Left / Right turn it off / on. Draws it; true when it changed.
  var st = state(id + 7)
  let inner = inset(track, 1)
  # (the knob's width as the look draws it: it is slid by its middle)
  let tw = if glossLook(): track.h
           elif glassLook(): inner.h else: inner.w div 2
  let lo = inner.x
  let hi = inner.x + inner.w - tw
  var thumbX = -1
  if enabled and canInput():
    # a press on the slot: the switch takes the drag that goes across (up or down the page has it: 0.99.52)
    if ui.pressed and ui.active == id and mouseIn(track):
      st.aux = 1                                   # pressed on the slot
      st.aux2 = ui.mx
      let cur = if v: hi else: lo
      st.scrollX = if ui.mx >= cur and ui.mx < cur + tw: ui.mx - cur else: tw div 2
      st.anchor = 0                                # not slid yet
    if st.aux == 1 and hit.dragsAlong(id) and ui.mouseDown:
      if abs(ui.mx - st.aux2) > dp(3): st.anchor = 1
      if st.anchor == 1: thumbX = clamp(ui.mx - st.scrollX, lo, hi)
    if st.aux == 1 and ui.released:
      if st.anchor == 1:
        let nv = clamp(ui.mx - st.scrollX, lo, hi) + tw div 2 > inner.x + inner.w div 2
        if nv != v:
          v = nv
          result = true
        hit.clicked = false                        # slid: that was not a click
      st.aux = 0
      st.anchor = 0
    elif st.aux == 1 and not ui.mouseDown:
      st.aux = 0
      st.anchor = 0
    if hit.clicked:
      v = not v
      result = true
    if hit.focused and not ui.keyUsed:
      if wayKey() == KeyLeft and v:
        v = false
        result = true
        ui.keyUsed = true
      elif wayKey() == KeyRight and not v:
        v = true
        result = true
        ui.keyUsed = true
  state(id + 7) = st
  drawSwitch(track, v, enabled, hit.down and thumbX < 0, thumbX)
  if thumbX >= 0: wakeIn(16)

proc toggle*(label: string; v: var bool; enabled = true): bool {.discardable.} =
  ## An on/off slide switch with a label; true when flipped. Click, tap or
  ## slide it; Space, Left and Right with the focus; Alt + its letter.
  let id = idOf(v, label)
  let (sw, sh) = switchSize()
  let lw = labelWidth(label)
  let gap = if label.len > 0: dp(if lumenLook(): 12 else: 8) else: 0
  let r = place(sw + gap + lw, if fingers() or lumenLook(): max(CtrlH, sh + 4) else: max(sh + 4, FontH))
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if enabled:
    spaceKey(id, hit)
    if mnemonicHit(label): hit.clicked = true
    if swept(id, r, v, hit): state(id + 7).aux = 0        # (dragged on over others: its knob is let go of)
  let track = rect(r.x, r.y + (r.h - sh) div 2, sw, sh)
  result = switchAt(id, track, v, hit, enabled)
  let ty = r.y + (r.h - FontH) div 2
  if label.len > 0:
    drawLabel(r.x + sw + gap, ty, label, bareInk(Color(), enabled))
    if hit.focused: focusDots(rect(r.x + sw + gap - 2, ty - 1, lw + 4, FontH + 2))
  elif hit.focused:
    focusDots(inset(track, -2))
  if accessOn:
    accessNode(arCheckBox, label, id = id, r = r,
               states = accessStates(enabled) + (if v: {asChecked} else: {}))
  ui.lastId = id
  ui.lastRect = r

var segWidths: seq[int]

proc segmentRoom(options: openArray[string]): int =
  ## (the segments' own widths, in `segWidths`; their sum)
  segWidths.setLen(0)
  for o in options:
    segWidths.add labelWidth(o) + max(dp(if flatLook() and not lumenLook(): 24 else: 20), FontH * 4 div 3)
    # (0.99.47: Harmony's chosen one is bold; larger text, more room round it)
    result += segWidths[^1]
  if lumenLook() and not segmentStyle.styleOn and options.len > 0:
    # (0.99.46: WinUI's segments are as wide as each other: the longest word's)
    var most = 0
    for i in 0 ..< segWidths.len: most = max(most, segWidths[i] + dp(4))
    for i in 0 ..< segWidths.len: segWidths[i] = most
    result = most * segWidths.len

proc segmentedWidth*(options: openArray[string]): int =
  ## (0.99.51) How wide `segmented` and `toggleGroup` are by themselves, with these labels in the look on now:
  ## the room to leave for one beside a title.
  segmentRoom(options)

proc segmentedImpl(options: openArray[string]; bits: var uint64; many: bool; id: Id; w: int;
                   enabled: bool): bool =
  ## (0.99.35) `segmented`'s and `toggleGroup`'s: `bits` the ones pressed in -- one, or `many`
  template widths: untyped = segWidths    # (0.99.15: kept, not made each frame)
  template isOn(i: int): bool = ((bits shr uint64(i)) and 1) == 1
  var cur = 0                              # (`many`: the one the keys are at, kept in the state)
  if many: cur = clamp(state(id).aux, 0, max(0, options.high))
  else:
    for i in 0 ..< options.len:
      if isOn(i): cur = i
  template pick(i: int) =
    if many:
      bits = bits xor (1'u64 shl uint64(i))
      cur = i
      result = true
    elif not isOn(i):
      bits = 1'u64 shl uint64(i)
      cur = i
      result = true
  let total = segmentRoom(options)
  # (0.99.32: in a table group -- `columnFilled` -- of no width given: the row's width)
  let w = if w <= 0 and columnFilled(): layoutWidth() else: w
  # (0.99.46, Glass with a finger: iOS's -- 32 high, its words 14 of 17)
  let small = liquidLook() and fingers() and not segmentStyle.styleOn
  let r = place(if w > 0: w else: total, if small: max(dp(32), FontH + dp(8)) else: CtrlH)
  if w > 0 and total > 0:
    var given = 0
    for i in 0 ..< widths.len:
      widths[i] = if i == widths.high: r.w - given else: widths[i] * r.w div total
      given += widths[i]
  var hit = interact(id, r, enabled = enabled, holdToo = true)
  if accessPress != 0 and enabled:
    # (a screen reader picked one)
    for i in 0 ..< options.len:
      if accessPress == accessSubId(id, i):
        accessPress = 0
        ui.focus = id
        pick(i)
  if hit.focused and enabled and canInput() and many:
    # (several pressed in: the arrows move among them, Space presses one in or lets it out)
    if keyHit(wayKey(KeyLeft)) and cur > 0: dec cur
    elif keyHit(wayKey(KeyRight)) and cur < options.high: inc cur
    elif keyHit(KeyHome): cur = 0
    elif keyHit(KeyEnd): cur = options.high
    elif keyHit(KeySpace) and options.len > 0: pick(cur)
  elif hit.focused and enabled and canInput():
    if keyHit(wayKey(KeyLeft)) and cur > 0: pick(cur - 1)
    elif keyHit(wayKey(KeyRight)) and cur < options.high: pick(cur + 1)
    elif keyHit(KeyHome): pick(0)
    elif keyHit(KeyEnd) and options.len > 0: pick(options.high)
  var x = r.x
  let sty = segmentStyle
  if sty.styleOn:
    # (drawn in the app's style, `segmentStyle`: its face the track, the chosen one in its
    # selected paint)
    styledFace(sty, r)
    for i, o in options:
      let br = rect(x, r.y, widths[i], r.h)
      let down = isOn(i)
      if enabled and hit.clicked and br.contains(point(ui.mx, ui.my)): pick(i)
      let pill = inset(br, max(2, dp(3)))
      if down:
        var ps = sty
        ps.shadow = 0
        ps.border = Color()
        styledFace(ps, pill, chosen = true)
      elif enabled and hovered(pill) and canInput():
        fillPaint(pill, styleRadius(sty, pill), Paint(color: withAlpha(styledInk(sty), 24)))
      let tw = labelWidth(o, sty.text)
      drawLabel(br.x + (br.w - tw) div 2, br.y + (br.h - lineHeight(sty.text)) div 2, o,
                styledInk(sty, down, enabled), sty.text)
      if i == cur and hit.focused: focusDots(pill)
      if mnemonicHit(o) and enabled: pick(i)
      x += widths[i]
  let lumen = lumenLook() and not sty.styleOn
  if lumen:
    # (0.99.46: WinUI's segments: a faint trough, the chosen one a button's face in it with a bar of
    # the accent under its word)
    roundRect(r, lumenRadius(r), lumenColor(liAlt))
    roundFrame(r, lumenRadius(r), 1, lumenColor(liStroke))
    for i, o in options:
      let br = rect(x, r.y, widths[i], r.h)
      if enabled and hit.clicked and br.contains(point(ui.mx, ui.my)): pick(i)
      let on = isOn(i)
      if on:
        lumenButton(br, enabled = enabled)
        lumenUnderline(br)
      elif enabled and hovered(br) and canInput():
        roundRect(inset(br, dp(3)), float(dp(4)), lumenColor(if hit.down: liSubtleDown else: liSubtleHot))
      drawLabel(br.x + (br.w - labelWidth(o)) div 2, br.y + (br.h - FontH) div 2, o, if enabled: th.text else: th.gray)
      if i == cur and hit.focused: focusDots(br)
      if mnemonicHit(o) and enabled: pick(i)
      x += widths[i]
  let glass = glassLook() and not sty.styleOn and not lumen
  let gloss = glossLook() and not sty.styleOn
  let dark = lumaOfColor(th.window) < 128
  let grad = float(min(if glossLook(): dp(8) else: dp(5), r.h div 2))   # (0.99.44: Gloss's rounder)
  if sty.styleOn or lumen: discard
  elif gloss: roundRect(r, grad, if dark: color(0, 0, 0) else: color(128, 128, 128))
  elif glass: glassTrack(r)
  for i in 0 ..< (if sty.styleOn or lumen: 0 else: options.len):
    let o = options[i]
    let br = rect(x, r.y, widths[i] + (if i < options.high: 1 else: 0), r.h)
    let down = isOn(i)
    if enabled and hit.clicked and br.contains(point(ui.mx, ui.my)): pick(i)
    if gloss:
      # (as phones had them then: white to light gray, the chosen one blue, a gray line round
      # them and between them; their labels bold, pressed into their faces)
      pushClip(rect(br.x, r.y, br.w, r.h))
      let face = inset(r, 1)
      if down and enabled:
        # (the chosen one in the scheme's hue, shaded as pressed in: darker along its top)
        glossTwoTone(face, grad - 1, glossTone(0.64, 0.90), glossTone(0.78, 0.86),
                     glossTone(0.86, 0.82), glossTone(0.88, 0.78))
        hline(face.x, face.y, face.w, withAlpha(color(0, 0, 0), 60))
      elif dark: roundRectShaded(face, grad - 1, color(80, 82, 88), color(34, 34, 38))
      else: glossTwoTone(face, grad - 1, color(255, 255, 255), color(244, 244, 246),
                         color(232, 232, 236), color(214, 214, 220))
      popClip()
      if i > 0: vline(br.x, r.y + 1, r.h - 2, if dark: color(0, 0, 0) else: color(128, 128, 128))
      let tw = labelWidth(o, true)
      let tx = br.x + (br.w - tw) div 2
      let ty = br.y + (br.h - FontH) div 2
      if down and enabled:
        drawLabel(tx, ty - 1, o, withAlpha(color(0, 0, 0), 90), true)
        drawLabel(tx, ty, o, color(255, 255, 255), true)
      else:
        if not dark: drawLabel(tx, ty + 1, o, withAlpha(color(255, 255, 255), 200), true)
        drawLabel(tx, ty, o, if not enabled: th.gray elif dark: color(220, 222, 226)
                             else: color(84, 84, 88), true)
      if i == cur and hit.focused: focusDots(inset(br, 3))
      if mnemonicHit(o) and enabled: pick(i)
      x += widths[i]
      continue
    if glass:
      # (Glass: the chosen one a pill of glass on the track, the others their labels, lit under
      # the pointer)
      let pill = rect(br.x + dp(2), br.y + dp(2), br.w - dp(4) - (if i < options.high: 1 else: 0), br.h - dp(4))
      # (Gloss and Glass: the chosen one in the highlight, its label in the highlight's ink)
      let inked = down and enabled and (glossLook() or modernGlass()) and not liquidLook()
      if down:
        if liquidLook(): liquidChosen(pill)   # (0.99.44: Liquid Glass's white capsule)
        elif inked and modernGlass(): glassBlue(pill, float(pill.h) / 2, glow = false)
        elif inked: glassAccent(pill, glassRadius(pill))
        elif flatLook():
          # (Harmony, 0.99.44: the chosen one a card's pill on the track, a soft shadow under it,
          # its words the text's -- as today's flat apps; on a dark scheme a lighter gray, a card's
          # face was lost on its track, 0.99.32)
          let rad = float(pill.h) / 2
          if not dark: roundRect(rect(pill.x, pill.y + 1, pill.w, pill.h), rad, withAlpha(color(0, 0, 0), 22))
          roundRect(pill, rad, if dark: mixColor(th.face, th.text, 0.16) else: th.field)
        else: glassFace(pill, radius = float(pill.h) / 2)
      elif enabled and hovered(pill) and canInput():
        roundRect(pill, glassRadius(pill), withAlpha(th.text, if lumaOfColor(th.window) < 128: 26 else: 14))
      let sst = if small: style(bold = down, size = 14.0 / 17.0) else: style(bold = down)
      let tw = labelWidth(o, sst)
      drawLabel(br.x + (br.w - tw) div 2, br.y + (br.h - lineHeight(sst)) div 2, o,
                if not enabled: th.gray elif inked: accentInk() elif down or liquidLook(): th.text
                elif flatLook(): mixColor(th.text, th.window, 0.4) else: mixColor(th.text, th.window, 0.25), sst)
      if i == cur and hit.focused: focusDots(pill)
      if mnemonicHit(o) and enabled: pick(i)
      x += widths[i]
      continue
    buttonFace(br, down, rounded = i == 0 or i == options.high, bevel = 1)
    if down:
      fill(inset(br, 2), th.light)
    let tw = labelWidth(o, down)
    let o1 = if down: 1 else: 0
    drawLabel(br.x + (br.w - tw) div 2 + o1, br.y + (br.h - FontH) div 2 + o1, o,
              if enabled: th.text else: th.gray, down)
    if mnemonicHit(o) and enabled: pick(i)
    if many and i == cur and hit.focused: focusDots(inset(br, 3))
    x += widths[i]
  if hit.focused and not glass and not many: focusDots(inset(r, 3))
  if accessOn:
    # (a group of options, the one pressed in checked)
    accessBegin(arGroup, "", r, id, accessStates(enabled), takesLabel = true)
    var ax = r.x
    for i, o in options:
      let k = accessNode(if many: arToggleButton else: arRadioButton, o, id = accessSubId(id, i),
                         r = rect(ax, r.y, widths[i], r.h),
                         states = accessStates(enabled) +
                                  (if isOn(i): {(if many: asPressed else: asChecked)} else: {}))
      accessItem(k, i + 1, options.len)
      if i == cur and hit.focused: accessFocus(k)
      ax += widths[i]
    accessEnd()
  if many:
    var st = state(id)
    st.aux = cur
    state(id) = st

proc segmented*(options: openArray[string]; sel: var int; w = 0;
                enabled = true): bool {.discardable.} =
  ## Buttons joined in a row, one of them pressed in: a choice of a few. `w`: its width (0:
  ## its labels', in a `tableGroup` the row's -- 0.99.32). A click or a tap picks one; Left,
  ## Right, Home and End move the choice; Alt + a letter picks that one.
  var bits = if sel in 0 ..< min(64, options.len): 1'u64 shl uint64(sel) else: 0'u64
  result = segmentedImpl(options, bits, false, idOf(sel, "segmented"), w, enabled)
  if result:
    for i in 0 ..< min(64, options.len):
      if ((bits shr uint64(i)) and 1) == 1: sel = i

proc toggleGroup*(options: openArray[string]; on: var openArray[bool]; w = 0;
                  enabled = true): bool {.discardable.} =
  ## (0.99.35) `segmented`'s look, several pressed in at once: bold, italic, underline. `on[i]`
  ## says whether option `i` is (as many as the options); a click or a tap presses one in or lets
  ## it out, Alt + a letter too; with the focus the arrows move among them and Space presses.
  ## True when one changed.
  var bits = 0'u64
  for i in 0 ..< min(64, min(on.len, options.len)):
    if on[i]: bits = bits or (1'u64 shl uint64(i))
  let id = if on.len > 0: idOf(on[0], "toggleGroup") else: idOf("toggleGroup")
  result = segmentedImpl(options, bits, true, id, w, enabled)
  if result:
    for i in 0 ..< min(64, min(on.len, options.len)):
      on[i] = ((bits shr uint64(i)) and 1) == 1


# ---- expander, card ---------------------------------------------------------------------

var lumenExpanders: seq[tuple[cell: Rect; back, headH: int]]

proc lumenExpander(label: string; open: var bool): bool =
  ## (0.99.46: WinUI's expander: a card 48 high, its words at 16, a chevron at its end; open, what
  ## it holds on a second face under it, the two in one line)
  let id = idOf(open, label)
  let headH = max(dp(48), FontH + dp(16))
  let cell = beginCell(0, fill = true)
  let r = rect(cell.x, cell.y, cell.w, headH)
  var hit = interact(id, r, holdToo = true)
  spaceKey(id, hit)
  if hit.clicked or mnemonicHit(label): open = not open
  if hit.focused and canInput():
    if keyHit(wayKey(KeyRight)): open = true
    elif keyHit(wayKey(KeyLeft)): open = false
  let back = reserveFill()
  let rad = lumenRadius(r)
  pushClip(intersect(clipRect(), r))
  let f = rect(r.x, r.y, r.w, r.h + (if open: dp(12) else: 0))
  roundRect(f, rad, lumenColor(liCard))
  roundFrame(f, rad, 1, lumenColor(liCardLine))
  popClip()
  if open: hline(r.x + 1, r.y + r.h - 1, r.w - 2, lumenColor(liCardLine))
  drawLabel(r.x + dp(16), r.y + (r.h - FontH) div 2, label, th.text)
  let b = rect(r.x + r.w - dp(40), r.y + (r.h - dp(32)) div 2, dp(32), dp(32))
  lumenSubtle(b, hit.showsHover, hit.down)
  let (cx, cy, k) = (float(b.x) + float(b.w) / 2, float(b.y) + float(b.h) / 2, dpf(4.4))
  let d = 1 - 2 * lumenTo(uint32(id) + 5, if open: 1.0 else: 0.0)
  thickLine(cx - k, cy - d * k / 2, cx, cy + d * k / 2, max(1.0, dpf(1)), secondaryText())
  thickLine(cx, cy + d * k / 2, cx + k, cy - d * k / 2, max(1.0, dpf(1)), secondaryText())
  if hit.focused: focusDots(r)
  if accessOn:
    accessNode(arButton, label, id = id, r = r,
               states = {asExpandable} + (if open: {asExpanded} else: {}))
  if open:
    lumenExpanders.add (cell, back, headH)
    pushFrame(rect(cell.x + dp(16), cell.y + headH + dp(16), cell.w - dp(32), 0), reserve = dp(16), inPage = true)
  else: endCell(r, r.h)
  open

proc beginExpander*(label: string; open: var bool): bool =
  ## A header that folds the widgets under it away; true when open.
  if lumenLook(): return lumenExpander(label, open)
  let id = idOf(open, label)
  let r = place(0, ItemH + dp(4), fill = true)
  var hit = interact(id, r, holdToo = true)
  spaceKey(id, hit)
  if hit.clicked or mnemonicHit(label): open = not open
  if hit.focused and canInput():
    if keyHit(wayKey(KeyRight)): open = true
    elif keyHit(wayKey(KeyLeft)): open = false
  let newer = glassLook() and not glossLook()
  let ty = r.y + (r.h - FontH) div 2
  if newer:
    # (0.99.46: the newer looks' -- its words at the start, a chevron turning at its end)
    if hit.down or hit.showsHover: roundRect(r, float(min(dp(8), r.h div 2)), withAlpha(th.text, if hit.down: 24 else: 12))
    hline(r.x, r.y + r.h - 1, r.w, th.line)
    let k = dpf(if fingers(): 5.5 else: 4.2)
    let (cx, cy) = (float(r.x + r.w) - dpf(14), float(r.y) + float(r.h) / 2)
    let t = if motionMs() > 0: animatedAt(id + 0x4646, if open: 1.0 else: 0.0, motionMs()) else: (if open: 1.0 else: 0.0)
    # (from pointing on to pointing down: its two arms turned about its middle)
    let ang = t * 1.5707963
    template arm(x, y: float): (float, float) = (cx + x * cos(ang) - y * sin(ang), cy + x * sin(ang) + y * cos(ang))
    let (ax, ay) = arm(-k / 2, -k)
    let (bx, by) = arm(k / 2, 0.0)
    let (dx, dy) = arm(-k / 2, k)
    let w = max(1.4, dpf(1.8))
    let c = if modernGlass(): readsHere(accentColor()) else: hereMuted()
    thickLine(ax, ay, bx, by, w, c)
    thickLine(bx, by, dx, dy, w, c)
    drawLabel(r.x + dp(2), ty, label, hereInk())
    if hit.focused: focusDots(r)
  else:
    if hit.showsHover: fill(r, th.face)
    hline(r.x, r.y + r.h - 1, r.w, th.line)
    let a = dp(5)
    arrow(r.x + a + 2, r.y + r.h div 2, if open: dDown else: dRight, th.text)
    drawLabel(r.x + 2 * a + dp(8), ty, label, hereInk(), true)
  let a = dp(5)
  if hit.focused and not newer:
    focusDots(rect(r.x + 2 * a + dp(6), ty - 1, labelWidth(label, true) + 4, FontH + 2))
  if accessOn:
    accessNode(arButton, label, id = id, r = r,
               states = {asExpandable} + (if open: {asExpanded} else: {}))
  if open:
    beginCol()
    space(dp(2))
  open

proc endExpander*() =
  ## Ends the content of an open `beginExpander`.
  if lumenExpanders.len > 0:
    let h = popFrame()
    let (cell, back, headH) = lumenExpanders.pop()
    let r = rect(cell.x, cell.y, cell.w, headH + h + dp(32))
    let rad = lumenRadius(r)
    # (its face only under its header: the two are both see-through)
    pushClip(intersect(clipRect(), rect(r.x, r.y + headH, r.w, r.h - headH)))
    patchRoundRect(back, r, rad, if lumenDark(): color(255, 255, 255, 8) else: color(246, 246, 246, 128))
    popClip()
    pushClip(intersect(clipRect(), rect(r.x, r.y + headH, r.w, r.h - headH)))
    roundFrame(r, rad, 1, lumenColor(liCardLine))
    popClip()
    endCell(r, r.h)
    return
  endCol()

template expander*(label: string; open: var bool; body: untyped) =
  ## A section that opens and closes (click its header, or Left/Right).
  if beginExpander(label, open):
    body
    endExpander()

var cardStack: seq[tuple[cell: Rect; fillAt: int; minH: int]]
var cardTitles: seq[string]
  ## (0.99.19) each open card's title, by its depth -- its room kept from frame to frame: the title
  ## copied into the stack each frame was an allocation at rest

proc keepCardTitle(title: string) =
  let d = cardStack.len
  if cardTitles.len <= d: cardTitles.add title
  else:
    cardTitles[d].setLen(0)
    cardTitles[d].add title

proc beginCard*(title = "") =
  ## A panel holding widgets, drawn as a Windows 3.1 group box: a frame
  ## with its title set into the top line (`groupLook = glCaption`: a
  ## raised panel with a title strip).
  if groupLook == glCaption:
    beginGroup(title, glCaption)
    keepCardTitle(title)
    cardStack.add (rect(0, 0, 0, 0), -1, 0)
    return
  let cell = beginCell(0, fill = true)
  let minH = rowHeight()
  let titleH = if title.len == 0: 0 elif glassLook(): FontH + dp(5) else: FontH + dp(2)   # (0.99.49: `endCard`'s)
  keepCardTitle(title)
  let slot = reserveFill()
  if glassLook(): promiseFill(slot, cell, if lumenLook(): lumenWords(liCard) else: glassCard())
  cardStack.add (cell, slot, minH)
  pushFrame(rect(cell.x + Pad + 2, cell.y + Pad + 2 + titleH,
                 cell.w - 2 * Pad - 4, 0), reserve = Pad + 2, inPage = true)

proc endCard*() =
  ## Ends a `beginCard`: draws its frame around what was placed in it.
  if cardStack.len > 0 and cardStack[^1].fillAt < 0:
    discard cardStack.pop()
    endGroup()
    return
  let h = popFrame()
  let (cell, fillAt, minH) = cardStack.pop()
  template title: string = cardTitles[cardStack.len]
  let titleH = if title.len == 0: 0 elif glassLook(): FontH + dp(5) else: FontH + dp(2)   # (0.99.49: `endCard`'s)
  let natural = h + 2 * Pad + 4 + titleH
  let r = rect(cell.x, cell.y, cell.w, max(natural, minH))
  if glassLook():
    # (Glass: a rounded card, a hairline round it, its title a bold line at its top; with the
    # glass effect a card of the glass material)
    let rad = if lumenLook(): lumenRadius(r, true) else: float(dp(10))
    if lumenLook():
      patchRoundRect(fillAt, r, rad, lumenWords(liCard))    # (solid: a card of another scheme too, `withTheme`)
      roundFrame(r, rad, 1, lumenColor(liCardLine))
    else:
      # (0.99.46: Glass's a plain card, as iOS's: content is never glass)
      let rad = if modernGlass(): min(float(dp(if fingers(): 26 else: 14)), float(r.h) / 2) else: rad
      patchRoundRect(fillAt, r, rad, glassCard())
      if cardLine(): roundFrame(r, rad, 1, glassHair())
    if title.len > 0:
      pushClip(rect(r.x + 4, r.y, r.w - 8, FontH + dp(12)))
      drawLabel(r.x + Pad + 2, r.y + dp(8), title, mixColor(th.text, th.window, 0.3), true)   # (0.99.49: 4 under its edge before)
      popClip()
    endCell(r, r.h, natural)
    return
  patchFill(fillAt, r, th.window)
  let top = if title.len > 0: FontH div 2 else: 0
  etchedBox(rect(r.x, r.y + top, r.w, r.h - top))
  if title.len > 0:
    let tw = labelWidth(title, true)
    fill(r.x + dp(8), r.y, tw + dp(8), FontH, th.window)
    drawLabel(r.x + dp(12), r.y, title, th.text, true)
  endCell(r, r.h, natural)

type
  Surface* = object
    ## How a panel is drawn (`surface`, `drawSurface`): blurred, shadowed, rounded -- frosted
    ## glass over a picture, a card that floats, a picture in a circle.
    blur*: int           ## what is under it blurred this far, logical pixels (0: not blurred)
    face*: Color         ## its face, over the blur (its alpha: how much of it; 0: none)
    corner*: float       ## its corners rounded so; what is in it is kept inside them (a mask)
    shadow*: int         ## a soft shadow under it, this deep (0: none)
    border*: Color       ## a hairline round it (alpha 0: none)
    pad*: int            ## room inside it round what is in it (-1: the usual `Pad`)

proc frostedSurface*(): Surface =
  ## Frosted glass: what is under it blurred, the window's color over it most of the way,
  ## rounded, a soft shadow and a hairline -- the Glass look's menus' and dialogs' face.
  let dark = (int(ui.theme.window.r) * 77 + int(ui.theme.window.g) * 151 + int(ui.theme.window.b) * 28) shr 8 < 128
  let w = ui.theme.window
  Surface(blur: 16, face: Color(r: w.r, g: w.g, b: w.b, a: if dark: 208 else: 196), corner: float(dp(12)),
          shadow: dp(6), border: glassHair(), pad: -1)

proc drawSurface*(r: Rect; s: Surface) =
  ## A surface's shadow, its blurred face and its border in `r` (what is drawn after it, over it).
  if r.w <= 0 or r.h <= 0: return
  let rad = clamp(s.corner, 0.0, float(min(r.w, r.h)) / 2)
  if s.shadow > 0:
    # (layers a pixel apart, faint each, lower than it: darker near it, fading away)
    let dark = (int(ui.theme.window.r) * 77 + int(ui.theme.window.g) * 151 + int(ui.theme.window.b) * 28) shr 8 < 128
    let n = min(s.shadow, 24)
    let a = max(2, (if dark: 160 else: 60) div n)
    for k in 1 .. n:
      roundRect(rect(r.x - k, r.y - k + (n + 1) div 3, r.w + 2 * k, r.h + 2 * k), rad + float(k),
                Color(r: 0, g: 0, b: 0, a: uint8(a)))
  if s.blur > 0: backdropBlur(r, s.blur, s.face, rad)
  elif s.face.a == 255 and rad < 0.5: fill(r, s.face)
  elif s.face.a > 0: roundRect(r, rad, s.face)
  if s.border.a > 0: roundFrame(r, rad, 1, s.border)

var surfaceStack: seq[tuple[cell: Rect; id: Id; s: Surface; h: int; masked: bool]]

proc beginSurface*(s: Surface; w = 0; h = 0; key = "") =
  ## A panel drawn as `s` says, `w` wide (0: the row's width) and `h` high (0: as high as what
  ## is in it -- known a frame later, as a dialog's); what is put in it until `endSurface` goes
  ## inside it, kept in its rounded corners.
  let cell = beginCell(w, fill = w <= 0)
  let id = idOfLabel("surface", key)   # (the same key twice in a frame: two ids)
  let pad = if s.pad < 0: Pad else: s.pad
  let hh = if h > 0: h else: max(2 * pad + 1, state(id).aux + 2 * pad)
  let r = rect(cell.x, cell.y, cell.w, hh)
  drawSurface(r, s)
  let m = s.corner >= 0.5
  if m: beginMask(r, s.corner)
  surfaceStack.add (cell, id, s, hh, m)
  pushFrame(rect(r.x + pad, r.y + pad, r.w - 2 * pad, if h > 0: h - 2 * pad else: 0), inPage = true)

proc endSurface*() =
  ## Ends a `beginSurface`.
  if surfaceStack.len == 0: return
  let ch = popFrame()
  let (cell, id, s, hh, m) = surfaceStack.pop()
  if m: endMask()
  var st = state(id)
  if st.aux != ch:
    st.aux = ch
    ui.redraw = true
  state(id) = st
  endCell(rect(cell.x, cell.y, cell.w, hh), hh)

template surface*(s: Surface; body: untyped) =
  ## A panel drawn as `s` says, as wide as the row, as high as what is in it -- frosted glass
  ## over a picture (`frostedSurface`), a card with a shadow, a picture in a circle.
  ##
  ## .. code-block:: nim
  ##   surface frostedSurface():
  ##     label "Now playing"
  ##     label song.title
  beginSurface(s)
  body
  endSurface()

template card*(title: string; body: untyped) =
  ## A panel drawn as a 3.1 group box (its title set into the top line);
  ## in an `adaptive` row, cards make a dashboard that reflows from one
  ## column (phone) to several.
  ##
  ## .. code-block:: nim
  ##   adaptive(260):
  ##     card "Sales": label "12,400"
  ##     card "Orders": label "318"
  beginCard(title)
  body
  endCard()

# ---- chips, badges ------------------------------------------------------------------------

type ChipEvent* = object
  ## What happened in a row of `chips` this frame.
  clicked*: int        ## the chip clicked, or -1
  closed*: int         ## the chip whose x was clicked, or -1

proc chips*(items: openArray[string]; selected: openArray[bool] = [];
            closable = false; enabled = true): ChipEvent {.discardable.} =
  ## Rounded tags in a row that wraps: filters, labels, recipients. One
  ## stop for Tab: Left / Right move between them, Space or Enter clicks
  ## one, Delete closes it (`closable`).
  result = ChipEvent(clicked: -1, closed: -1)
  # (as tall as a finger on a touch screen, as the other controls)
  let h = if fingers(): max(FontH + dp(8), dp(32)) else: FontH + dp(8)
  let gid = makeId(fnv("chip-row"))
  var st = state(gid)
  let focused = enabled and ui.focus == gid and canInput()
  if items.len > 0: st.caret = clamp(st.caret, 0, items.high)
  if focused and items.len > 0 and not ui.keyUsed:
    case wayKey()
    of KeyLeft: st.caret = max(0, st.caret - 1); ui.keyUsed = true
    of KeyRight: st.caret = min(items.high, st.caret + 1); ui.keyUsed = true
    of KeyHome: st.caret = 0; ui.keyUsed = true
    of KeyEnd: st.caret = items.high; ui.keyUsed = true
    of KeySpace, KeyEnter:
      result.clicked = st.caret
      ui.keyUsed = true
    of KeyDelete, KeyBackspace:
      if closable:
        result.closed = st.caret
        ui.keyUsed = true
    else: discard
  var area = rect(0, 0, 0, 0)
  if accessOn: accessBegin(arList, "", rect(0, 0, 0, 0), gid, accessStates(enabled), takesLabel = true)
  beginRow([], h)
  for i, s in items:
    let on = i < selected.len and selected[i]
    let tw = if chipStyle.styleOn: textWidth(s, chipStyle.text) else: textWidth(s)
    # (its cross: wider for a finger, as wide as a fingertip with the room round it)
    let xw = if not closable: 0 elif fingers(): textWidth(nfTimes) + dp(14) else: textWidth(nfTimes) + dp(6)
    let r = place(tw + dp(20) + xw, h)
    area = if area.w == 0: r else: union(area, r)
    let id = makeId(fnv(i, fnv(s, static(fnv("chip:")))))   # (idOf of them glued, not glued: 0.99.16)
    let hit = interact(id, r, focusable = false, enabled = enabled, holdToo = true)
    if hit.down and ui.pressed:
      ui.focus = gid
      st.caret = i
    var fg: Color
    if chipStyle.styleOn:
      # (the app's `chipStyle`, 0.99.43)
      styledFace(chipStyle, r, hit.down, enabled and hit.showsHover, chosen = on)
      fg = styledInk(chipStyle, chosen = on, enabled = enabled)
    elif glossLook():
      # (iOS 6's tokens: pale blue lit along its top, black words; on: deep blue, white words)
      var stops = if on: [glossTint(color(78, 143, 255)), glossTint(color(64, 117, 255)), glossTint(color(50, 92, 255))]
                  # (0.99.48: on a dark window deep steel with white words, not the day's pale blue)
                  elif lumaOfColor(th.window) < 128: [glossTint(color(74, 88, 112)), glossTint(color(62, 75, 98)), glossTint(color(52, 64, 86))]
                  else: [glossTint(color(221, 231, 248)), glossTint(color(205, 219, 245)), glossTint(color(189, 207, 241))]
      # (0.99.47: deep enough for its white words in an accent of the app's own: 2.9 to 1 on amber)
      if on:
        while contrastOf(stops[0], color(255, 255, 255)) < 3.3:
          for c in stops.mitems: c = mixColor(c, color(0, 0, 0), 0.06)
      if hit.down or hit.showsHover:
        for c in stops.mitems: c = mixColor(c, color(0, 0, 0), if hit.down: 0.14 else: 0.05)
      let rad = float(h) / 2
      roundRect(r, rad, mixColor(stops[2], color(0, 0, 0), 0.22))
      glossStops(inset(r, 1), rad - 1, stops)
      glossTopShade(inset(r, 1), rad - 1, [if on or lumaOfColor(th.window) < 128: 51 else: 102], color(255, 255, 255))
      fg = if not enabled: th.gray elif on or lumaOfColor(th.window) < 128: color(255, 255, 255) else: color(0, 0, 0)
    elif glassLook():
      # (Glass, Harmony, 0.93: chosen, a tint of the accent, a line of it round it, its words in
      # it -- dark enough to read; not, a hairline round the window's color; one that can't be
      # chosen, a faint face and no line. Chosen and let go over a short movement.)
      let a = accentColor()
      let dark = lumaOfColor(th.window) < 128
      let t = if motionMs() > 0: animatedAt(id + 0x5145, if on: 1.0 else: 0.0, motionFor(mkState))
              elif on: 1.0 else: 0.0
      let rad = float(h) / 2
      let lw = float(max(1, dp(1)))
      if not enabled:
        roundRect(r, rad, mixColor(th.window, th.text, if dark: 0.1 else: 0.06))
        fg = mixColor(th.window, th.text, 0.45)
      elif liquidLook():
        # (0.99.44, Liquid Glass: a capsule of glass; chosen, of the accent's glass, its words in
        # the accent's ink)
        liquidFace(r, rad, hit.down, hit.showsHover, tint = if on: a else: Color(), lift = not on)
        fg = if on: accentInk() else: th.text
      else:
        let tint = mixColor(th.window, a, if dark: 0.24 else: 0.12)
        let rest = if hit.down: mixColor(th.window, th.text, 0.1)
                   elif hit.showsHover: mixColor(th.window, th.text, 0.04)
                   else: th.window
        let bg = mixColor(rest, tint, t)
        roundRect(r, rad, bg)
        roundFrame(r, rad, lw, mixColor(mixColor(th.window, th.text, if dark: 0.3 else: 0.2), a, t))
        fg = mixColor(th.text, readableAccent(bg), t)
    else:
      let bg = if on: th.select elif hit.showsHover: th.face else: th.window
      roundRect(r, h / 2, if on: th.select elif lumaOfColor(th.window) < 128: th.edge else: th.shadow)
      roundRect(inset(r, 1), (h - 2) / 2, bg)
      fg = if on: th.selectText elif enabled: th.text else: th.gray
    if chipStyle.styleOn: text(r.x + dp(10), r.y + (h - lineHeight(chipStyle.text)) div 2, s, fg, chipStyle.text)
    else: text(r.x + dp(10), r.y + (h - FontH) div 2, s, fg)
    if ui.focus == gid and i == st.caret and not ui.touch:
      if glassLook() and not glossLook(): focusDots(r)
      else: focusDots(rect(r.x + dp(7), r.y + (h - FontH) div 2 - 1, tw + 6, FontH + 2))
    if accessOn:
      let k = accessNode(if i < selected.len: arToggleButton else: arButton, s, id = id, r = r,
                         states = accessStates(enabled) + (if on: {asPressed, asChecked} else: {}))
      accessItem(k, i + 1, items.len)
      if ui.focus == gid and i == st.caret: accessFocus(k)
    if closable:
      let xr = rect(r.x + r.w - xw - dp(6), r.y, xw + dp(6), h)
      text(xr.x, r.y + (h - FontH) div 2, nfTimes,
           if not enabled: fg
           elif on: fg                                      # (0.99.46: gray on the accent was not read)
           elif glossLook(): mixColor(fg, color(128, 128, 128), 0.35)
           elif mouseIn(xr) and canInput() and canHover(): fg else: mixColor(fg, th.window, 0.3))
      if accessOn:
        if accessPress != 0 and accessPress == accessSubId(id, 1) and enabled:
          accessPress = 0
          result.closed = i
        accessNode(arButton, "Remove " & s, id = accessSubId(id, 1), r = xr,
                   states = accessStates(enabled))
      if hit.clicked and xr.contains(point(ui.mx, ui.my)) and accessPressed != id:
        result.closed = i
        continue
    if hit.clicked: result.clicked = i
  endRow()
  if accessOn: accessEnd(area)
  state(gid) = st
  if enabled and items.len > 0: discard tabStop(gid, area)

proc badge*(s: string; bg = Color(); fg = Color()) =
  ## A small rounded count or status label ("3", "NEW"): red, the scheme's own red (`Theme.bad`) where it names one, its
  ## words white or black, whichever reads -- or in the colours given.
  let bg = if bg.a != 0: bg else: schemeOr(th.bad, color(200, 0, 0))
  let fg = if fg.a != 0: fg else: badgeInk(bg)
  let st = style(bold = true, size = 0.85)
  let tw = textWidth(s, st)
  let h = lineHeight(st) + dp(2)
  var r = place(max(h, tw + dp(10)), h)
  r.w = min(r.w, max(h, tw + dp(10)))      # (0.99.47: in a form's field, a wide cell: its own width)
  ui.lastId = 0
  ui.lastRect = r
  if glossLook():
    # (Gloss: the red count of its time -- a white ring round it, shining, a shadow under it)
    let big = rect(r.x - 1, r.y - 1, r.w + 2, r.h + 2)
    roundRect(rect(big.x, big.y + 1, big.w, big.h), big.h / 2, withAlpha(color(0, 0, 0), 70))
    roundRect(big, big.h / 2, color(255, 255, 255))
    tintedFace(inset(big, max(1, dp(2))), bg, radius = float(big.h) / 2)
  else: roundRect(r, h / 2, bg)
  text(r.x + (r.w - tw) div 2, r.y + (h - lineHeight(st)) div 2, s, fg, st)

var badgeTexts: Table[int, string]       # (a count's words, kept: "7", "99+")

proc badge*(count: int; max = 99; bg = Color(); fg = Color()) =
  ## (0.99.35) A count as a badge -- past `max`, "99+" --; none at all for 0.
  if count <= 0: return
  let k = if count > max: -max else: count
  if k notin badgeTexts: badgeTexts[k] = (if count > max: $max & "+" else: $count)
  badge(badgeTexts[k], bg, fg)

proc badgeDot*(r = Rect(); color = Color(); size = 0) =
  ## (0.99.35) A dot at the top right of `r` -- the control placed last when none is given --,
  ## something new there; a ring of the window's colour round it. Takes no room.
  let at = if r.w > 0: r else: ui.lastRect
  let d = if size > 0: size else: dp(9)
  let cx = float(at.x + at.w) - float(d) / 2
  let cy = float(at.y) + float(d) / 2
  disc(cx, cy, float(d) / 2 + float(max(1, dp(2))) / 2 + 0.5, th.window)
  disc(cx, cy, float(d) / 2, if color.a != 0: color else: badgeColor())

proc copyButton*(text: string; tip = "Copy"; key = ""): bool {.discardable.} =
  ## (0.99.35) A small button that puts `text` on the clipboard: its icon a check for two seconds
  ## after, its tip "Copied". `key`: told apart from another copying the same text. True when
  ## clicked.
  let id = makeId(fnv(if key.len > 0: key else: text, static(fnv("copyButton:"))))
  let r = place(CtrlH, CtrlH)
  var hit = interact(id, r, holdToo = true)
  spaceKey(id, hit)
  if hit.focused: ui.takesEnter = true
  if hit.focused and keyHit(KeyEnter): hit.clicked = true
  var st = state(id)
  if hit.clicked:
    putClipboardText(text)
    st.aux = max(1, ui.now)
    state(id) = st
    result = true
  let done = st.aux != 0 and ui.now - st.aux < 2000
  if done: wakeIn(2000 - (ui.now - st.aux))
  if glassLook():
    if hit.down: roundRect(r, fieldRadius(r), withAlpha(th.text, 40))
    elif hit.showsHover: roundRect(r, fieldRadius(r), hoverColor())
  else: buttonFace(r, hit.down, bevel = 1, hot = hit.showsHover)
  let k = max(12, r.h - dp(10))
  let o = if hit.down and not glassLook(): 1 else: 0
  image(r.x + (r.w - k) div 2 + o, r.y + (r.h - k) div 2 + o,
        glyphIcon(if done: nfCheck else: nfCopy,
                  if done: readsOn(goodColor(), th.face) else: th.text, k))
  if hit.focused: focusDots(inset(r, 3))
  if accessOn: accessNode(arButton, (if done: "Copied" else: tip), id = id, r = r)
  tooltip(if done: "Copied" else: tip)

var keyCapsSplit: Table[string, seq[string]]   # ("Ctrl+Shift+P" in its keys, kept)

proc capsOf(keys: string): seq[string] =
  ## ("Ctrl+Shift+P": Ctrl, Shift, P; "Ctrl++": Ctrl, + -- a plus after a plus is a key)
  var cur = ""
  var i = 0
  while i < keys.len:
    if keys[i] == '+' and cur.len > 0:
      result.add cur
      cur.setLen(0)
    else: cur.add keys[i]
    inc i
  if cur.len > 0: result.add cur

proc keyCaps*(keys: string; size = 0.9) =
  ## (0.99.35) A shortcut as keys to press -- "Ctrl+Shift+P" three caps side by side --, as a
  ## menu or a help page shows it.
  if keys notin keyCapsSplit: keyCapsSplit[keys] = capsOf(keys)
  let st = style(size = size)
  let h = lineHeight(st) + dp(7)
  let gap = dp(4)
  var w = 0
  for k in keyCapsSplit[keys]: w += max(h, textWidth(k, st) + dp(10)) + gap
  let r = place(max(0, w - gap), h)
  ui.lastId = 0
  ui.lastRect = r
  var x = r.x
  let rad = float(dp(4))
  let face = if themeIsDark(th): mixColor(th.window, th.text, 0.14) else: mixColor(th.field, th.window, 0.4)
  for k in keyCapsSplit[keys]:
    let cw = max(h, textWidth(k, st) + dp(10))
    let cr = rect(x, r.y, cw, h)
    roundRect(cr, rad, mixColor(face, th.text, 0.28))             # (its edge, lower at the bottom)
    roundRect(rect(cr.x + 1, cr.y + 1, cr.w - 2, cr.h - 1 - max(1, dp(2))), rad - 1, face)
    text(cr.x + (cr.w - textWidth(k, st)) div 2, cr.y + (cr.h - max(1, dp(2)) - lineHeight(st)) div 2 + 1,
         k, th.text, st)
    x += cw + gap
  if accessOn: accessNode(arLabel, keys, r = r)

# ---- a description list -------------------------------------------------------------------

type DescLaid = object
  ## (a description list laid out: each item's row, column, span, its value's lines; rows' heights)
  at: seq[tuple[row, col, span: int]]
  lines, labels: seq[seq[string]]
  rowH, rowY: seq[int]

var descLaid: Table[Hash, DescLaid]

proc descriptionList*(items: openArray[(string, string)]; columns = 2; bordered = false;
                      spans: openArray[int] = []; w = 0) =
  ## (0.99.35) Labels and their values in `columns` columns (1 to 10), a row at a time: an item
  ## takes `spans[i]` columns (1 when not given), the last of a row the rest of it. Plain: each
  ## label small and gray over its value; `bordered`: a table, each label in a shaded cell beside
  ## its value. Values wrap.
  let width = if w > 0: w else: available()
  let n = clamp(columns, 1, 10)
  let pad = dp(8)
  let colW = max(dp(40), width div n)
  let labelW = if bordered: max(dp(60), colW * 2 div 5) else: 0
  # (laid out once for these items at this width, kept: nothing made a frame)
  var key = hash(width) !& hash(n) !& hash(bordered) !& hash(FontH) !& hash(fontsSerial())
  for (l, v) in items: key = key !& hash(l) !& hash(v)
  for sp in spans: key = key !& hash(sp)
  key = !$key
  if key notin descLaid:
    if descLaid.len > 64: descLaid.clear()
    var e: DescLaid
    var row, col = 0
    for i in 0 ..< items.len:
      let sp = clamp(if i < spans.len: spans[i] else: 1, 1, n)
      if col > 0 and col + sp > n:
        e.at[^1].span = n - e.at[^1].col        # (the row's last: the rest of it)
        inc row
        col = 0
      e.at.add (row, col, sp)
      col += sp
    if e.at.len > 0: e.at[^1].span = n - e.at[^1].col
    e.rowH = newSeq[int](if e.at.len > 0: e.at[^1].row + 1 else: 0)
    for i in 0 ..< items.len:
      let cellW = e.at[i].span * colW
      let vw = max(dp(30), cellW - labelW - 2 * pad)
      e.lines.add wrapLines(items[i][1], vw)
      e.labels.add (if bordered: wrapLines(items[i][0], max(dp(20), labelW - 2 * pad)) else: @[items[i][0]])
      let lh = if bordered: max(1, max(e.lines[i].len, e.labels[i].len)) * FontH
               else: FontH + max(1, e.lines[i].len) * FontH
      e.rowH[e.at[i].row] = max(e.rowH[e.at[i].row], lh + 2 * pad)
    var y = 0
    for rh in e.rowH:
      e.rowY.add y
      y += rh
    descLaid[key] = e
  let e = addr descLaid[key]
  var h = 0
  for rh in e.rowH: h += rh
  let r = place(n * colW, h + (if bordered: 1 else: 0))
  ui.lastId = 0
  ui.lastRect = r
  let small = style(size = 0.85)
  let lineC = if glassLook(): glassHair() else: th.edge
  let shade = mixColor(th.field, th.text, if themeIsDark(th): 0.10 else: 0.05)
  if bordered:
    fill(r, th.field)
  for i in 0 ..< items.len:
    let a = e.at[i]
    let cell = rect(r.x + a.col * colW, r.y + e.rowY[a.row], a.span * colW, e.rowH[a.row])
    if bordered:
      let lr = rect(cell.x, cell.y, labelW, cell.h)
      fill(lr, shade)
      var ly = lr.y + pad
      for line in e.labels[i]:
        text(lr.x + pad, ly, line, secondaryText())
        ly += FontH
      vline(lr.x + lr.w, cell.y, cell.h, lineC)
      var vy = cell.y + pad
      for line in e.lines[i]:
        text(lr.x + lr.w + pad, vy, line, th.fieldText)
        vy += FontH
      box(rect(cell.x, cell.y, cell.w + 1, cell.h + 1), lineC)
    else:
      text(cell.x + pad, cell.y + pad, items[i][0], secondaryText(), small)
      var vy = cell.y + pad + FontH
      for line in e.lines[i]:
        text(cell.x + pad, vy, line, th.text)
        vy += FontH
  if accessOn:
    accessBegin(arList, "", r, 0, {})
    for i in 0 ..< items.len:
      accessNode(arListItem, items[i][0] & ": " & items[i][1])
    accessEnd()

proc rating*(v: var int; stars = 5; enabled = true): bool {.discardable.} =
  ## Stars to click or tap, 0..`stars`; clicking the current one clears it.
  ## With the focus: Left / Right one star less / more, Home none, End all.
  let st = style(size = 1.3)
  let sw = textWidth(nfStar, st) + dp(2)
  # (a finger's height: the stars in its middle)
  let r = place(sw * stars, max(lineHeight(st), if fingers(): dp(30) else: 0))
  let sy = r.y + (r.h - lineHeight(st)) div 2
  let id = idOf(v, "rating")
  var hit = interact(id, r, enabled = enabled)
  if accessOn and enabled and accessValueFor(id):
    let nv = clamp(int(round(accessSet.num)), 0, stars)
    if nv != v:
      v = nv
      result = true
  if accessPressed == id: hit.clicked = false   # (pressed by a screen reader: no star under it)
  let at = if hit.hover and enabled: clamp((ui.mx - r.x) div sw + 1, 1, stars) else: 0
  let over = if canHover(): at else: 0           # (the stars under the mouse light up)
  if hit.clicked and at > 0:
    v = if v == at: 0 else: at
    result = true
  if hit.focused and enabled:
    if keyHit(wayKey(KeyRight)) and v < stars: inc v; result = true
    elif keyHit(wayKey(KeyLeft)) and v > 0: dec v; result = true
    elif keyHit(KeyHome) and v != 0: v = 0; result = true
    elif keyHit(KeyEnd) and v != stars: v = stars; result = true
  let gold = color(230, 170, 0)
  for i in 0 ..< stars:
    let lit = if over > 0: i < over else: i < v
    text(r.x + i * sw, sy, if lit: nfStar else: nfStarO,
         if not enabled: th.gray elif lit: readsHere(gold, 2.2) else: mixColor(hereInk(), hereFace(), 0.25), st)
  if hit.focused: focusDots(r)
  if accessOn:
    accessNameOr(tr("Rating"))
    let k = accessNode(arSlider, value = $v & " / " & $stars, id = id, r = r,
                       states = accessStates(enabled))
    accessRange(k, 0, float(stars), float(v))

# ---- spinner, toasts ---------------------------------------------------------------------

proc spinnerAt(r: Rect; color: Color; arg: float; now: int) {.nimcall.} =
  ## (the busy dots at `now`: what `drawSpinner` draws, the time given -- `timedPart` draws it
  ## again by itself)
  let d = r.w
  let cx = r.x + d div 2
  let cy = r.y + d div 2
  if retroIcons and not glassLook():
    let g = if (now div 600) mod 2 == 0: pxHourglass else: pxHourglass2
    pixelIconAt(r, g)
    return
  if flatLook():
    # (Harmony, 0.99.32: an arc of the accent going round, growing and shrinking as it goes)
    let c = if color.a == 0: accentColor() else: color
    let w = max(2.0, float(d) / 9)
    let rad = float(d) / 2 - 0.5
    let t = float(now mod 1333) / 1333
    let sweep = PI * (0.25 + 1.25 * (0.5 - 0.5 * cos(2 * PI * t)))
    let a0 = 2 * PI * float(now mod 1700) / 1700 - PI / 2
    ring(float(cx), float(cy), rad, w, withAlpha(c, 40))
    arc(float(cx), float(cy), rad, a0, a0 + sweep, w, c)
    return
  if glossLook() or glassLook():
    # (Gloss, Glass: twelve spokes, the light going round them)
    let c = if color.a == 0: (if lumaOfColor(th.window) < 128: color(235, 235, 235) else: color(90, 90, 96))
            else: color
    let step = (now div 83) mod 12
    let r0 = float(d) / 4.2
    let r1 = float(d) / 2 - 0.5
    for i in 0 ..< 12:
      let a = 2 * PI * float(i) / 12 - PI / 2
      let k = 1.0 - float((step - i + 12) mod 12) / 12
      thickLine(float(cx) + r0 * cos(a), float(cy) + r0 * sin(a), float(cx) + r1 * cos(a),
                float(cy) + r1 * sin(a), max(1.5, float(d) / 9), withAlpha(c, int(50 + 205 * k)))
    return
  let c = if color.a == 0: th.select else: color
  let n = 10
  let step = (now div 90) mod n
  let rad = d / 2 - d / 8
  for i in 0 ..< n:
    let a = 2 * PI * float(i) / float(n) - PI / 2
    let k = 1.0 - ((step - i + n) mod n) / n
    disc(float(cx) + rad * cos(a), float(cy) + rad * sin(a), d / 10 + d / 30 * k,
         mixColor(th.window, c, k))

proc drawSpinner*(cx, cy, d: int; color = Color()) =
  ## The busy dots of `spinner`, `d` pixels across, centered at `cx`, `cy`
  ## (for drawing them inside your own widgets). With `retroIcons` it is
  ## the hourglass of the early 1990s, its sand running. (0.99.36) Drawn again by the kit itself
  ## while nothing else moves (`timedPart`): a page at rest with a spinner runs none of its code.
  let r = rect(cx - d div 2, cy - d div 2, d, d)
  let every = if retroIcons and not glassLook(): 600 - ui.now mod 600
              elif flatLook(): 16
              elif glossLook() or glassLook(): 83 - ui.now mod 83
              else: 90 - ui.now mod 90
  # (frames only while it can be seen: scrolled away or under another page, it costs nothing, 0.97)
  if not onScreen(r):
    spinnerAt(r, color, 0, ui.now)
  elif timedPart(r, (if flatLook(): 16 elif retroIcons and not glassLook(): 600
                     elif glossLook() or glassLook(): 83 else: 90), spinnerAt, ui.now, color):
    wakeInShown(r, max(every, 250), "a spinner")   # (the app's own frame four times a second, named)
  else:
    wakeInShown(r, every, "a spinner")

proc spinner*(size = 0; color = Color()) =
  ## A busy indicator: dots going round (animates by itself) -- Glass and Gloss: spokes, the
  ## light going round them; Harmony (0.99.32): an arc of the accent going round. A screen
  ## reader reads it as "Busy". (0.99.36) It turns by the time alone (`timedPart`): between the
  ## app's frames the kit draws only it again, and the app's code runs four times a second while
  ## it turns.
  let d = if size > 0: size else: FontH + dp(4)
  let r = place(d, d)
  ui.lastId = 0
  ui.lastRect = r
  drawSpinner(r.x + d div 2, r.y + d div 2, d, color)
  if accessOn: accessNode(arProgressBar, "Busy", r = r)   # (0.99.32: a screen reader hears it)

var
  toastMsg: string
  toastTitle: string
  toastUntil: int
  toastFrom: int                 # (when it came: Gloss's banner slides down)
  toastIcon: string
  toastRect: Rect

var toastHooked = false
proc toastClick() {.nimcall.}
proc drawToast() {.nimcall.}

proc toast*(msg: string; ms = 3500; glyph = ""; title = "") =
  ## What just happened, said over the window for a moment: an optional
  ## icon, a bold `title`, the message. It goes away by itself (or when
  ## clicked), and a screen reader says it. Drawn as the look's: Windows 95's
  ## balloon in Classic -- pale yellow, a tail pointing at the corner --, a
  ## phone's banner from the top in Glass and Gloss, and (0.99.62) a card that
  ## rises at the foot of the window in the newer looks: in the middle on a
  ## touch screen, at the corner on a computer, over a `bottomNav`.
  if not toastHooked:                # (0.99.47: with the first one: a program with none has no code for it)
    toastHooked = true
    beginFrameHooks.add toastClick
    endFrameHooks.add drawToast
  toastMsg = tr(msg)
  toastTitle = tr(title)
  toastIcon = glyph
  toastUntil = ui.now + ms
  toastFrom = ui.now
  if accessOn: accessAnnounce(if toastTitle.len > 0: toastTitle & ": " & toastMsg else: toastMsg)     # (0.99.62)
  ui.redraw = true

proc hideToast*() =
  ## Closes the balloon (`toast`) now.
  toastMsg = ""
  ui.redraw = true
proc dismissToast*() {.deprecated: "write `hideToast` (gone in 1.0)".} = hideToast()
  ## `hideToast`'s name before 0.99.55.

proc toastShown*(): bool = toastMsg.len > 0
  ## A balloon (`toast`) is on screen.

proc toastArea*(): Rect = toastRect
  ## Where the balloon was drawn last (empty before the first one).

var toastPress = -1   # (where a finger went down on a phone's banner: -1 none)

proc toastClick() {.nimcall.} =
  # a click on the balloon closes it (and reaches nothing under it); on a phone a finger that
  # pushes the banner up sends it away too, as a phone's banners go (0.87)
  if toastMsg.len == 0: return
  if ui.pressed and not ui.pressUsed and toastRect.contains(point(ui.mx, ui.my)):
    ui.pressUsed = true
    if fingers() and (glossLook() or modernGlass()): toastPress = ui.my
    else: hideToast()
  elif toastPress >= 0:
    if ui.mouseDown and toastPress - ui.my > dp(16):
      toastPress = -1
      hideToast()
    elif not ui.mouseDown:
      toastPress = -1
      hideToast()             # (a tap on it: gone, as before)

proc drawToastCard() =
  ## (0.99.62: the newer looks' -- a card at the foot of the window: Windows 95's balloon had stayed in them)
  let pad = dp(if lumenLook(): 14 else: 12)
  let ic = style(size = 1.15)
  let gw = if toastIcon.len > 0: textWidth(toastIcon, ic) + dp(10) else: 0
  let xw = if fingers(): 0 else: dp(24)             # (its x; a finger taps the card itself)
  let maxText = max(dp(80), min(dp(340), ui.w - ui.safe.left - ui.safe.right - dp(32)) - gw - xw - 2 * pad)
  let lines = wrapLines(toastMsg, maxText)
  var tw = if toastTitle.len > 0: min(maxText, textWidth(toastTitle, true)) else: 0
  for l in lines: tw = max(tw, textWidth(l))
  let w = gw + tw + xw + 2 * pad
  let h = (lines.len + ord(toastTitle.len > 0)) * FontH + 2 * pad
  let age = ui.now - toastFrom
  let left = toastUntil - ui.now
  let ms = motionMs()
  let k = if ms <= 0: 1.0 else: clamp(float(min(age, left)) / float(ms), 0.0, 1.0)
  let margin = dp(if fingers(): 12 else: 16)
  # (half a fold's width on a foldable held open as a book: not across it)
  let half = foldHalves().a
  let room = if half.w < ui.w: half.w else: ui.w - ui.safe.right
  let x = if fingers(): ui.safe.left + (room - ui.safe.left - w) div 2 else: room - w - margin
  let y = ui.bottom - ui.floatInset - h - margin + int(float(dp(14)) * pow(1 - k, 3))
  let r = rect(max(dp(4), x), max(dp(4), y), w, h)
  toastRect = r
  let rad = float(min(dp(if lumenLook(): 8 else: 14), h div 2))
  if menuStyle.styleOn: styledFace(menuStyle, r)
  else:
    if lumenLook(): lumenShadow(r, rad) else: elevation(r, rad, elFloat)
    let face = if themeIsDark(ui.theme): mixColor(th.field, th.text, 0.06) else: th.field
    if not frostedFace(r, face, rad): roundRect(r, rad, face)
    roundFrame(r, rad, 1, if lumenLook(): lumenColor(liFlyoutLine) else: glassHair())
  if toastIcon.len > 0:
    text(r.x + pad, r.y + (h - lineHeight(ic)) div 2, toastIcon, readsOn(accentColor(), th.field), ic)
  var ty = r.y + pad
  if toastTitle.len > 0:
    text(r.x + pad + gw, ty, ellipsizeKept(toastTitle, maxText, style(bold = true))[], th.text, true)
    ty += FontH
  for l in lines:
    text(r.x + pad + gw, ty, l, if toastTitle.len > 0: secondaryText() else: th.text)
    ty += FontH
  if xw > 0:
    let (cx, cy, m) = (float(r.x + r.w - pad - dp(5)), float(r.y) + float(h) / 2, dpf(3.6))
    let t = max(1.0, dpf(1.2))
    thickLine(cx - m, cy - m, cx + m, cy + m, t, secondaryText())
    thickLine(cx + m, cy - m, cx - m, cy + m, t, secondaryText())
  wakeIn(if k < 1: 16 else: max(16, left - ms))

proc drawToast() {.nimcall.} =
  if toastMsg.len == 0: return
  if ui.now >= toastUntil:
    toastMsg = ""
    ui.redraw = true
    return
  pushLayer(LayerTip)
  if (glossLook() or modernGlass()) and fingers():
    # (Gloss on a phone: iOS 6's banner -- black glass across the top, an icon on a tile, the
    # title bold and the message after it, sliding down as it comes and up as it goes; Glass: a
    # card of glass over the top, its corners round, sliding down the same way)
    let glass = modernGlass()
    let h = if glass: max(dp(52), FontH + dp(26)) else: max(dp(40), FontH + dp(16))
    let slide = dp(6) + h + (if glass: dp(8) else: 0)
    let age = ui.now - toastFrom
    let left = toastUntil - ui.now
    let k = clamp(min(float(age), float(left)) / 250.0, 0, 1)
    let y = ui.safe.top - int(float(slide) * (1 - (1 - pow(1 - k, 3)))) + (if glass: dp(8) else: 0)
    # (0.99.56: a foldable held as a book: over its first page, not across the fold)
    let half = foldHalves().a
    let sideR = if half.w < ui.w: 0 else: ui.safe.right
    let r = if glass: rect(ui.safe.left + dp(8), y, half.w - ui.safe.left - sideR - dp(16), h)
            else: rect(0, y, half.w, h)
    toastRect = r
    let rad = float(dp(22))
    if glass:
      # (a pane of the glass material, as the sheets and alerts are: 0.87)
      glassMaterial(r, rad, show = gsFrosted, lift = 6)
    else:
      fill(r, color(0, 0, 0))
      roundRectShaded(rect(r.x, r.y, r.w, h div 2), 0, color(58, 58, 60), color(30, 30, 32))
      hline(r.x, r.y + r.h - 1, r.w, color(70, 70, 74))
    let ink = if glass: th.text else: color(255, 255, 255)
    let msgInk = if glass: mixColor(th.text, th.field, 0.25) else: color(220, 220, 224)
    var x = r.x + dp(10) + (if glass: dp(4) else: ui.safe.left)
    let tile = dp(22)
    if toastIcon.len > 0:
      let tr = rect(x, r.y + (h - tile) div 2, tile, tile)
      roundRectShaded(tr, float(dp(5)), mixColor(accentColor(), color(255, 255, 255), 0.25), mixColor(accentColor(), color(0, 0, 0), 0.2))
      let gs = style(size = 0.9)
      text(tr.x + (tile - textWidth(toastIcon, gs)) div 2, tr.y + (tile - lineHeight(gs)) div 2, toastIcon, color(255, 255, 255), gs)
      x += tile + dp(8)
    let endX = r.x + r.w - dp(10) - (if glass: dp(4) else: ui.safe.right)
    let room = endX - x
    let ty = r.y + (h - FontH) div 2
    if toastTitle.len > 0:
      let t = ellipsizeKept(toastTitle, room, style(bold = true))
      text(x, ty, t[], ink, true)
      x += textWidth(t[], true) + dp(6)
    let msg = ellipsizeKept(toastMsg.replace('\n', ' '), max(0, endX - x))
    text(x, ty, msg[], msgInk)
    popLayer()
    wakeIn(if k < 1: 16 else: max(16, left - 250))
    return
  if glassLook():
    drawToastCard()
    popLayer()
    return
  let pad = dp(8)
  let gw = if toastIcon.len > 0: textWidth(toastIcon, style(size = 1.3)) + dp(8) else: 0
  let xw = dp(14)                                   # the close box
  let maxText = min(dp(300), ui.w - dp(40)) - gw - xw - 2 * pad
  let lines = wrapLines(toastMsg, maxText)
  var tw = if toastTitle.len > 0: textWidth(toastTitle, true) else: 0
  for l in lines: tw = max(tw, textWidth(l))
  let w = gw + tw + xw + 2 * pad + dp(4)
  let h = (lines.len + (if toastTitle.len > 0: 1 else: 0)) * FontH + 2 * pad
  let tail = dp(12)
  let x = max(dp(4), ui.w - ui.safe.right - w - dp(10))
  let y = max(dp(4), ui.bottom - h - tail - dp(2))
  let r = rect(x, y, w, h)
  toastRect = rect(r.x, r.y, r.w, r.h + tail)
  let bg = ui.theme.tip
  let fg = ui.theme.tipText
  # the balloon and its tail, pointing down at the corner
  roundRect(r, float(dp(7)), fg)
  roundRect(inset(r, 1), float(dp(6)), bg)
  let tx = r.x + r.w - dp(36)
  polygon([(float(tx), float(r.y + r.h - 1)), (float(tx + dp(16)), float(r.y + r.h - 1)),
           (float(tx + dp(22)), float(r.y + r.h + tail))], fg)
  polygon([(float(tx + 1), float(r.y + r.h - 2)), (float(tx + dp(15)), float(r.y + r.h - 2)),
           (float(tx + dp(20)), float(r.y + r.h + tail - dp(3)))], bg)
  var ty = r.y + pad
  if toastIcon.len > 0:
    let ic = style(size = 1.3)
    text(r.x + pad, ty, toastIcon, readsOn(infoColor(), bg), ic)
  let lx = r.x + pad + gw
  if toastTitle.len > 0:
    text(lx, ty, toastTitle, fg, true)
    ty += FontH
  for l in lines:
    text(lx, ty, l, fg)
    ty += FontH
  # the little close box
  let cb = rect(r.x + r.w - xw - dp(5), r.y + dp(5), xw, xw)
  box(cb, fg)
  let m = dp(4)
  thickLine(float(cb.x + m), float(cb.y + m), float(cb.x + cb.w - m), float(cb.y + cb.h - m), 1.3, fg)
  thickLine(float(cb.x + cb.w - m), float(cb.y + m), float(cb.x + m), float(cb.y + cb.h - m), 1.3, fg)
  popLayer()
  wakeIn(toastUntil - ui.now)

# ---- color and time ---------------------------------------------------------------------------

const basicColors* = [
  color(255, 128, 128), color(255, 255, 128), color(128, 255, 128), color(0, 255, 128),
  color(128, 255, 255), color(0, 128, 255), color(255, 128, 192), color(255, 128, 255),
  color(255, 0, 0), color(255, 255, 0), color(128, 255, 0), color(0, 255, 64),
  color(0, 255, 255), color(0, 128, 192), color(128, 128, 192), color(255, 0, 255),
  color(128, 64, 64), color(255, 128, 64), color(0, 255, 0), color(0, 128, 128),
  color(0, 64, 128), color(128, 128, 255), color(128, 0, 64), color(255, 0, 128),
  color(128, 0, 0), color(255, 128, 0), color(0, 128, 0), color(0, 128, 64),
  color(0, 0, 255), color(0, 0, 160), color(128, 0, 128), color(128, 0, 255),
  color(64, 0, 0), color(128, 64, 0), color(0, 64, 0), color(0, 64, 64),
  color(0, 0, 128), color(0, 0, 64), color(64, 0, 64), color(64, 0, 128),
  color(0, 0, 0), color(128, 128, 0), color(128, 128, 64), color(128, 128, 128),
  color(64, 128, 128), color(192, 192, 192), color(64, 0, 64), color(255, 255, 255)]
  ## The 48 "Basic colors" of the 3.1 color dialog.

proc hexOf*(c: Color): string =
  ## "#RRGGBB" of `c`.
  "#" & toHex(int(c.r), 2) & toHex(int(c.g), 2) & toHex(int(c.b), 2)

proc parseHexColor*(s: string; c: var Color): bool =
  ## "#RRGGBB" or "RRGGBB" (or "#RGB") into `c`.
  var t = s.strip()
  if t.startsWith("#"): t = t[1 .. ^1]
  if t.len == 3: t = t[0] & t[0] & t[1] & t[1] & t[2] & t[2]
  if t.len != 6: return false
  try:
    c = color(uint8(parseHexInt(t[0 .. 1])), uint8(parseHexInt(t[2 .. 3])),
              uint8(parseHexInt(t[4 .. 5])))
    true
  except ValueError: false

proc colorPicker*(c: var Color; enabled = true): bool {.discardable.} =
  ## The 48 basic colors of the 3.1 color dialog to pick from (a click, a
  ## tap, or the arrow keys with the focus), a preview and a "#RRGGBB" box
  ## to type any color in. True when `c` changed.
  let cell = max(dp(18), FontH + 4)
  let cols = 8
  let r = place(cols * cell + 2, 6 * cell + 2)
  let id = idOf(c, "colors")
  let hit = interact(id, r, enabled = enabled)
  if accessPress != 0 and enabled:
    for i, k in basicColors:
      if accessPress == accessSubId(id, i):
        accessPress = 0
        ui.focus = id
        if c != k:
          c = k
          result = true
  if hit.focused and enabled and canInput() and not ui.keyUsed and
     ui.key in {KeyLeft, KeyRight, KeyUp, KeyDown, KeyHome, KeyEnd}:
    var at = max(0, basicColors.find(c))
    case wayKey()
    of KeyLeft: at = max(0, at - 1)
    of KeyRight: at = min(basicColors.high, at + 1)
    of KeyUp: at = if at >= cols: at - cols else: at
    of KeyDown: at = if at + cols <= basicColors.high: at + cols else: at
    of KeyHome: at = 0
    else: at = basicColors.high
    ui.keyUsed = true
    if basicColors[at] != c:
      c = basicColors[at]
      result = true
  sunken(r)
  for i, k in basicColors:
    let cr = rect(r.x + 1 + (i mod cols) * cell, r.y + 1 + (i div cols) * cell,
                  cell, cell)
    fill(inset(cr, 2), k)
    box(inset(cr, 2), th.frame)
    if k == c:
      box(inset(cr, 0), th.text)
      box(inset(cr, 1), th.window)
      if hit.focused: dots(inset(cr, -1), th.text)
    if hit.clicked and cr.contains(point(ui.mx, ui.my)) and c != k:
      c = k
      result = true
  if accessOn:
    accessBegin(arList, "", r, id, accessStates(enabled), takesLabel = true)
    for i, k in basicColors:
      let n = accessNode(arListItem, hexOf(k), id = accessSubId(id, i),
                         r = rect(r.x + 1 + (i mod cols) * cell, r.y + 1 + (i div cols) * cell, cell, cell),
                         states = (if k == c: {asSelected} else: {}))
      accessItem(n, i + 1, basicColors.len)
      if k == c and hit.focused: accessFocus(n)
    accessEnd()
  row:
    let pv = place(cell * 2, EditH)
    fill(pv, c)
    box(pv, th.frame)
    var hex = hexOf(c)
    let st = addr state(id + 3)
    if ui.focus != id + 4: st.buf = hex
    var buf = st.buf
    let er = place(textWidth("#WWWWWW") + dp(12), EditH)
    if accessOn: accessName("#RRGGBB")
    if editAt(id + 4, buf, er, false, false, enabled):
      var nc: Color
      if parseHexColor(buf, nc) and nc != c:
        c = nc
        result = true
    state(id + 3).buf = buf
  ui.lastId = id
  ui.lastRect = r

# ---- the Color dialog, opened out, and color wells ---------------------------------------------

var customColors*: array[16, Color] = [
  color(255, 255, 255), color(255, 255, 255), color(255, 255, 255), color(255, 255, 255),
  color(255, 255, 255), color(255, 255, 255), color(255, 255, 255), color(255, 255, 255),
  color(255, 255, 255), color(255, 255, 255), color(255, 255, 255), color(255, 255, 255),
  color(255, 255, 255), color(255, 255, 255), color(255, 255, 255), color(255, 255, 255)]
  ## The "Custom colors" of the Color dialog (white until defined; keep them
  ## with `storeCustomColors`).

var cdlg: tuple[open: bool; key, title: string; c, was: Color; h, s, l: float; done: bool;
                spectrum: Bitmap; specKey: string; custom: int; alpha: bool; a: int; op: int]
  ## (the one Color dialog: whose well opened it, the color being made; `alpha`: its opacity
  ## shown, `a`, 0..255)

proc checkedFill*(r: Rect; c: Color) =
  ## `c` filling `r` over a checkerboard where it is see-through (a color with its opacity).
  if c.a == 255:
    fill(r, c)
    return
  proc over(b: Color): Color =
    let a = int(c.a)
    color(uint8((int(c.r) * a + int(b.r) * (255 - a)) div 255),
          uint8((int(c.g) * a + int(b.g) * (255 - a)) div 255),
          uint8((int(c.b) * a + int(b.b) * (255 - a)) div 255))
  let s = max(2, dp(4))
  fill(r, over(color(255, 255, 255)))
  let dark = over(color(192, 192, 192))
  pushClip(r)
  var y = r.y
  var k = 0
  while y < r.y + r.h:
    var x = r.x + (if k mod 2 == 1: s else: 0)
    while x < r.x + r.w:
      fill(rect(x, y, s, s), dark)
      x += 2 * s
    y += s
    inc k
  popClip()

var cdlgHooked = false
proc colorDialogBody() {.nimcall.}

proc setDialogColor(c: Color) =
  let hsl = toHsl(c)
  if hsl.s > 0: cdlg.h = hsl.h
  cdlg.s = hsl.s
  cdlg.l = hsl.l
  cdlg.c = c

proc openColorDialog*(key: string; c: Color; title = "Color"; alpha = false) =
  ## Opens the Color dialog for `key` at color `c`; `colorDialogResult(key)`
  ## gives the color chosen (`colorWell` does both). `alpha`: its opacity too, to
  ## Transparent (the color chosen keeps it; else it is opaque).
  if not cdlgHooked:                 # (0.99.47: with the first one)
    cdlgHooked = true
    endFrameHooks.add colorDialogBody
  cdlg.open = true
  cdlg.key = key
  cdlg.title = title
  cdlg.alpha = alpha
  cdlg.a = if alpha: int(c.a) else: 255
  cdlg.was = if alpha: c else: color(c.r, c.g, c.b)
  cdlg.done = false
  setDialogColor(color(c.r, c.g, c.b))

proc colorDialogResult*(key: string; c: var Color): bool =
  ## True once, after OK in the Color dialog opened for `key`: `c` is set.
  if cdlg.done and cdlg.key == key:
    cdlg.done = false
    c = cdlg.c
    if cdlg.alpha: c.a = uint8(clamp(cdlg.a, 0, 255))
    return true

proc colorDialogBody() {.nimcall.} =
  ## (the dialog, drawn at the end of the frame -- over everything)
  if not cdlg.open: return
  var open = true
  dialog(open, cdlg.title, 600):
    let cell = max(dp(18), FontH + 4)
    rowPx([8 * cell + dp(6), -1]):
      col:
        label "&Basic colors:"
        let br = place(8 * cell + 2, 6 * cell + 2)
        sunken(br)
        for i, k in basicColors:
          let cr = rect(br.x + 1 + (i mod 8) * cell, br.y + 1 + (i div 8) * cell, cell, cell)
          fill(inset(cr, 2), k)
          box(inset(cr, 2), th.frame)
          if k == cdlg.c: box(cr, th.text)
          if interact(makeId(fnv(i, static(fnv("cdbasic")))), cr, focusable = false).clicked: setDialogColor(k)
        space(dp(6))
        label "&Custom colors:"
        let cr0 = place(8 * cell + 2, 2 * cell + 2)
        sunken(cr0)
        for i, k in customColors:
          let cr = rect(cr0.x + 1 + (i mod 8) * cell, cr0.y + 1 + (i div 8) * cell, cell, cell)
          fill(inset(cr, 2), k)
          box(inset(cr, 2), th.frame)
          if i == cdlg.custom: dots(inset(cr, 1), th.text)
          if interact(makeId(fnv(i, static(fnv("cdcustom")))), cr, focusable = false).clicked:
            cdlg.custom = i
            setDialogColor(k)
      col:
        # the spectrum: hue across, saturation up (at middle luminosity), and
        # the luminosity strip of the color beside it
        let sw = max(dp(160), available() - dp(28))
        let sh = 6 * cell
        let row0 = place(sw + dp(26), sh)
        let sr = rect(row0.x, row0.y, sw, sh)
        let lr = rect(sr.x + sw + dp(8), sr.y, dp(14), sh)
        let key = $sw & "x" & $sh & "@" & $pxScale
        if cdlg.specKey != key or cdlg.spectrum == nil:
          let bw = sw * pxScale
          let bh = sh * pxScale
          cdlg.spectrum = newBitmap(bw, bh)
          for y in 0 ..< bh:
            for x in 0 ..< bw:
              let c = fromHsl(x / max(1, bw - 1) * 360, 1 - y / max(1, bh - 1), 0.5)
              cdlg.spectrum.px[y * bw + x] = 0xFF000000'u32 or (uint32(c.r) shl 16) or
                                             (uint32(c.g) shl 8) or uint32(c.b)
          cdlg.spectrum.changed()
          cdlg.specKey = key
        drawBitmap(sr, cdlg.spectrum)
        box(inset(sr, -1), th.frame)
        let sid = idOf("cdspectrum")
        let sh2 = interact(sid, sr, focusable = false)
        if (sh2.down or ui.active == sid) and ui.mouseDown:
          ui.dragsActive = true
          cdlg.h = clamp((ui.mx - sr.x) / max(1, sr.w - 1), 0.0, 1.0) * 360
          cdlg.s = clamp(1 - (ui.my - sr.y) / max(1, sr.h - 1), 0.0, 1.0)
          if cdlg.l <= 0.02 or cdlg.l >= 0.98: cdlg.l = 0.5
          cdlg.c = fromHsl(cdlg.h, cdlg.s, cdlg.l)
        let cx = sr.x + int(cdlg.h / 360 * (sr.w - 1).float)
        let cy = sr.y + int((1 - cdlg.s) * (sr.h - 1).float)
        for (dx, dy) in [(-6, 0), (3, 0)]:
          hline(cx + dx, cy, 4, color(0, 0, 0))
        for (dx, dy) in [(0, -6), (0, 3)]:
          vline(cx, cy + dy, 4, color(0, 0, 0))
        for y in 0 ..< lr.h:
          hline(lr.x, lr.y + y, lr.w, fromHsl(cdlg.h, cdlg.s, 1 - y / max(1, lr.h - 1)))
        box(inset(lr, -1), th.frame)
        let lid = idOf("cdlum")
        let lh = interact(lid, rect(lr.x, lr.y, lr.w + dp(10), lr.h), focusable = false)
        if (lh.down or ui.active == lid) and ui.mouseDown:
          ui.dragsActive = true
          cdlg.l = clamp(1 - (ui.my - lr.y) / max(1, lr.h - 1), 0.0, 1.0)
          cdlg.c = fromHsl(cdlg.h, cdlg.s, cdlg.l)
        let ay = lr.y + int((1 - cdlg.l) * (lr.h - 1).float)
        arrow(lr.x + lr.w + dp(6), ay, dLeft, th.text)
        space(dp(6))
        row:
          # Color|Solid: the new color over the one the well had
          let pv = place(dp(64), 2 * EditH)
          let now = if cdlg.alpha: color(cdlg.c.r, cdlg.c.g, cdlg.c.b, uint8(clamp(cdlg.a, 0, 255))) else: cdlg.c
          checkedFill(rect(pv.x, pv.y, pv.w, pv.h div 2), now)
          checkedFill(rect(pv.x, pv.y + pv.h div 2, pv.w, pv.h - pv.h div 2), cdlg.was)
          box(pv, th.frame)
          col:
            # (0.99.42: the numbers kept for the dialog -- `keptCopy` --, not copies made in the
            # frame: their place gave the boxes their ids)
            let h = addr keptCopy(cdlg, int(round(cdlg.h * 239 / 360)), "hue")
            let sat = addr keptCopy(cdlg, int(round(cdlg.s * 240)), "sat")
            let lum = addr keptCopy(cdlg, int(round(cdlg.l * 240)), "lum")
            let r = addr keptCopy(cdlg, int(cdlg.c.r), "red")
            let g = addr keptCopy(cdlg, int(cdlg.c.g), "green")
            let b = addr keptCopy(cdlg, int(cdlg.c.b), "blue")
            row([30, 52, 36, 52]):
              label "&Hue:"
              if intEdit(h[], w = dp(52), lo = 0, hi = 239):
                cdlg.h = h[] / 239 * 360
                cdlg.c = fromHsl(cdlg.h, cdlg.s, cdlg.l)
              label "&Red:"
              if intEdit(r[], w = dp(52), lo = 0, hi = 255): setDialogColor(color(uint8(r[]), cdlg.c.g, cdlg.c.b))
            row([30, 52, 36, 52]):
              label "&Sat:"
              if intEdit(sat[], w = dp(52), lo = 0, hi = 240):
                cdlg.s = sat[] / 240
                cdlg.c = fromHsl(cdlg.h, cdlg.s, cdlg.l)
              label "&Green:"
              if intEdit(g[], w = dp(52), lo = 0, hi = 255): setDialogColor(color(cdlg.c.r, uint8(g[]), cdlg.c.b))
            row([30, 52, 36, 52]):
              label "&Lum:"
              if intEdit(lum[], w = dp(52), lo = 0, hi = 240):
                cdlg.l = lum[] / 240
                cdlg.c = fromHsl(cdlg.h, cdlg.s, cdlg.l)
              label "Bl&ue:"
              if intEdit(b[], w = dp(52), lo = 0, hi = 255): setDialogColor(color(cdlg.c.r, cdlg.c.g, uint8(b[])))
        row:
          label "He&x:"
          var hex = hexOf(cdlg.c)
          let st = addr state(idOf("cdhexbuf"))
          if ui.focus != idOf("cdhex"): st.buf = hex
          var buf = st.buf
          let er = place(textWidth("#WWWWWW") + dp(12), EditH)
          if editAt(idOf("cdhex"), buf, er, false, false, true):
            var nc: Color
            if parseHexColor(buf, nc): setDialogColor(nc)
          state(idOf("cdhexbuf")).buf = buf
          if button("&Add to Custom Colors", w = dp(170)):
            customColors[cdlg.custom] = cdlg.c
            cdlg.custom = (cdlg.custom + 1) mod customColors.len
        if cdlg.alpha:
          # its opacity: 0 % is transparent
          row:
            label "&Opacity:"
            cdlg.op = int(round(cdlg.a / 255 * 100))   # (kept in cdlg: the slider's id is its place)
            if slider(cdlg.op, 0, 100, w = dp(150)): cdlg.a = int(round(cdlg.op / 100 * 255))
            if intEdit(cdlg.op, w = dp(52), lo = 0, hi = 100): cdlg.a = int(round(cdlg.op / 100 * 255))
            label "%"
            if button("&Transparent", w = dp(100)): cdlg.a = 0
            if button("O&paque", w = dp(80)): cdlg.a = 255
    row:
      spring()
      if button("OK", isDefault = true, w = dp(80)):
        cdlg.done = true
        open = false
      if button("Cancel", w = dp(80)): open = false
  if not open: cdlg.open = false

proc colorWell*(c: var Color; key: string; w = 0; title = "Color"; enabled = true;
                alpha = false): bool {.discardable.} =
  ## A swatch of `c` in a sunken frame: a click (Enter, Space) opens the
  ## Color dialog -- the basic and custom colors, the spectrum, Hue / Sat /
  ## Lum, Red / Green / Blue, "#RRGGBB" -- and OK sets `c` (true then).
  ## Use one wherever a color is chosen; `key` tells the wells apart.
  ## `alpha`: its opacity too (Opacity, Transparent, Opaque; the swatch over a
  ## checkerboard): for a color that may be see-through -- a fill, a
  ## gradient's stop, a card behind something.
  ##
  ## .. code-block:: nim
  ##   var fill = color(40, 110, 220, 128)        # half see-through
  ##   colorWell(fill, "fill", alpha = true)
  let r = place(if w > 0: w else: dp(40), EditH)
  # (one id for the well, its keys and its node: a label's second `idOf` in
  # a frame is another id)
  let wid = idOfLabel("colorwell:", key)
  var hit = interact(wid, r, enabled = enabled, holdToo = true)
  if enabled: spaceKey(wid, hit)
  if hit.focused: ui.takesEnter = true     # (as a button: a default button leaves Enter to it)
  if hit.focused and keyHit(KeyEnter): hit.clicked = true
  sunken(r)
  if alpha and enabled: checkedFill(inset(r, 2), c)
  else: fill(inset(r, 2), if enabled: color(c.r, c.g, c.b) else: mixColor(c, th.face, 0.6))
  box(inset(r, 2), th.frame)
  if hit.focused: dots(inset(r, -1), th.text)
  if accessOn:
    accessNameOr(tr(title))
    accessNode(arButton, "", id = wid, r = r, states = accessStates(enabled),
               help = hexOf(c))
  if hit.clicked and enabled: openColorDialog(key, c, title, alpha)
  if colorDialogResult(key, c): result = true

proc storeCustomColors*(s: var Settings) =
  ## The custom colors into the settings (`restoreCustomColors` reads them).
  var parts: seq[string]
  for c in customColors: parts.add hexOf(c)
  s["colors.custom"] = parts.join(",")

proc restoreCustomColors*(s: Settings) =
  ## The custom colors as `storeCustomColors` kept them.
  let parts = s.getOrDefault("colors.custom", "").split(',')
  for i, p in parts:
    if i > customColors.high: break
    var c: Color
    if parseHexColor(p, c): customColors[i] = c

proc timePicker*(h, m: var int; enabled = true): bool {.discardable.} =
  ## Hours (0..23) and minutes as two spin boxes.
  row:
    # (0.99.59: a time is read from its left in a right-to-left interface too: the hours in the farther cell -- first
    # all the same, for Tab and a screen reader)
    let turned = mirrorsNow()
    let one = dp(64) + Gap
    let colon = textWidth(":") + Gap
    if turned:
      keepOneLine()
      space(one + colon)
    accessName(tr("Hours"))
    if spin(h, 0, 23, w = dp(64), enabled = enabled): result = true
    if turned: space(-one - colon)
    label ":"
    if turned: space(-one - colon)
    accessName(tr("Minutes"))
    if spin(m, 0, 59, w = dp(64), enabled = enabled): result = true
    if turned: space(one + colon)

# ---- the line viewer ------------------------------------------------------------------------

type LineViewEvent* = object
  ## What happened in a `lineView` this frame.
  activated*: bool     ## double click or Enter on `sel`
  copied*: bool        ## Ctrl+C copied the selected lines

var lineBuf, lineNumBuf: string   # (lineView's line and its number, written in place: 0.99.27)

proc lineView*(count: int; lineInto: proc (i: int; s: var string); sel: var int;
               height = -1; w = 0; mono = true; numbers = false;
               wrap = false): LineViewEvent {.discardable.} =
  ## A fast read-only view of `count` lines (only the visible ones are asked
  ## for): logs, big text files, hex dumps. A click (or the arrows) selects
  ## a line, Shift or a mouse drag extends, Ctrl+A all, Ctrl+C copies them.
  ## The wheel scrolls (Shift + the wheel sideways), a finger drags. `wrap`
  ## is off: long lines scroll sideways. (0.99.27) `lineInto` writes line `i` into `s` (emptied
  ## for it, its room kept from line to line): nothing made a frame -- `textFileView`'s and
  ## `hexFileView`'s.
  template line(i: int): untyped =
    lineBuf.setLen(0)
    lineInto(i, lineBuf)
    lineBuf
  let st0 = style(mono = mono)
  let lh = lineHeight(st0) + (if fingers(): dp(6) else: 1)
  let r = place(if w > 0: w else: 0, if height < 0: fillH() else: height,
                fill = w <= 0)
  let id = idOf(sel, "lines")
  var st = state(id)
  var hit = interact(id, r)
  let gutter = if numbers: textWidth($max(1, count), st0) + dp(18) else: 0
  let barV = SbW
  let barH = if wrap: 0 else: SbW
  let body = rect(r.x + 1, r.y + 1, r.w - 2 - barV + 1, r.h - 2 - barH + 1)
  let vis = max(1, body.h div lh)
  let maxOff = max(0, count * lh - body.h)      # (scrolled by the pixel)
  var off = clamp(st.scrollY, 0, maxOff)
  let sxId = id + 26                            # (the sideways scroller)
  let maxX = if wrap: 0 else: max(0, st.aux - (body.w - gutter) + dp(16))
  var sx = clamp(st.scrollX, 0, maxX)
  scrollWheel(sxId, sx, maxX, r, dp(40), sideways = true)   # Shift + the wheel
  scrollWheel(id, off, maxOff, r, 3 * lh)
  scrollPanXY(id, off, maxOff, sxId, sx, maxX, r)
  # selection: anchor in st.anchor
  if hit.focused and canInput() and count > 0:
    let shift = ShiftPressed in ui.mods
    let ctrl = CtrlPressed in ui.mods
    var ns = sel
    case wayKey()
    of KeyUp: ns = sel - 1
    of KeyDown: ns = sel + 1
    of KeyPageUp: ns = sel - vis
    of KeyPageDown: ns = sel + vis
    of KeyHome: ns = 0
    of KeyEnd: ns = count - 1
    of KeyEnter:
      result.activated = true
      ui.keyUsed = true
    of KeyA:
      if ctrl:
        st.anchor = 0
        sel = count - 1
        ui.keyUsed = true
    of KeyC:
      if ctrl:
        var t = ""
        for i in min(sel, st.anchor) .. max(sel, st.anchor):
          if i >= 0 and i < count:
            t.add line(i)
            t.add '\n'
        putClipboardText(t)
        result.copied = true
        ui.keyUsed = true
    of KeyLeft:
      if not wrap: scrollBy(sxId, sx, -dp(40), maxX); ui.keyUsed = true
    of KeyRight:
      if not wrap: scrollBy(sxId, sx, dp(40), maxX); ui.keyUsed = true
    else: discard
    if ns != sel and ui.key in {KeyUp, KeyDown, KeyPageUp, KeyPageDown, KeyHome, KeyEnd}:
      ui.keyUsed = true
      sel = clamp(ns, 0, count - 1)
      if not shift: st.anchor = sel
      scrollShow(id, off, sel * lh, (sel + 1) * lh, body.h, maxOff)
  if accessPress != 0:
    # (a screen reader picked a line)
    for i in off div lh ..< min(count, off div lh + vis + 2):
      if accessPress == accessSubId(id, i):
        accessPress = 0
        sel = i
        st.anchor = i
        ui.focus = id
        break
  if hit.focused and tapped(id, hit) and mouseIn(body):
    let i = (ui.my - body.y + off) div lh
    if i < count:
      sel = i
      if ShiftPressed notin ui.mods: st.anchor = i
  elif not finger() and ui.active == id and ui.mouseDown and count > 0:
    # the mouse dragged over lines: they are selected (scrolling at the edges)
    let my = ui.my - body.y
    if my < 0 and off > 0:
      scrollStop(id)
      off = max(0, off - max(2, lh div 3))
      wakeIn(16)
    elif my >= body.h and off < maxOff:
      scrollStop(id)
      off = min(maxOff, off + max(2, lh div 3))
      wakeIn(16)
    sel = clamp((clamp(my, 0, body.h - 1) + off) div lh, 0, count - 1)
  if canInput() and ui.pressed and ui.clicks >= 2 and mouseIn(body):
    result.activated = true
  scrollTick(id, off, maxOff)
  scrollTick(sxId, sx, maxX)
  off = clamp(off, 0, maxOff)
  sx = clamp(sx, 0, maxX)
  let face = if glassLook(): beginView(r, th.field) else: ViewFace()   # (under its scroll bars)
  scrollBarFor(id + 9, id, rect(r.x + r.w - SbW, r.y, SbW, r.h - barH + (if barH > 0: 1 else: 0)),
               true, off, maxOff, max(lh, body.h - lh), lh)
  if barH > 0:
    scrollBarFor(id + 15, sxId, rect(r.x, r.y + r.h - SbW, r.w - SbW + 1, SbW),
                 false, sx, maxX, max(10, body.w div 2), dp(40))
  # draw
  if not glassLook():
    fill(body, th.field)
    fieldFrame(r)
  pushClip(body)
  if gutter > 0:
    fill(rect(body.x, body.y, gutter - dp(4), body.h), th.face)
  let a = min(sel, st.anchor)
  let b = max(sel, st.anchor)
  var widest = 0
  let top = off div lh
  for k in 0 .. vis + 1:
    let i = top + k
    if i >= count: break
    let y = body.y + i * lh - off
    lineBuf.setLen(0)
    lineInto(i, lineBuf)
    template s: untyped = lineBuf
    let selected = i >= a and i <= b and count > 0
    if selected:
      fill(rect(body.x + gutter, y, body.w - gutter, lh),
           if hit.focused: th.select else: th.face)
    if gutter > 0:
      lineNumBuf.setLen(0)
      lineNumBuf.addInt(i + 1)
      template n: untyped = lineNumBuf
      text(body.x + gutter - dp(8) - textWidth(n, st0), y + (lh - FontH) div 2, n,
           th.gray, st0)
    pushClip(rect(body.x + gutter, y, body.w - gutter, lh))
    let tw = textWidth(s, st0)
    widest = max(widest, tw)
    text(body.x + gutter + dp(4) - sx, y + (lh - lineHeight(st0)) div 2, s,
         if selected and hit.focused: th.selectText else: th.fieldText, st0)
    popClip()
  popClip()
  endView(face)
  if hit.focused: dots(inset(r, 1), th.text)
  if accessOn:
    # (a list of the lines in view)
    accessBegin(arList, "", r, id, takesLabel = true)
    for k in 0 .. vis + 1:
      let i = top + k
      if i >= count: break
      let n = accessNode(arListItem, line(i), id = accessSubId(id, i),
                         r = rect(body.x, body.y + i * lh - off, body.w, lh),
                         states = (if i >= a and i <= b: {asSelected} else: {}))
      accessItem(n, i + 1, count)
      if i == sel and hit.focused: accessFocus(n)
    accessEnd()
  if widest > st.aux: st.aux = widest
  if off != st.scrollY or sx != st.scrollX:
    st.scrollY = off
    st.scrollX = sx
    ui.redraw = true
  state(id) = st
  ui.lastId = id
  ui.lastRect = r

# ---- empty and busy states, facts -------------------------------------------------------------

var emptyMemo = initLru[(Hash, int), tuple[msg, detail, lang: string; lines, more: seq[string]]](16)


proc lineView*(count: int; line: proc (i: int): string; sel: var int;
               height = -1; w = 0; mono = true; numbers = false;
               wrap = false): LineViewEvent {.discardable.} =
  ## `lineView` with each line made by `line` (a text of its own each frame for each line shown).
  lineView(count, proc (i: int; s: var string) = s = line(i), sel, height, w, mono, numbers, wrap)

proc emptyState*(glyph, msg: string; h = -1; detail = "") =
  ## A large glyph and a message where a list has nothing ("This folder is
  ## empty", "No results"); `h` -1: the room left. In 3.1's sunken box in Classic; on the page
  ## itself, no box, in the newer looks (0.99.49, Jamra: a white box with square corners in all of them).
  let r = canvas(0, if h < 0: fillH() else: h)
  if not glassLook(): endView(beginView(r, th.field))
  let st = style(size = 3.0)
  let gh = lineHeight(st)
  # (0.99.15: its lines kept while its words and width stay -- four new strings a frame before;
  # 0.99.16: those of several -- a tablet's two columns each with one took each other's)
  let key = (hash(msg) !& hash(detail), r.w)
  var e = emptyMemo.lookup(key)
  if e == nil or e.msg != msg or e.detail != detail or e.lang != uiLanguage():
    e = emptyMemo.slot(key)
    e[] = (msg, detail, uiLanguage(), wrapLines(tr(msg), r.w - dp(16)),
           if detail.len > 0: wrapLines(tr(detail), r.w - dp(16)) else: @[])
  template lines: untyped = e.lines
  template more: untyped = e.more
  let showGlyph = glyph.len > 0 and r.h > gh + FontH * (lines.len + more.len + 1)
  var y = r.y + (r.h - (if showGlyph: gh else: 0) - FontH * (lines.len + more.len)) div 2
  if showGlyph:
    text(r.x + (r.w - textWidth(glyph, st)) div 2, y, glyph,
         (if glassLook(): mixColor(th.window, th.text, 0.32) else: th.face), st)
    y += gh
  for line in lines:
    text(r.x + (r.w - textWidth(line)) div 2, y, line, th.text)
    y += FontH
  for line in more:
    text(r.x + (r.w - textWidth(line)) div 2, y, line, secondaryText())
    y += FontH

proc busyState*(msg: string; h = -1) =
  ## Busy dots and a message ("Loading...") where a list will be: in a box in Classic, on the page in the
  ## newer looks (0.99.49).
  let r = canvas(0, if h < 0: fillH() else: h)
  if not glassLook(): endView(beginView(r, th.field))
  let d = FontH * 2
  drawSpinner(r.x + r.w div 2, r.y + r.h div 2 - d div 2, d)
  let line = ellipsize(tr(msg), r.w - dp(16))
  text(r.x + (r.w - textWidth(line)) div 2, r.y + r.h div 2 + d div 2 + dp(6), line, secondaryText())

type FactsLaid = object
  ## (facts as `drawFacts` lays them out)
  facts: seq[(string, string)]
  w, lw: int
  lang: string
  labels: seq[string]             # (translated, with their ':')
  under: seq[bool]                # (the value under its label: too long for the column)
  values: seq[seq[string]]        # (each value's lines)

var factsMemo = initLru[Hash, FactsLaid](16)
  ## (0.99.16: the facts laid out lately -- a details pane drawn every frame allocates nothing)

proc factsLaid(w: int; facts: openArray[(string, string)]): ptr FactsLaid =
  ## (`facts` laid out `w` wide: kept while they are the same)
  let ts = textStyleNow()             # (the text's style now: part of the key)
  var h = hash(w) !& hashF(ts.size) !& hash(ts.bold) !& hash(ts.mono) !& hash(FontH) !& hash(fontsSerial())
  for i in 0 ..< facts.len: h = h !& hash(facts[i][0]) !& hash(facts[i][1])   # (read in place, not copied)
  let key = !$h
  var e = factsMemo.lookup(key)
  proc same(a: seq[(string, string)]; b: openArray[(string, string)]): bool =
    if a.len != b.len: return false
    for i in 0 ..< a.len:
      if a[i][0] != b[i][0] or a[i][1] != b[i][1]: return false
    true
  if e == nil or e.w != w or not same(e.facts, facts) or e.lang != uiLanguage():
    e = factsMemo.slot(key)
    e.facts = @facts
    e.w = w
    e.lang = uiLanguage()
    e.labels.setLen(0)
    e.under.setLen(0)
    e.values.setLen(0)
    var lw = 0
    for (k, _) in facts:
      e.labels.add tr(k) & ":"
      lw = max(lw, textWidth(e.labels[^1]))
    e.lw = min(lw, w div 2)
    for i, (_, v) in facts:
      # a label too long for the label column (a narrow card): the value goes under it
      e.under.add textWidth(e.labels[i]) > e.lw
      e.values.add wrapLines(v, max(dp(40), w - e.lw - dp(8)))
  e

proc drawFacts*(x, y, w: int; facts: openArray[(string, string)];
                bottom = high(int)): int =
  ## "Size:  4.5 KB" lines (labels gray, values wrapped) drawn from `x`, `y`,
  ## `w` wide, stopping above `bottom`; returns the y under them. The
  ## labels are translated (`setUiLanguage`), the values are not.
  let e = factsLaid(w, facts)
  var y = y
  for i in 0 ..< e.labels.len:
    if y + FontH > bottom: break
    text(x, y, e.labels[i], secondaryText())
    var vy = y
    if e.under[i]: vy += FontH
    for line in e.values[i]:
      if vy + FontH > bottom: break
      text(x + e.lw + dp(8), vy, line, th.fieldText)
      vy += FontH
    y = max(y + FontH, vy) + dp(2)
  y

proc factList*(facts: openArray[(string, string)]; w = 0) =
  ## Label / value lines as a widget: `factList({"Size": "4.5 KB",
  ## "Modified": "today"})`; long values wrap under themselves.
  let width = if w > 0: w else: available()
  # (its height from the facts as `drawFacts` lays them out, kept: nothing made each frame -- 0.99.20)
  let e = factsLaid(width, facts)
  var h = 0
  for i in 0 ..< e.values.len:
    h += max(1, e.values[i].len) * FontH + dp(2)
    if e.under[i]: h += FontH
  let r = place(width, h)
  ui.lastId = 0
  ui.lastRect = r
  discard drawFacts(r.x, r.y, r.w, facts)

# ---- avatar, steps, banner, pages --------------------------------------------------------------

const avatarColors = [color(219, 68, 55), color(15, 147, 83), color(66, 133, 244),
                      color(171, 71, 188), color(0, 141, 158), color(217, 83, 38),
                      color(85, 139, 47), color(92, 107, 192), color(214, 71, 122),
                      color(141, 110, 99)]
  ## (white on each 3 to 1 at least, 0.99.46)

proc initialsInto(name: string; into: var string) =
  ## (`initialsOf` into a kept string: 0.99.8, an avatar a frame makes no new one)
  into.setLen(0)
  var n = 0
  var i = 0
  while i < name.len and n < 2:
    while i < name.len and name[i] in Whitespace: inc i
    if i >= name.len: break
    let r = name.runeAt(i)
    into.add toUpper(r)              # (unicode's add: no string a letter)
    inc n
    while i < name.len and name[i] notin Whitespace: inc i

proc initialsOf*(name: string): string =
  ## "Sultan Al-Said" -> "SA" (the first letters of the first two words).
  initialsInto(name, result)

var avatarText: string

proc avatar*(name: string; size = 0; color = Color()): bool {.discardable.} =
  ## A round badge with someone's initials, in a color of their own (from
  ## the name); true when clicked.
  let d = if size > 0: size else: FontH * 2 + dp(4)
  let r = place(d, d)
  let id = makeId(fnv(name, static(fnv("avatar:"))))   # (idOfLabel("avatar:", name), the text not made)
  var hit = interact(id, r)
  spaceKey(id, hit)
  if hit.focused: ui.takesEnter = true     # (as a button: a default button leaves Enter to it)
  if hit.focused and keyHit(KeyEnter): hit.clicked = true
  var h = 0'u32
  for c in name: h = h * 31 + uint32(ord(c))
  let bg = if color.a == 0: avatarColors[int(h mod uint32(avatarColors.len))] else: color
  disc(float(r.x) + d / 2, float(r.y) + d / 2, d / 2,
       if hit.showsHover: mixColor(bg, th.text, 0.2) else: bg)
  let st = style(bold = true, size = d / FontH / 2.2)
  initialsInto(name, avatarText)
  text(r.x + (d - textWidth(avatarText, st)) div 2, r.y + (d - lineHeight(st)) div 2, avatarText,
       color(255, 255, 255), st)
  if hit.focused: focusDots(inset(r, -2))
  if accessOn: accessNode(arButton, name, id = id, r = r)
  hit.clicked

var avatarMore: tuple[n: int; s: string]     # (the "+3" of an avatar group, kept)

proc avatarGroup*(names: openArray[string]; limit = 4; size = 0): int =
  ## (0.99.35) People's avatars overlapping in a row, at most `limit` of them, the rest a gray
  ## "+3"; each ringed in the window's colour. The index of the one clicked (`limit`: the "+3"),
  ## else -1.
  result = -1
  let d = if size > 0: size else: FontH * 2 + dp(4)
  let shown = min(names.len, max(1, limit))
  let more = names.len - shown
  let n = shown + (if more > 0: 1 else: 0)
  let step = d * 2 div 3
  let r = place(if n > 0: step * (n - 1) + d else: 0, d)
  ui.lastRect = r
  if n == 0: return
  let id = makeId(fnv(names[0], static(fnv("avatarGroup:"))))
  let hit = interact(id, r)
  var under = -1                       # (the one on top under the pointer: the last that starts left of it)
  if hit.showsHover or hit.clicked:
    for i in 0 ..< n:
      if ui.mx >= r.x + i * step: under = i
  if hit.clicked: result = under
  let ring = float(max(1, dp(2)))
  if more > 0 and avatarMore.n != more:
    avatarMore = (more, "+" & $more)
  for i in 0 ..< n:
    let cx = float(r.x + i * step) + d / 2
    let cy = float(r.y) + d / 2
    disc(cx, cy, d / 2, th.window)
    let isMore = i == shown
    var bg: Color
    if isMore: bg = mixColor(th.window, th.text, 0.5)        # (0.99.46: white on it 4 to 1)
    else:
      var h = 0'u32
      for c in names[i]: h = h * 31 + uint32(ord(c))
      bg = avatarColors[int(h mod uint32(avatarColors.len))]
    if i == under and hit.showsHover: bg = mixColor(bg, th.text, 0.2)
    disc(cx, cy, d / 2 - ring, bg)
    let st = style(bold = true, size = d / FontH / 2.4)
    if isMore:
      text(int(cx) - textWidth(avatarMore.s, st) div 2, int(cy) - lineHeight(st) div 2, avatarMore.s,
           color(255, 255, 255), st)
    else:
      initialsInto(names[i], avatarText)
      text(int(cx) - textWidth(avatarText, st) div 2, int(cy) - lineHeight(st) div 2, avatarText,
           color(255, 255, 255), st)
  if hit.focused: focusDots(inset(r, -2))
  if accessOn:
    accessBegin(arGroup, "", r, id, {})
    for i in 0 ..< n:
      accessNode(arButton, (if i == shown: avatarMore.s & " more" else: names[i]),
                 id = accessSubId(id, i), r = rect(r.x + i * step, r.y, d, d))
    accessEnd()

proc stepper*(steps: openArray[string]; current: int; enabled = true): int =
  ## The steps of a task (a wizard, a checkout) as numbered circles joined
  ## by a line: done ones ticked, the current one highlighted. Returns the
  ## step clicked (only steps already done can be), -1 if none.
  result = -1
  if steps.len == 0: return
  let d = FontH + (if fingers(): dp(12) else: dp(8))   # (a finger can hit a step)
  let showLabels = available() div max(1, steps.len) > dp(60)
  let r = place(0, d + (if showLabels: FontH + dp(4) else: 0), fill = true)
  ui.lastId = 0
  ui.lastRect = r
  let slot = r.w div steps.len
  let gid = makeId(fnv(steps.len, fnv(steps[0], static(fnv("stepper:")))))   # (idOf of them glued, not glued: 0.99.16)
  let focused = enabled and current > 0 and tabStop(gid, r)
  if accessOn: accessBegin(arList, "", r, gid, accessStates(enabled), takesLabel = true)
  if focused and canInput() and not ui.keyUsed:
    if wayKey() in {KeyLeft, KeyBackspace}:
      ui.keyUsed = true
      result = current - 1
    elif ui.key == KeyHome:
      ui.keyUsed = true
      result = 0
  for i, s in steps:
    let cx = r.x + slot * i + slot div 2
    if i < steps.high:
      let nx = r.x + slot * (i + 1) + slot div 2
      thickLine(float(cx + d div 2 + dp(4)), float(r.y + d div 2),
                float(nx - d div 2 - dp(4)), float(r.y + d div 2), float(dp(2)),
                if i < current: th.select else: th.shadow)
    let cr = rect(cx - d div 2, r.y, d, d)
    let id = makeId(fnv(s, fnv(i, static(fnv("step:")))))   # (idOf of them glued, not glued: 0.99.16)
    let hit = interact(id, cr, focusable = false, enabled = enabled and i < current)
    if hit.clicked:
      result = i
      ui.focus = gid
    let done = i < current
    let now = i == current
    let fillC = if done or now: th.select else: th.field
    disc(float(cx), float(r.y) + d / 2, d / 2, if done or now: th.select else: th.shadow)
    disc(float(cx), float(r.y) + d / 2, d / 2 - 1.5,
         if hit.showsHover: mixColor(fillC, th.text, 0.2) else: fillC)
    let mark = if done: nfCheck else: $(i + 1)
    let mc = if done or now: th.selectText else: secondaryText()
    text(cx - textWidth(mark, now) div 2, r.y + (d - FontH) div 2, mark, mc, now)
    if showLabels:
      let label = ellipsizeKept(s, slot - dp(4))
      text(cx - textWidth(label[], now) div 2, r.y + d + dp(4), label[],
           if done or now: hereInk() else: hereMuted(), now)
    if focused and now: focusDots(inset(cr, -3))
    if accessOn:
      let k = accessNode(if done: arButton else: arListItem, s, id = id, r = cr,
                         states = (if now: {asSelected} else: {}) + accessStates(enabled and done),
                         help = (if done: "done" elif now: "now" else: ""))
      accessItem(k, i + 1, steps.len)
      if focused and now: accessFocus(k)
  if accessOn: accessEnd()
  ui.lastId = gid
  ui.lastRect = r

type BannerKind* = enum
  ## The color and sign of a `banner`.
  bkInfo, bkSuccess, bkWarning, bkError

proc banner*(msg: string; kind = bkInfo; actions: openArray[string] = [];
             closable = true): int =
  ## A colored strip with an icon, a message and buttons ("Update", "Undo"):
  ## the button clicked (1-based), 0 when closed with its x, -1 if none.
  result = -1
  # (0.99.47: where symbols are lines, a line's own -- a pixel icon's twin has a color of its own)
  template mark(px, nf: string): string = (if lineIcons(): nf else: retroOr(px, nf))
  let (glyph, accent) = case kind
    of bkInfo: (mark(pxInfo, nfInfo), infoColor())
    of bkSuccess: (mark(pxCheck, nfCheckCircle), goodColor())
    of bkWarning: (mark(pxWarning, nfWarning), warnColor())
    of bkError: (mark(pxError, nfExclamation), badColor())
  let w = available()
  # (the text starts after the icon, however wide the icon is drawn)
  let tx = max(dp(34), dp(12) + textWidth(glyph) + dp(6))
  var bw = 0
  for a in actions: bw += buttonWidth(a) + Gap
  let xw = if closable: CtrlH else: 0
  let narrow = bw > w div 2
  let textW = w - tx - dp(6) - xw - (if narrow: 0 else: bw)
  let lines = wrapLines(tr(msg), max(dp(60), textW))
  # narrow: the buttons under the text, in as many rows as they need (a
  # button wider than the strip gets a row of its own)
  var rows: seq[seq[int]]
  if narrow:
    let room = max(dp(60), w - tx - dp(8))
    var x = 0
    for i, a in actions:
      let bwi = buttonWidth(a) + Gap
      if rows.len == 0 or (x + bwi > room and x > 0):
        rows.add @[]
        x = 0
      rows[^1].add i
      x += bwi
  let wordsH = max(CtrlH + dp(12), lines.len * FontH + dp(16))
  let h = wordsH +
          rows.len * (CtrlH + dp(6)) + (if rows.len > 0: dp(2) else: 0)
  let r = place(0, h, fill = true)
  ui.lastId = 0
  ui.lastRect = r
  let back = if lumenLook() and kind == bkInfo: lumenColor(liCard)
             else: mixColor(th.window, accent, if lumenLook(): (if lumenDark(): 0.18 else: 0.13) else: 0.12)
  if lumenLook():
    # (0.99.46: WinUI's info bar: a card tinted by what it is about, its mark in that color)
    let rad = lumenRadius(r)
    roundRect(r, rad, back)
    roundFrame(r, rad, 1, lumenColor(liCardLine))
  elif glassLook():
    # (0.99.46: the newer looks' a soft card too -- 3.1's strip had stayed)
    let rad = float(dp(if glossLook(): 6 else: 12))
    roundRect(r, rad, back)
    roundFrame(r, rad, 1, mixColor(th.window, accent, 0.28))
  else:
    fill(r, back)
    fill(rect(r.x, r.y, dp(4), r.h), accent)
    box(r, mixColor(th.window, accent, 0.5))
  if accessOn:
    accessBegin(arAlert, tr(msg), r, idOfLabel("banner:", msg))
  # (0.99.47: the mark reads on its strip: a warning's amber was 1.5 to 1 on its pale one)
  # (0.99.62: in the middle of the strip -- one line stood at its top, its x in the middle)
  let y0 = r.y + (wordsH - lines.len * FontH) div 2
  text(r.x + dp(12), y0, glyph,
       readsOn(accent, if back.a == 255: back else: mixColor(th.window, back, float(back.a) / 255)))
  var y = y0
  for line in lines:
    text(r.x + tx, y, line, th.text)
    y += FontH
  if closable:
    let xr = rect(r.x + r.w - xw, r.y + dp(6), xw, CtrlH)
    let id = idOfLabel("banner-x:", msg)
    var hit = interact(id, xr, holdToo = true)
    spaceKey(id, hit)
    text(xr.x + (xw - textWidth(nfTimes)) div 2, xr.y + (CtrlH - FontH) div 2, nfTimes,
         if hit.showsHover or hit.focused: th.text else: secondaryText())
    if hit.focused:
      ui.takesEnter = true
      focusDots(inset(xr, dp(4)))
      if keyHit(KeyEnter) or keyHit(KeyEsc): hit.clicked = true
    if accessOn: accessNode(arButton, "Close", id = id, r = xr)
    if hit.clicked: result = 0
  if actions.len > 0 and not narrow:
    pushFrame(rect(r.x + r.w - xw - bw, r.y + (r.h - CtrlH) div 2, bw, 0))
    row:
      for i, a in actions:
        if button(a): result = i + 1
    discard popFrame()
  elif actions.len > 0:
    var ay = r.y + r.h - rows.len * (CtrlH + dp(6))
    for line in rows:
      var lw = 0
      for i in line: lw += buttonWidth(actions[i]) + Gap
      pushFrame(rect(r.x + tx, ay, min(lw, r.w - tx - dp(6)), 0))
      row:
        for i in line:
          if button(actions[i], w = min(buttonWidth(actions[i]), r.w - tx - dp(6))): result = i + 1
      discard popFrame()
      ay += CtrlH + dp(6)
  if accessOn: accessEnd()
  ui.lastId = 0
  ui.lastRect = r

proc pager*(page: var int; pages: int; enabled = true): bool {.discardable.} =
  ## Page buttons: "< 1 ... 4 5 6 ... 20 >"; `page` is 0-based. True when
  ## it changed.
  if pages <= 1: return false
  page = clamp(page, 0, pages - 1)
  var shown: seq[int]                      # -1: "..."
  # (0.99.62: as many as its line takes, by their own widths: in some widths the last button went to a second line)
  let back = inWay(retroOr(pxBack, nfChevronLeft))
  let on = inWay(retroOr(pxForward, nfChevronRight))
  proc wide(caption: string; bold = false): int = max(CtrlH + 1, textWidth(caption, bold) + toolWordRoom(caption)) + Gap
  let room = available() + Gap
  for around in countdown(2, 0):
    shown.setLen(0)
    for p in 0 ..< pages:
      if p == 0 or p == pages - 1 or abs(p - page) <= around:
        shown.add p
      elif shown.len > 0 and shown[^1] != -1:
        shown.add -1
    var w = wide(back) + wide(on)
    for p in shown: w += (if p < 0: textWidth("...") + Gap else: wide(keptText(p, $(p + 1)), p == page))
    if w <= room: break
  row:
    if toolButton(back, "Previous page", enabled = enabled and page > 0):
      dec page
      result = true
    for p in shown:
      if p < 0:
        label "..."
      elif toolButton(keptText(p, $(p + 1)), keptText(p, "Page " & $(p + 1)), down = p == page,
                      bold = p == page, enabled = enabled):
        if p != page:
          page = p
          result = true
    if toolButton(on, "Next page", enabled = enabled and page < pages - 1):
      inc page
      result = true

# ---- bottom navigation, floating button --------------------------------------------------------

var
  navBadges: seq[string]   # (the places' badges this call: `bottomNav` with badges)
  navBadgeCount = 0        # (... how many of them are this call's)
  navSearch = -1           # (... the search place, drawn apart)
  navMin: tuple[t: float; at: int; want: bool]   # (the floating bar shrunk: 0 not .. 1 all the way)

var tabBarMinimizes* = false
  ## With the glass effect, the floating tab bar shrinks while the page scrolls down -- to a
  ## round button of the place that is chosen, the content left the room -- and comes back as it
  ## scrolls up, or with a tap on it. For apps whose pages are long reads (a player, a reader).

type NavTransition* = enum
  ## How one page of a `bottomNav` or a `navRail` gives way to the next (`navPages`, 0.99.32).
  ptNone,     ## at once
  ptFade,     ## the one going fades out as the one coming fades in
  ptSlide     ## they slide together, the way the places are in order

var navTransition* = ptNone
  ## (0.99.32) The way `navPages` changes pages: what the `bottomNav` or `navRail` drawn last
  ## asked (their `transition`).

proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                transition = ptNone): bool {.discardable.}

proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                badges: openArray[string]; search = -1; transition = ptNone): bool {.discardable.} =
  ## `bottomNav` with a badge on the places that have news: a number in a red capsule at the top
  ## of the glyph ("3" unread; "" none). Numbers only, as the guide says -- for what the user
  ## would like to know of but needn't see at once. `search`: the place that is search -- with
  ## the glass effect a round button of its own at the bar's end, apart from the others.
  # (0.99.20: copied into the same strings each frame, their room kept -- `@badges` made a seq and
  # its strings anew every frame; `navBadgeCount` says how many are this call's)
  if navBadges.len < badges.len: navBadges.setLen(badges.len)
  for i, b in badges:
    if navBadges[i] != b: navBadges[i] = b
  navBadgeCount = badges.len
  navSearch = search
  result = bottomNav(items, sel, transition)
  navBadgeCount = 0
  navSearch = -1

var navOrder: seq[int]

proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                transition = ptNone): bool {.discardable.} =
  ## The navigation bar of a phone app at the bottom of the window: a glyph
  ## and a label per place (`[(nfHome, "Home"), (nfSearch, "Search")]`).
  ## Call it before the content (like `statusbar`). True when `sel` changed.
  ## While the on-screen keyboard is up it is left out, as phone apps leave it (`keyboardUp`).
  ## `transition` (0.99.32): how `navPages` changes the pages it draws -- faded, slid.
  navTransition = transition
  if items.len == 0 or keyboardUp(): return
  let st = style(size = smallText(0.8))
  # (the bottom-most bar also covers the system's gesture area)
  let below = if ui.bottom >= ui.h - ui.safe.bottom: ui.h - ui.bottom else: 0
  let glass = modernGlass()
  # (Glass, and Gloss Onyx: a capsule floating over the foot of the window)
  let floating = glass or glossOnyx()
  let flat = flatLook()
  let gloss = glossLook() and not floating
  let darkGloss = glossLook() and floating
  # (0.99.46, Glass with a finger: iOS's tab bar -- 62 high, 21 in from the window's sides and its
  # foot, over the home indicator's strip where that is all there is under it)
  let ios = glass and fingers()
  let overStrip = ios and below > 0 and below <= dp(36)
  let h = if ios: dp(62) + dp(6) + (if overStrip: max(0, dp(21) - below) else: dp(21))
          elif floating: (if fingers(): dp(66) else: dp(54))
          elif fingers(): (if gloss: dp(49) else: dp(56)) else: dp(44)
  let r = rect(0, ui.bottom - h, ui.w, h + below)
  pushLayer(LayerBase)
  defer: popLayer()
  # (Gloss: iOS 6's black tab bar -- its top half lit as glass, a dark line along its top and a
  # light one under it; Glass: a capsule of white glass standing on the window; Gloss Onyx: a capsule of black
  # gloss, the chosen one lit in the highlight)
  var cap = if ios: rect(ui.safe.left + dp(21), (if overStrip: ui.h - dp(21) else: ui.bottom - dp(21)) - dp(62),
                         ui.w - ui.safe.left - ui.safe.right - dp(42), dp(62))
            else: rect(ui.safe.left + dp(14), r.y + dp(5), ui.w - ui.safe.left - ui.safe.right - dp(28), h - dp(11))
  # (the modern glass effect: no band -- the content runs on under the capsule, which floats over
  # it and is drawn over it, on the dialogs' layer, before any dialog; the content under it takes
  # no input there, and its page and panels scroll that much further: `floatInset`)
  let fx = glass and glassFx()
  let drawLayer = if fx: LayerDialog else: LayerBase
  # (the glass effect: the search place a round button of its own at the end; the bar shrunk
  # to the chosen place while the page scrolls down, `tabBarMinimizes`)
  let searchAt = if fx and navSearch >= 0 and navSearch < items.len and items.len > 1: navSearch else: -1
  var sr: Rect
  if searchAt >= 0:
    sr = rect(cap.x + cap.w - cap.h, cap.y, cap.h, cap.h)
    cap.w -= cap.h + dp(8)
  if fx and tabBarMinimizes:
    if mainScroll.frame >= ui.frameNo - 1:
      if mainScroll.dir > 0 and mainScroll.y > dp(40): navMin.want = true
      elif mainScroll.dir < 0 or mainScroll.y <= 0: navMin.want = false
    let goal = if navMin.want: 1.0 else: 0.0
    let dt = float(max(0, ui.now - navMin.at)) / (if smoothScrolling: 200.0 else: 1.0)
    navMin.at = ui.now
    if navMin.t < goal: navMin.t = min(goal, navMin.t + dt)
    elif navMin.t > goal: navMin.t = max(goal, navMin.t - dt)
    if navMin.t != goal: wakeIn(16)
  else: navMin = (0.0, ui.now, false)
  let small = navMin.t >= 0.5
  if navMin.t > 0:
    let e = navMin.t * navMin.t * (3 - 2 * navMin.t)
    cap.w = int(float(cap.w) * (1 - e) + float(cap.h) * e)
  let capR = float(cap.h) / 2
  if fx:
    setLayer(drawLayer)
    # (the soft edge: what scrolls under the bar fades as it goes down to it)
    scrollEdge(rect(0, cap.y - dp(18), ui.w, ui.h - cap.y + dp(18)), false)
    # (0.99.46: the clear lens glass with a finger, as iOS's: what scrolls under it blurred and bent at
    # its edge; the material on a desktop)
    let gt = if ios and lumaOfColor(th.window) < 128: color(58, 58, 62) else: th.field
    glassSurface(cap, capR, gt, lift = 6, material = not ios)
    if searchAt >= 0: glassSurface(sr, float(sr.h) / 2, gt, lift = 6, material = not ios)
    setLayer(LayerBase)
  elif floating:
    fill(r, th.window)
    if glass:
      if not frostedFace(cap, withAlpha(th.field, 235), capR): glassPlate(cap, capR, th.field, lift = 5)
      else: roundFrame(cap, capR, 1, glassHair())
    else:
      softShadow(cap, capR, 5)
      let face = if mobileStyle.tabBar.a != 0: mobileStyle.tabBar else: color(0, 0, 0)
      roundRect(cap, capR, face)
      glossShine(inset(cap, 1), capR - 1, mixColor(face, color(44, 45, 50), 0.9), true)
  elif gloss:
    # (in a scheme of Gloss's own iOS 6's black; in another the bars' color, darker:
    # `glossDarkFace`)
    let own = glossOwnScheme() and mobileStyle.tabBar.a == 0 and mobileStyle.bar.a == 0
    let face = if mobileStyle.tabBar.a != 0: mobileStyle.tabBar elif own: color(0, 0, 0) else: glossDarkFace()
    fill(r, face)
    if own: roundRectShaded(rect(r.x, r.y, r.w, (h * 51 + 50) div 100), 0, color(51, 51, 51), color(20, 20, 20))
    else: roundRectShaded(rect(r.x, r.y, r.w, (h * 51 + 50) div 100), 0, mixColor(face, color(255, 255, 255), 0.2),
                          mixColor(face, color(255, 255, 255), 0.07))
    hline(0, r.y - 1, ui.w, withAlpha(color(0, 0, 0), 77))
    hline(0, r.y, ui.w, if own: color(12, 12, 12) else: mixColor(face, color(0, 0, 0), 0.6))
    hline(0, r.y + 1, ui.w, mixColor(if own: color(48, 48, 48) else: mixColor(face, color(255, 255, 255), 0.1),
                                     color(255, 255, 255), 0.18))
  elif flat:
    # (Harmony: the window's own color, no line -- the places alone)
    fill(r, if mobileStyle.tabBar.a != 0: mobileStyle.tabBar else: th.window)
  else:
    fill(r, if mobileStyle.tabBar.a != 0: mobileStyle.tabBar else: th.face)
    hline(0, r.y, ui.w, th.frame)
    hline(0, r.y + 1, ui.w, th.light)
  if fx: ui.floatInset = max(ui.floatInset, ui.bottom - cap.y + dp(6))
  else: ui.bottom = r.y
  let inner = if ios: rect(cap.x + dp(4), cap.y, cap.w - dp(8), cap.h)
              elif floating: rect(cap.x + dp(5), cap.y, cap.w - dp(10), cap.h)
              else: rect(ui.safe.left, r.y + 2, ui.w - ui.safe.left - ui.safe.right, h - 2)
  # (the places in the capsule, in their order: all but a search place apart; shrunk, the
  # chosen one alone)
  var order = move(navOrder)        # (its room kept from frame to frame)
  order.setLen(0)
  defer: navOrder = move(order)
  for i in 0 ..< items.len:
    if i == searchAt: continue
    if small and i != sel and not (sel == searchAt and order.len == 0 and i == items.len - 1): continue
    order.add i
  if small and order.len == 0: order.add 0
  let slot = inner.w div max(1, order.len)
  let gst = style(size = if gloss and fingers(): 1.6 elif ios: 1.45 elif floating: 1.25 else: 1.35)
  let gid = makeId(fnv(items[0][1], fnv(items.len, static(fnv("bottomnav:")))))   # (makeId(fnv(items[0][1], fnv(items.len, static(fnv("bottomnav:"))))))
  let focused = tabStop(gid, inner)
  if accessOn: accessBegin(arTabList, "", inner, gid)
  if focused and canInput() and not ui.keyUsed:
    let before = sel
    case wayKey()
    of KeyLeft: sel = max(0, sel - 1)
    of KeyRight: sel = min(items.high, sel + 1)
    of KeyHome: sel = 0
    of KeyEnd: sel = items.high
    else: discard
    if sel != before:
      ui.keyUsed = true
      result = true
  # (Gloss: pixel icons drawn as their line twins on the black bar, in its grays and blue)
  let lineWas = lineIcons()
  if gloss or darkGloss: setLineIcons(true, color(168, 168, 168))
  defer: (if gloss or darkGloss: setLineIcons(lineWas, th.text))
  for i, (glyph, label) in items:
    let j = order.find(i)
    if j < 0 and i != searchAt: continue
    let cell = if i == searchAt: sr else: rect(inner.x + slot * j, inner.y, slot, inner.h)
    let id = makeId(fnv(label, fnv(i, static(fnv("bottomnav:")))))
    # (its input with the window's; asked on `drawLayer`, where it is drawn -- the glass's: over the
    # page under it, so a press there is its own, 0.99.3)
    setLayer(drawLayer)
    inputAs = LayerBase
    let hit = interact(id, cell, focusable = false, holdToo = true)
    inputAs = -1
    if hit.down and ui.pressed: ui.focus = gid
    if hit.clicked and small and i != searchAt:
      navMin.want = false            # (shrunk: a tap brings the places back)
      ui.redraw = true
    elif hit.clicked and sel != i:
      sel = i
      result = true
    let on = i == sel
    var c, lc: Color
    if gloss:
      # (the chosen one in a lighter box: white at .15)
      let box = rect(cell.x + dp(2), r.y + dp(3), cell.w - dp(4), h - dp(5))
      if on: roundRect(box, float(dp(3)), withAlpha(color(255, 255, 255), 38))
      elif hit.showsHover: roundRect(box, float(dp(3)), withAlpha(color(255, 255, 255), 16))
      c = color(168, 168, 168)
      lc = if on: color(255, 255, 255) else: color(153, 153, 153)
    elif floating:
      # (the chosen one a pill in the capsule: Glass's tinted by the highlight, its glyph and
      # label in it; Gloss's lit in the highlight, white on it)
      let pill = if ios: rect(cell.x, cap.y + dp(4), cell.w, cap.h - dp(8))
                 else: rect(cell.x + dp(2), cap.y + dp(5), cell.w - dp(4), cap.h - dp(10))
      let pr = float(pill.h) / 2
      if on and darkGloss:
        let a = accentColor()
        roundRect(pill, pr, mixColor(a, color(0, 0, 0), 0.5))
        glossShine(inset(pill, 1), pr - 1, a, true)
      elif on and liquidLook():
        # (0.99.44, Liquid Glass: the chosen one a quiet gray pill; its glyph and label in the
        # highlight, the others in the text's color. 0.99.46: iOS's veil, 9.5 % of black, 15 of white,
        # no rim)
        roundRect(pill, pr, if lumaOfColor(th.window) < 128: withAlpha(color(255, 255, 255), 38) else: withAlpha(color(0, 0, 0), 24))
      elif on and fx:
        # (the chosen one: the highlight's tint in the glass, its edge lit)
        roundRect(pill, pr, withAlpha(accentColor(), if lumaOfColor(th.window) < 128: 70 else: 40))
        glassRim(pill, pr)
      elif on: roundRect(pill, pr, mixColor(th.field, accentColor(), if lumaOfColor(th.window) < 128: 0.28 else: 0.13))
      elif hit.showsHover: roundRect(pill, pr, withAlpha(th.text, 14))
      c = if on and darkGloss: color(255, 255, 255) elif on: (if lumaOfColor(th.window) < 128: mixColor(accentColor(), color(255, 255, 255), if ios: 0.14 else: 0.4) else: accentColor())
          elif darkGloss: color(160, 162, 168) elif liquidLook(): th.text else: th.gray
      lc = c
    elif flat:
      # (Harmony: the chosen place's glyph and name in the accent, darker so it reads, on a soft
      # capsule of it; the others gray)
      let pillR = if cell.w >= dp(150): inset(cell, dp(6))
                  else: rect(cell.x + cell.w div 2 - dp(30), cell.y + dp(3), dp(60),
                             cell.h - dp(6))
      if lumenLook():
        # (0.99.46: WinUI's: a veil under the pointer, a bar of the accent under the chosen one)
        let v = rect(cell.x + dp(2), cell.y, cell.w - dp(4), cell.h)
        lumenSubtle(v, hit.showsHover, hit.down)
        if on: lumenUnderline(v)
      elif on: roundRect(pillR, float(min(pillR.h, pillR.w)) / 2,
                       withAlpha(accentColor(), if lumaOfColor(th.window) < 128: 46 else: 30))
      elif hit.showsHover: roundRect(pillR, float(min(pillR.h, pillR.w)) / 2, withAlpha(th.text, 10))
      c = if lumenLook(): (if on: th.text else: secondaryText()) elif on: flatChosen() else: th.gray
      lc = c
    else:
      if hit.showsHover and not on: fill(inset(cell, 2), hoverColor())
      # (0.99.47: the others' gray darker, or lighter, until it reads on the bar's own gray)
      let quiet = readsOn(th.gray, th.face, toward = th.text)
      c = if on: readsOn(th.select, mixColor(th.face, th.select, 0.18)) else: quiet
      lc = if on: th.text else: quiet
      if on:
        roundRect(rect(cell.x + cell.w div 2 - dp(28), cell.y + dp(4), dp(56),
                       lineHeight(gst) + dp(2)), (lineHeight(gst) + dp(2)) / 2,
                  mixColor(th.face, th.select, 0.18))
    # (the app's own colors for the places: `MobileStyle.tabText`, `tabChosen`)
    if on and mobileStyle.tabChosen.a != 0:
      c = mobileStyle.tabChosen
      lc = c
    elif not on and mobileStyle.tabText.a != 0:
      c = mobileStyle.tabText
      lc = c
    let gx = cell.x + (cell.w - textWidth(glyph, gst)) div 2
    let lst = if gloss: style(size = if fingers(): 0.667 else: 0.8, bold = true) else: st
    if gloss:
      # (iOS 6's glyphs: gray, lighter at the top, a dark line over it; the chosen one lit as
      # glass -- light at its top, the scheme's hue under it, a dark line under it)
      let gy = r.y + max(dp(3), (h - lineHeight(gst) - lineHeight(lst)) div 2)
      let gh = lineHeight(gst)
      if on:
        text(gx, gy + 1, glyph, withAlpha(color(0, 0, 0), 150), gst)
        let own = mobileStyle.tabChosen
        pushClip(rect(cell.x, gy, cell.w, gh div 2))
        text(gx, gy, glyph, if own.a != 0: mixColor(own, color(255, 255, 255), 0.4) else: glossTone(0.42, 1.0), gst)
        popClip()
        pushClip(rect(cell.x, gy + gh div 2, cell.w, gh - gh div 2))
        text(gx, gy, glyph, if own.a != 0: own else: glossTone(0.86, 0.94), gst)
        popClip()
      else:
        text(gx, gy - 1, glyph, withAlpha(color(0, 0, 0), 191), gst)
        for b in 0 .. 3:
          pushClip(rect(cell.x, gy + gh * b div 4, cell.w, gh * (b + 1) div 4 - gh * b div 4))
          text(gx, gy, glyph, mixColor(c, color(86, 86, 86), b / 3), gst)
          popClip()
      let l = ellipsizeKept(label, slot - dp(4), lst)
      text(cell.x + (cell.w - textWidth(l[], lst)) div 2, gy + gh, l[], lc, lst)
    elif flat and cell.w >= dp(150):
      # (Harmony on a tablet: the glyph beside its name; the chosen one's bold)
      let lst = style(size = 0.95, bold = on)
      let l = ellipsizeKept(label, slot - textWidth(glyph, gst) - dp(24), lst)
      let tw = textWidth(glyph, gst) + dp(8) + textWidth(l[], lst)
      let x0 = cell.x + (cell.w - tw) div 2
      text(x0, cell.y + (cell.h - lineHeight(gst)) div 2, glyph, c, gst)
      text(x0 + textWidth(glyph, gst) + dp(8), cell.y + (cell.h - lineHeight(lst)) div 2, l[], lc, lst)
    elif floating and (i == searchAt or small):
      # (a round button of its own, or the bar shrunk to it: its glyph alone)
      text(gx, cell.y + (cell.h - lineHeight(gst)) div 2, glyph, c, gst)
    elif floating:
      let lst = if ios: style(size = 10.0 / 17.0, bold = true) else: style(size = smallText(0.78), bold = true)
      let gy = cell.y + (cell.h - lineHeight(gst) - lineHeight(lst)) div 2
      if darkGloss and i == sel: text(gx, gy - 1, glyph, withAlpha(color(0, 0, 0), 90), gst)
      text(gx, gy, glyph, c, gst)
      let l = ellipsizeKept(label, slot - dp(8), lst)
      text(cell.x + (cell.w - textWidth(l[], lst)) div 2, gy + lineHeight(gst), l[], lc, lst)
    else:
      let up = if lumenLook(): dp(3) else: 0          # (0.99.46: room for the mark under it)
      text(gx, cell.y + dp(5) - up, glyph, c, gst)
      let lst = if flat and on: style(size = smallText(0.8), bold = true) else: st   # (Harmony: chosen, bold)
      let l = ellipsizeKept(label, slot - dp(4), lst)
      text(cell.x + (cell.w - textWidth(l[], lst)) div 2,
           cell.y + dp(6) - up - up div 2 + lineHeight(gst), l[], lc, lst)
    if i < navBadgeCount and navBadges[i].len > 0:
      # (its badge: a red capsule, white bold digits, at the glyph's top right)
      let bst = style(size = smallText(0.72), bold = true)
      template bt: untyped = navBadges[i]      # (read in place: a `let` copies it)
      let bh = lineHeight(bst) + dp(2)
      let bw = max(bh, textWidth(bt, bst) + dp(10))
      let gTop = if gloss: r.y + max(dp(3), (h - lineHeight(gst) - lineHeight(lst)) div 2)
                 elif floating: cell.y + (cell.h - lineHeight(gst) - lineHeight(style(size = smallText(0.78), bold = true))) div 2
                 else: cell.y + dp(5)
      let br = rect(min(gx + textWidth(glyph, gst) - dp(6), cell.x + cell.w - bw - dp(2)), gTop - dp(3), bw, bh)
      roundRect(inset(br, -1), float(bh) / 2 + 1, if gloss: color(255, 255, 255) else: th.window)
      roundRect(br, float(bh) / 2, badgeColor())
      if gloss: glossTopShade(br, float(bh) / 2, [70])
      text(br.x + (bw - textWidth(bt, bst)) div 2, br.y + (bh - lineHeight(bst)) div 2, bt, badgeInk(), bst)
    if on and focused and not ui.touch: focusDots(inset(cell, dp(3)))
    if accessOn:
      let k = accessNode(arTab, (if i < navBadgeCount and navBadges[i].len > 0: label & ", " & navBadges[i] else: label),
                         id = id, r = cell, states = (if on: {asSelected} else: {}))
      accessItem(k, i + 1, items.len)
      if on and focused: accessFocus(k)
  setLayer(LayerBase)
  if accessOn: accessEnd()
  # (the content under the floating capsule takes no input there)
  if fx: ui.blockers.add cap
  if fx and searchAt >= 0: ui.blockers.add sr

var
  navShown = -1                  # (the page `navPages` drew last)
  navGone = -1                   # (... the one going while it changes, -1 none)
  navAt = 0                      # (... since when)
  navKind = ptNone
  navRoom: Rect
  navInert: InertState

proc navPagesStep(page: int; kind: NavTransition): int =
  ## (`navPages`: the page going while one changes to another, -1 none)
  if navShown != page:
    if navShown >= 0:
      navGone = navShown
      navAt = ui.now
      navKind = kind
      notePageOpened()
    navShown = page
  if navGone < 0 or navKind == ptNone: return -1
  let ms = motionFor(mkPage)
  if ms <= 0 or ui.now - navAt >= ms:       # (there: one page again -- at once with less movement)
    navGone = -1
    return -1
  wakeIn(16)
  navGone

proc navPageBegin(k, page, gone: int) =
  ## (`navPages`: the page coming, `k` 0, or going, 1, drawn where it is on the way)
  if gone < 0: return
  if k == 0: navRoom = rect(layoutX(), layoutY(), layoutWidth(), max(1, remainingH()))
  let t = easeOut((ui.now - navAt) / max(1, motionFor(mkPage)))
  var r = navRoom
  if navKind == ptSlide:
    # (a place further along comes from the right -- the left in a right-to-left interface)
    let dir = if page > gone: 1 else: -1        # (... as the window is turned over: 0.99.60)
    r.x += (if k == 0: int(float(dir * r.w) * (1 - t)) else: -int(float(dir * r.w) * t))
  if k == 1:
    navInert = beginInert()           # (the one going takes no input)
    pageLeaving = true
  pushClip(navRoom)
  pushFrame(r)
  if navKind == ptFade: beginFade(int(255 * (if k == 0: t else: 1 - t)))

proc navPageEnd(k, gone: int) =
  if gone < 0: return
  if navKind == ptFade: endFade()
  discard popFrame()
  popClip()
  if k == 1:
    pageLeaving = false
    endInert(navInert)
    discard place(0, navRoom.h, fill = true)

template navPages*(page: int; body: untyped) =
  ## The pages of a `bottomNav` or a `navRail` (0.99.32): `body` draws the page `navPage` -- while
  ## `page` changes, twice, the page going and the page coming together, as the `bottomNav`'s or `navRail`'s `transition` has
  ## them (`navTransition`) (faded, slid the way the places are in order) for a page's movement (`motionFor`,
  ## `mkPage`); the one going takes no input. At once with less movement asked.
  ##
  ## .. code-block:: nim
  ##   discard bottomNav([(nfHome, "Home"), (nfCog, "Settings")], page, transition = ptSlide)
  ##   navPages(page):
  ##     case navPage
  ##     of 0: homePage()
  ##     else: settingsPage()
  block:
    let navGoing = navPagesStep(page, navTransition)
    for navK in 0 .. (if navGoing >= 0: 1 else: 0):
      let navPage {.inject.} = if navK == 0: page else: navGoing
      navPageBegin(navK, page, navGoing)
      body
      navPageEnd(navK, navGoing)

proc scrollPageBegin*(key: string; maxW = 600; margin = -1) =
  ## (`scrollPage`'s start)
  beginPanel(-1, key, plain = true)
  let (fx, _) = layoutOrigin()
  let w = layoutWidth()
  let side = if margin >= 0: dp(margin) elif isCompact(): dp(16) else: dp(24)
  let cw = if isCompact(): w - 2 * side else: min(w - 2 * side, dp(maxW))
  pushFrame(rect(fx + (w - cw) div 2, layoutY() + dp(4), cw, 0))

proc scrollPageEnd*(bottomPad = 16) =
  ## (`scrollPage`'s end: its parts' height, and room after them)
  discard place(0, popFrame() + dp(bottomPad))
  endPanel()

template scrollPage*(key: string; body: untyped) =
  ## (0.99.34) A page that scrolls, its parts in a column of a reading width: on a phone (compact)
  ## the whole width less the side margins, on a tablet or a computer a column `maxW` wide at most
  ## (600 dp), in the middle; room at its end. Its place is kept by `key`; it works inside
  ## `navPages`. `scrollPage(key, maxW, margin, bottomPad): body` -- all three, in order -- for the
  ## column's width (dp), the side margins (dp; -1: 16 on a phone, 24 else) and the room at the end.
  ##
  ## .. code-block:: nim
  ##   scrollPage("settings"):
  ##     largeTitle("Settings")
  ##     tableGroup("Colors"): ...
  scrollPageBegin(key)
  body
  scrollPageEnd()

template scrollPage*(key: string; maxW, margin, bottomPad: int; body: untyped) =
  ## (0.99.34) `scrollPage` with its column's width, its side margins and the room at its end, all
  ## three in order (a named one before the body would not be taken).
  scrollPageBegin(key, maxW, margin)
  body
  scrollPageEnd(bottomPad)

# ---- a scheme from three colours (0.99.34) -------------------------------------------------------

type
  SchemeColors* = object
    ## (0.99.34) The few colours `harmonyScheme` makes a whole scheme of -- what `schemeEditor`
    ## edits and an app keeps (its settings): the highlight, the window's, the text's, and whether
    ## it is a dark scheme.
    accent*, paper*, ink*: Color
    dark*: bool

const SchemeStarts*: array[6, tuple[name: string; light, dark: SchemeColors]] = [
  ## (0.99.34) Ready schemes to start from (`schemeEditor`'s swatches): each a light and a dark.
  ("Teal", SchemeColors(accent: Color(r: 0, g: 128, b: 114, a: 255), paper: Color(r: 244, g: 241, b: 234, a: 255),
                        ink: Color(r: 22, g: 34, b: 36, a: 255)),
           SchemeColors(accent: Color(r: 52, g: 211, b: 178, a: 255), paper: Color(r: 9, g: 14, b: 15, a: 255),
                        ink: Color(r: 226, g: 236, b: 233, a: 255), dark: true)),
  ("Indigo", SchemeColors(accent: Color(r: 63, g: 81, b: 181, a: 255), paper: Color(r: 246, g: 246, b: 251, a: 255),
                          ink: Color(r: 26, g: 28, b: 44, a: 255)),
             SchemeColors(accent: Color(r: 140, g: 158, b: 255, a: 255), paper: Color(r: 16, g: 17, b: 28, a: 255),
                          ink: Color(r: 228, g: 230, b: 244, a: 255), dark: true)),
  ("Rose", SchemeColors(accent: Color(r: 196, g: 48, b: 92, a: 255), paper: Color(r: 252, g: 244, b: 246, a: 255),
                        ink: Color(r: 46, g: 24, b: 32, a: 255)),
           SchemeColors(accent: Color(r: 255, g: 128, b: 164, a: 255), paper: Color(r: 24, g: 12, b: 16, a: 255),
                        ink: Color(r: 246, g: 228, b: 234, a: 255), dark: true)),
  ("Amber", SchemeColors(accent: Color(r: 160, g: 92, b: 0, a: 255), paper: Color(r: 250, g: 246, b: 236, a: 255),
                         ink: Color(r: 40, g: 32, b: 20, a: 255)),
            SchemeColors(accent: Color(r: 255, g: 183, b: 77, a: 255), paper: Color(r: 20, g: 16, b: 10, a: 255),
                         ink: Color(r: 244, g: 236, b: 222, a: 255), dark: true)),
  ("Forest", SchemeColors(accent: Color(r: 46, g: 125, b: 50, a: 255), paper: Color(r: 242, g: 246, b: 240, a: 255),
                          ink: Color(r: 24, g: 36, b: 26, a: 255)),
             SchemeColors(accent: Color(r: 129, g: 199, b: 132, a: 255), paper: Color(r: 11, g: 18, b: 12, a: 255),
                          ink: Color(r: 226, g: 238, b: 226, a: 255), dark: true)),
  ("Graphite", SchemeColors(accent: Color(r: 64, g: 72, b: 84, a: 255), paper: Color(r: 245, g: 245, b: 245, a: 255),
                            ink: Color(r: 24, g: 24, b: 26, a: 255)),
               SchemeColors(accent: Color(r: 176, g: 188, b: 204, a: 255), paper: Color(r: 18, g: 18, b: 20, a: 255),
                            ink: Color(r: 232, g: 232, b: 236, a: 255), dark: true))]

var
  previewOn = true                       # (`schemeEditor`'s preview: its controls work)
  previewText = "Text in a field"
  previewPick = 1

proc schemeOf*(s: SchemeColors): Theme =
  ## (0.99.34) The whole scheme `s` makes (`harmonyScheme`).
  harmonyScheme(s.accent, s.paper, s.ink, s.dark)

proc schemeCode*(s: SchemeColors): string =
  ## (0.99.34) `s` as the line of Nim that makes it: `harmonyScheme(color(0, 128, 114), ...)`.
  proc c(x: Color): string = "color(" & $x.r & ", " & $x.g & ", " & $x.b & ")"
  "harmonyScheme(" & c(s.accent) & ", " & c(s.paper) & ", " & c(s.ink) & ", " & $s.dark & ")"

const SchemeSchema* = "https://raw.githubusercontent.com/foxoman/retroui/main/docs/scheme.schema.json"
  ## (0.99.35) The JSON schema of a theme file (`schemeJson`): docs/scheme.schema.json.

proc schemeJson*(s: SchemeColors; name = ""): string =
  ## (0.99.35) `s` as a theme file -- JSON an editor checks against `SchemeSchema`, kept beside the
  ## app or shared: `{"$schema": ..., "name": "Teal", "dark": false, "accent": "#008072",
  ## "paper": "#F4F1EA", "ink": "#162224"}`.
  var j = %*{"$schema": SchemeSchema}
  if name.len > 0: j["name"] = %name
  j["dark"] = %s.dark
  j["accent"] = %hexOf(s.accent)
  j["paper"] = %hexOf(s.paper)
  j["ink"] = %hexOf(s.ink)
  pretty(j) & "\n"

proc parseScheme*(text: string; s: var SchemeColors; name: var string): string =
  ## (0.99.35) A theme file (`schemeJson`'s) into `s` and `name`: "" when it was one, else what was
  ## wrong with it (`s` then left as it was).
  var j: JsonNode
  try: j = parseJson(text)
  except CatchableError: return "not JSON"
  if j.kind != JObject: return "not a theme: no object"
  var t: SchemeColors
  for (field, c) in [("accent", addr t.accent), ("paper", addr t.paper), ("ink", addr t.ink)]:
    let v = j{field}
    if v == nil or v.kind != JString: return "no \"" & field & "\" colour"
    if not parseHexColor(v.getStr, c[]): return "\"" & field & "\" is not a colour (#RRGGBB)"
  let d = j{"dark"}
  if d != nil and d.kind != JBool: return "\"dark\" is not true or false"
  t.dark = d != nil and d.getBool
  let n = j{"name"}
  name = if n != nil and n.kind == JString: n.getStr else: ""
  s = t
  ""

proc saveScheme*(path: string; s: SchemeColors; name = ""): bool =
  ## (0.99.35) `s` written to `path` as a theme file; false when it could not be.
  try:
    writeWhole(path, schemeJson(s, name))
    true
  except IOError, OSError: false

proc loadScheme*(path: string; s: var SchemeColors): string =
  ## (0.99.35) A theme file read into `s`: "" when it was one, else what was wrong.
  var text: string
  try: text = readFile(path)
  except IOError, OSError: return "cannot be read"
  var name: string
  parseScheme(text, s, name)

var schemeFile: tuple[key: string; open, save: bool; path: string]   # (the theme file asked for)

proc darkOf*(s: SchemeColors): SchemeColors =
  ## (0.99.34) A dark scheme from a light one (or a light from a dark): the window and the text
  ## changing places, deepened or lightened, the highlight lightened (or deepened) until it reads.
  result = s
  result.dark = not s.dark
  let black = color(0, 0, 0)
  let white = color(255, 255, 255)
  if result.dark:
    result.paper = mixColor(s.ink, black, 0.55)
    result.ink = mixColor(s.paper, white, 0.4)
    var k = 0
    while contrastOf(result.accent, result.paper) < 4.5 and k < 12:
      result.accent = mixColor(result.accent, white, 0.12)
      inc k
  else:
    result.paper = mixColor(s.ink, white, 0.7)
    result.ink = mixColor(s.paper, black, 0.6)
    var k = 0
    while contrastOf(result.accent, result.paper) < 4.5 and k < 12:
      result.accent = mixColor(result.accent, black, 0.12)
      inc k

proc schemeEditor*(s: var SchemeColors; key: string; preview = true): bool {.discardable.} =
  ## (0.99.34) Makes a scheme from three colours, as people choose one: wells for the highlight,
  ## the window and the text, a Dark check box (the other made from it, `darkOf`), ready ones to
  ## start from (`SchemeStarts`), how well each reads (4.5 to 1 and more for text: a warning
  ## below), Copy as code (`schemeCode`), and -- `preview` -- a card drawn in it. True when `s`
  ## changed; `schemeOf(s)` is the scheme, for `ui.theme` or `schemePair`. (0.99.35) Save... and
  ## Open...: the scheme kept as a theme file (JSON, `schemeJson`), or one read.
  ##
  ## .. code-block:: nim
  ##   var mine = SchemeStarts[0].light
  ##   if schemeEditor(mine, "colors"): ui.theme = schemeOf(mine)
  withId("schemeEditor:" & key):
    row:
      label "&Highlight:"
      if colorWell(s.accent, key & ":accent", title = "Highlight"): result = true
      label "&Window:"
      if colorWell(s.paper, key & ":paper", title = "Window"): result = true
      label "&Text:"
      if colorWell(s.ink, key & ":ink", title = "Text"): result = true
      if checkbox("&Dark", s.dark):    # (bound to s itself: a copy's place is no id)
        s.dark = not s.dark
        s = darkOf(s)
        result = true
    row:
      for i, st in SchemeStarts:
        let pick = if s.dark: st.dark else: st.light
        let r = place(dp(28), dp(28))
        let id = idOfLabel("schemestart:", st.name)
        var hit = interact(id, r)
        spaceKey(id, hit)
        if hit.focused: ui.takesEnter = true     # (as a button: a default button leaves Enter to it)
        if hit.focused and keyHit(KeyEnter): hit.clicked = true
        let half = rect(r.x, r.y, r.w, r.h div 2)
        if glassLook():
          roundRect(r, float(r.h) / 2, pick.paper)
          roundRect(inset(r, dp(6)), float(r.h) / 2 - float(dp(6)), pick.accent)
        else:
          fill(r, pick.paper)
          fill(rect(half.x, half.y + half.h, half.w, r.h - half.h), pick.accent)
          box(r, th.frame)
        if pick.accent == s.accent and pick.paper == s.paper and pick.ink == s.ink:
          box(inset(r, -2), th.select, 2)
        elif hit.showsHover: box(inset(r, -1), th.frame)
        if hit.focused and not ui.touch: focusDots(inset(r, -3))
        tooltip(st.name)
        if accessOn: accessNode(arButton, st.name, id = id, r = r)
        if hit.clicked:
          s = pick
          result = true
    # (how well each reads: text on the window, the highlight on it, text on the highlight)
    let t = schemeOf(s)
    proc ratio(a, b: Color; want: float): tuple[text: string; ok: bool] =
      let k = contrastOf(a, b)
      (formatFloat(k, ffDecimal, 1) & ":1", k >= want)
    let reads = [("Text", ratio(s.ink, s.paper, 4.5)), ("Highlight", ratio(s.accent, s.paper, 3.0)),
                 ("On the highlight", ratio(t.selectText, s.accent, 4.5))]
    row:
      for (name, rv) in reads:
        label name & " " & rv.text & (if rv.ok: "" else: "  " & tr("reads poorly")),
              color = if rv.ok: th.gray else: th.bad
      if button("&Copy as code"):
        putClipboardText(schemeCode(s))
        toast(tr("Copied"))
      # (0.99.35: kept as a theme file, or one opened -- JSON, `schemeJson`)
      if button("&Save..."): schemeFile = (key, true, true, schemeFile.path)
      if button("O&pen..."): schemeFile = (key, true, false, schemeFile.path)
    if schemeFile.key == key and schemeFile.open:
      if fileDialog(schemeFile.open, schemeFile.path, if schemeFile.save: fmSave else: fmOpen,
                    ["Theme files (*.json)", "All Files (*.*)"],
                    if schemeFile.save: "Save the scheme" else: "Open a scheme"):
        if schemeFile.save:
          var p = schemeFile.path
          if p.splitFile.ext.len == 0: p.add ".json"
          toast(if saveScheme(p, s): tr("Saved") else: tr("Not saved"))
        else:
          let why = loadScheme(schemeFile.path, s)
          if why.len == 0: result = true
          else: toast(tr("Not a scheme") & ": " & why)
    if preview:
      withTheme(t):
        card "Preview":
          label "A label, and a link below it"
          discard link("A link")
          row:
            discard button("OK", isDefault = true)
            discard button("Cancel")
            discard checkbox("Checked", previewOn)
          row:
            discard edit(previewText, w = dp(160))
            discard radio("One", previewPick, 0)
            discard radio("Two", previewPick, 1)
          progress(0.6)

proc fab*(glyph: string; tip = ""; color = Color()): bool =
  ## The round "floating action button" at the bottom right, over the
  ## content (the main action of a screen: new message, add item). Call it
  ## after the status or navigation bar and before the content.
  let d = if fingers(): dp(56) else: dp(46)
  let r = rect(ui.w - ui.safe.right - d - dp(16), ui.bottom - d - dp(16), d, d)
  # it takes input with the window's widgets (and keeps the mouse from the
  # content under it), but is drawn over them
  let id = idOfLabel("fab:", glyph, tip)
  ui.overlayOwner = true
  var hit = interact(id, r, holdToo = true)
  ui.overlayOwner = false
  if canInput() and ui.overlayNow.w == 0:
    ui.overlayNow = r
    ui.overlayLayerNow = layer()
  spaceKey(id, hit)
  if hit.focused: ui.takesEnter = true     # (as a button: a default button leaves Enter to it)
  if hit.focused and keyHit(KeyEnter): hit.clicked = true
  if tip.len > 0: tooltip(tip)
  pushLayer(LayerDialog)
  defer: popLayer()
  let bg = if color.a == 0: th.select else: color
  disc(float(r.x) + d / 2 + 1, float(r.y) + d / 2 + 3, d / 2, mixColor(th.shadow, th.window, 0.3))
  disc(float(r.x) + d / 2, float(r.y) + d / 2, d / 2,
       if hit.down: mixColor(bg, th.text, 0.3) elif hit.showsHover: mixColor(bg, th.window, 0.15)
       else: bg)
  let st = style(size = 1.5)
  text(r.x + (d - textWidth(glyph, st)) div 2, r.y + (d - lineHeight(st)) div 2, glyph,
       th.selectText, st)
  if hit.focused and not ui.touch: focusDots(inset(r, -3))
  if accessOn: accessNode(arButton, tip, id = id, r = r)
  hit.clicked

# ---- small charts ------------------------------------------------------------------------------

proc drawMeter*(r: Rect; frac: float; color = Color(); id: Id = 0) =
  ## (0.99.32) `meterBar`'s bar in `r`, drawn where you put it (in a row of your own): `id` makes
  ## it glide to `frac` (0 at once).
  if r.w <= 0 or r.h <= 0: return
  let target = if frac != frac: 0.0 else: clamp(frac, 0.0, 1.0)
  let shown = if id != 0: animatedAt(id, target, liveMs(500)) else: target
  let c = if color.a != 0: color else: accentColor()
  if progressStyle.styleOn:
    # (0.99.43: the progress bars' style -- its face the track, its selected the part done)
    let ps = progressStyle
    let rad = styleRadius(ps, r)
    fillPaint(r, rad, ps.face)
    if shown > 0.002:
      let fr = rect(r.x, r.y, max(if rad > 0: r.h else: 1, int(float(r.w) * shown)), r.h)
      if color.a == 0 and ps.selected.color.a != 0: fillPaint(fr, rad, ps.selected)
      else: roundRect(fr, rad, c)
    if ps.border.a != 0: (if rad > 0: roundFrame(r, rad, 1, ps.border) else: box(r, ps.border))
    return
  if not glassLook():
    # (3.1: a sunk box, the part done in the highlight's blocks' color)
    fill(r, ui.theme.field)
    box(r, ui.theme.shadow)
    let w = int(float(r.w - 2) * shown)
    if w > 0: fill(rect(r.x + 1, r.y + 1, w, r.h - 2), c)
    return
  let rad = float(r.h) / 2
  roundRect(r, rad, if flatLook(): flatVeil() else: withAlpha(ui.theme.text, if lumaOfColor(ui.theme.window) < 128: 40 else: 24))
  if shown > 0.002:
    let fr = rect(r.x, r.y, max(r.h, int(float(r.w) * shown)), r.h)
    if glossLook(): roundRectShaded(fr, rad, mixColor(c, color(255, 255, 255), 0.3), mixColor(c, color(0, 0, 0), 0.12))
    else: roundRect(fr, rad, c)

proc sparkline*(values: openArray[float]; w = 0; h = 0; color = Color();
                fillUnder = true) =
  ## A tiny line chart without axes, for a trend next to a number.
  let r = place(if w > 0: w else: dp(90), if h > 0: h else: FontH + dp(4))
  ui.lastId = 0
  ui.lastRect = r
  if values.len < 2: return
  var lo = values[0]
  var hi = values[0]
  for v in values:
    lo = min(lo, v)
    hi = max(hi, v)
  let span = if hi > lo: hi - lo else: 1.0
  let c = if color.a == 0: th.select else: color
  var pts: seq[(float, float)]
  for i, v in values:
    pts.add (float(r.x) + float(r.w - 1) * float(i) / float(values.high),
             float(r.y + r.h - 2) - float(r.h - 4) * (v - lo) / span)
  if fillUnder:
    var area = pts
    area.add (float(r.x + r.w - 1), float(r.y + r.h))
    area.add (float(r.x), float(r.y + r.h))
    polygon(area, mixColor(th.window, c, 0.2))
  for i in 1 ..< pts.len:
    thickLine(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1], max(1.0, float(dp(2)) * 0.75), c)
  disc(pts[^1][0], pts[^1][1], float(dp(2)), c)

var ringText: string

proc progressRing*(value: float; size = 0; color = Color(); showText = true) =
  ## A round progress indicator, `value` from 0.0 to 1.0.
  let d = if size > 0: size else: FontH * 3
  let r = place(d, d)
  ui.lastId = 0
  ui.lastRect = r
  let v = if value.isNaN: 0.0 else: clamp(value, 0.0, 1.0)
  let cx = float(r.x) + d / 2
  let cy = float(r.y) + d / 2
  let width = max(3.0, d / 9)
  let c = if color.a == 0: th.select else: color
  ring(cx, cy, d / 2 - width / 2, width, th.face)
  if v > 0:
    # the arc: along the outer edge, back along the inner one
    let n = max(6, int(72 * v))
    let a1 = -PI / 2 + 2 * PI * v
    var pts: seq[(float, float)]
    for i in 0 .. n:
      let a = -PI / 2 + (a1 + PI / 2) * float(i) / float(n)
      pts.add (cx + d / 2 * cos(a), cy + d / 2 * sin(a))
    for i in countdown(n, 0):
      let a = -PI / 2 + (a1 + PI / 2) * float(i) / float(n)
      pts.add (cx + (d / 2 - width) * cos(a), cy + (d / 2 - width) * sin(a))
    polygon(pts, c)
  if showText:
    ringText.setLen(0)               # (0.99.17: written in place -- made each frame before)
    ringText.addInt int(round(v * 100))
    ringText.add '%'
    let st = style(bold = true, size = max(0.7, d / FontH / 3.2))
    text(int(cx) - textWidth(ringText, st) div 2, int(cy) - lineHeight(st) div 2, ringText, th.text, st)

proc usageBar*(used, total: int64; w = 0; h = 0) =
  ## How full something is (a drive): a bar, red when over 90%.
  let r = place(if w > 0: w else: 0, if h > 0: h else: dp(8), fill = w <= 0)
  ui.lastId = 0
  ui.lastRect = r
  fill(r, th.field)
  box(r, th.shadow)
  if total > 0:
    let k = clamp(used.float / total.float, 0.0, 1.0)
    let c = if k > 0.9: badColor() else: th.select
    fill(rect(r.x + 1, r.y + 1, int(float(r.w - 2) * k), r.h - 2), c)
