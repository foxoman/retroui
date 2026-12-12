## What 0.93 adds: the phone looks' controls drawn with shadows, not lines -- `liftedFace`, a soft
## shadow in one shape (`softRoundRect`), card corners smoothed, a capsule for a line of text, its
## icon and text in from its ends --, the focus ring outside a control, apart from it
## (`focusHalo`); check boxes and radio buttons as big as the letters, their marks coming over a
## short movement; chosen chips in a tint of the accent; the scheme's colors cross-fading when it
## changes (`themeFade`); `inputField`, `codeInput`, `dropZone`; a list scrolling as a drag nears
## its edge, a row picked up by Space and moved by the arrows (said to a screen reader), the drop
## line; what an AI agent may do with a control (`agentConfirm`, `agentSecret`, `agentHidden`).

import std/[strutils, math, json, tables]
import retroui
import retroui/[drive, mobile, extras]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v093", W, H)

proc luma(c: uint32): int = (int((c shr 16) and 255) * 77 + int((c shr 8) and 255) * 151 + int(c and 255) * 28) shr 8

# ---- a soft shadow in one shape ------------------------------------------------------------------

block:
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    softRoundRect(rect(100, 100, 200, 100), 20, 16, color(0, 0, 0))
  run(2)
  check luma(px(200, 150)) < 10, "its middle: the color (" & $luma(px(200, 150)) & ")"
  let edge = luma(px(100, 150))
  check edge > 60 and edge < 200, "at its side: half of it, fading (" & $edge & ")"
  check luma(px(91, 150)) > 230, "past half its blur: none of it (" & $luma(px(91, 150)) & ")"
  check luma(px(96, 150)) < luma(px(93, 150)), "...fading out, not cut"
  check luma(px(104, 104)) > luma(px(110, 150)), "a corner rounder than its side"

# ---- the scheme's colors cross-fade ------------------------------------------------------------

block:
  let m = mixTheme(Classic, Dusk, 0.5)
  check m.window == mixColor(Classic.window, Dusk.window, 0.5), "a mixed scheme: each color half way"
  check mixTheme(Classic, Dusk, 0.0) == Classic and mixTheme(Classic, Dusk, 1.0) == Dusk, "...its ends the schemes"
  var a = Classic
  a.accent = Color()
  var b = Classic
  b.accent = color(200, 0, 0)
  check mixTheme(a, b, 0.3).accent.a == 0 and mixTheme(a, b, 0.7).accent == b.accent,
        "a color left to its default in one: the nearer's"
  var seen: seq[Color]
  view = proc () = seen.add ui.theme.window
  themeFade = 200
  ui.theme = Classic
  run(2)
  fadeToTheme(Dusk)
  seen.setLen(0)
  run(4)
  check seen[0] != Dusk.window, "faded to another scheme: the next frame still the old colors"
  check seen[^1] != Dusk.window and seen[^1] != Classic.window, "...then between them"
  check ui.theme == Dusk, "...the app's scheme the new one between frames"
  check themeFading(), "...on its way"
  run(16)
  check seen[^1] == Dusk.window and not themeFading(), "after the fade: the new scheme"
  ui.theme = Classic
  seen.setLen(0)
  run(1)
  check seen[0] == Classic.window, "ui.theme set by itself: at once"
  fadeToTheme(Dusk)
  run(2)
  ui.theme = Classic
  seen.setLen(0)
  run(2)
  check seen[^1] == Classic.window and not themeFading(), "...and it ends a fade on its way"
  themeFade = 0
  fadeToTheme(Dusk)
  seen.setLen(0)
  run(1)
  check seen[0] == Dusk.window, "themeFade 0: at once"
  smoothScrolling = false
  themeFade = 200
  fadeToTheme(Classic)
  seen.setLen(0)
  run(1)
  check seen[0] == Classic.window, "less movement asked: at once"
  smoothScrolling = true
  themeFade = 0
  ui.theme = Classic

# ---- shapes, edges, focus, motion (`MobileStyle`) ----------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  let ctl = rect(0, 0, 200, CtrlH)
  check glassRadius(ctl) == float(CtrlH) / 2, "Glass: a control a capsule"
  check glassRadius(rect(0, 0, 300, 200)) == float(dp(18)), "...a card 18 design pixels"
  var ms = MobileStyle(corner: 6, cardCorner: -1)
  withMobileStyle(ms):
    check glassRadius(ctl) == dpf(6), "MobileStyle.corner: a control's own"
    check glassRadius(rect(0, 0, 300, 200)) == 0, "MobileStyle.cardCorner < 0: square"
  let (rr, sm) = smoothShape(rect(0, 0, 300, 200), 18)
  check sm and abs(rr - 18 * 1.6) < 0.01, "a card's corner smoothed into its sides (" & $rr & ")"
  check not smoothShape(ctl, glassRadius(ctl)).smooth, "a capsule's ends round"
  ms = MobileStyle(smoothing: -1)
  withMobileStyle(ms):
    check not smoothShape(rect(0, 0, 300, 200), 18).smooth, "MobileStyle.smoothing < 0: a circle's arc"
  check motionMs() == 140, "a control's change: 140 ms"
  ms = MobileStyle(motion: -1)
  withMobileStyle(ms): check motionMs() == 0, "MobileStyle.motion < 0: at once"
  smoothScrolling = false
  check motionMs() == 0, "less movement asked: at once"
  smoothScrolling = true
  check checkSize() >= dp(13), "a check box as big as the letters, 13 at the least"
  check lookGap() == dp(6), "a field's label, box and caption 6 apart"
  uiLook = lookGloss
  check glassRadius(ctl) == min(float(CtrlH) / 2, float(dp(6))), "Gloss keeps its rounded rectangle"
  check not smoothShape(rect(0, 0, 300, 200), 18).smooth, "...and its arcs"
  uiLook = lookClassic
  check checkSize() == dp(13), "3.1: its 13-pixel box"
  check textInset(rect(0, 0, 200, EditH)) == 3, "...its text 3 pixels in"
  uiLook = lookGlass
  let fr = rect(0, 0, 300, EditH)
  check textInset(fr) >= EditH div 3, "Glass: a line's text a third of its height in"
  check capPad(fr) == max(dp(3), (EditH - FontH) div 2), "...its icon in the middle of its round end"
  for sc in [GlassLight, GlassDark, Dusk, Classic, HarmonyLight]:
    ui.theme = sc
    let t = readableAccent(sc.window)
    check contrastOf(t, sc.window) >= 4.45, "the accent as words on " & $sc.window & ": " &
          $contrastOf(t, sc.window).round(2) & " to 1"
    let q = quietInk()
    check contrastOf(q, sc.window) >= 4.45 and q != sc.text, "a caption quieter, still 4.5 to 1 (" &
          $contrastOf(q, sc.window).round(2) & ")"
  ui.theme = GlassLight
  # (the window's ring not drawn over a control's own)
  view = proc () =
    discard button("One")
    discard button("Two")
  run(2)
  key(KeyTab)
  run(3)
  check ringDrawn == ui.frameNo or ringDrawn == ui.frameNo - 1, "Tab to a button: its own ring, the window's not over it"
  uiLook = lookClassic
  ui.theme = Classic

# ---- check boxes and radios, their marks coming ------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var on = false
  var r: Rect
  view = proc () =
    checkbox("Remember me", on)
    r = ui.lastRect
  run(2)
  check r.h >= checkSize(), "a check box's row as tall as its box"
  click(r, 4)
  check on, "clicked: on"
  # (its mark half way through, drawn: the highlight in its middle)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    checkbox(rect(20, 20, 40, 40), true, false, true, mark = 0.5)
  run(1)
  let mid = px(40, 40)
  check mid != 0xFFFFFF'u32, "its mark half way: the highlight growing in it"
  uiLook = lookClassic
  ui.theme = Classic

# ---- inputField, codeInput -------------------------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var mail = ""
  var pw = "abc"
  var r, pr: Rect
  var changed = false
  view = proc () =
    if inputField("Email", mail, caption = "We never share it", icon = nfEnvelope,
                  error = (if mail.len > 0 and '@' notin mail: "Add an @" else: "")): changed = true
    r = ui.lastRect
    inputField("Password", pw, password = true)
    pr = ui.lastRect
  run(2)
  check r.h > EditH, "a field with its label and caption: taller than its box"
  click(rect(r.x, r.y + r.h div 2 - 4, r.w, 8), r.w div 2)
  typeText("me")
  run(2)
  check mail == "me" and changed, "typed into it: " & mail
  # (the eye at the end of the password's box)
  click(rect(pr.x + pr.w - EditH, pr.y + pr.h - EditH, EditH, EditH), EditH div 2)
  run(1)
  check pw == "abc", "the eye pressed: the password kept"
  var code = ""
  var cr: Rect
  var got = false
  view = proc () =
    if codeInput(code, 6): got = true
    cr = ui.lastRect
  run(2)
  click(cr, 6)
  typeText("12a34")
  run(2)
  check code == "1234" and got, "a code typed: digits only (" & code & ")"
  key(KeyBackspace)
  run(2)
  check code == "123", "Backspace: the last one out"
  putClipboardText("987654321")
  key(KeyV, {CtrlPressed})
  run(2)
  check code == "987654", "pasted: as many as it has boxes (" & code & ")"
  uiLook = lookClassic
  ui.theme = Classic

# ---- dropZone, a drag near an area's edge --------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var zr: Rect
  var ev: DropZone
  var start = false
  var browsed, overSeen = false
  view = proc () =
    ev = dropZone(hint = "PNG or JPG")
    if ev.browse: browsed = true
    if ev.over: overSeen = true
    zr = ui.lastRect
    if start:
      startDrag("files", ["/tmp/a.png"], "a.png")
      start = false
  run(2)
  click(zr, zr.w div 2)
  check browsed, "clicked: browse"
  # (a drag of the app's own, over it and let go)
  down(zr.x + 4, zr.y - 40)
  start = true
  run(1)
  for k in 0 .. 4:
    move(zr.x + zr.w div 2, zr.y - 40 + k * 20)
    run(1)
  move(zr.x + zr.w div 2, zr.y + zr.h div 2)
  run(1)
  check ev.over or overSeen, "a drag over it: over"
  up(zr.x + zr.w div 2, zr.y + zr.h div 2)
  var files: seq[string]
  view = proc () =
    ev = dropZone(hint = "PNG or JPG")
    if ev.files.len > 0: files = ev.files
  run(2)
  check files == @["/tmp/a.png"], "let go on it: its files"
  # (a scrolling area under a drag near its foot scrolls)
  var dragOn = false
  var line0 = 0
  view = proc () =
    if dragOn:
      startDrag("x", ["1"], "one")
      dragOn = false
    beginScroll(200, "edge")
    for i in 0 ..< 40:
      label("Line " & $i)
      if i == 0: line0 = ui.lastRect.y
    endScroll()
  run(2)
  let before = line0
  down(60, 30)
  dragOn = true
  run(1)
  move(60, 30 + 195)
  run(6)
  check line0 < before, "a drag near an area's foot: it scrolls (its first line " & $before & " -> " &
        $line0 & ")"
  up(60, 225)
  run(2)
  uiLook = lookClassic
  ui.theme = Classic

# ---- a row picked up by Space, moved by the arrows ------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  setControlSizes(csTouch)
  var items = @["Alpha", "Beta", "Gamma"]
  var said: seq[string]
  accessRelays.announce = proc (t: string) = said.add t
  accessKeep = true
  var rows: seq[Rect]
  view = proc () =
    rows.setLen(0)
    editTableGroup("List", true):
      for i, t in items:
        let e = editRow(t, i, deletable = false)
        rows.add ui.lastRect
        if e.kind == reMove:
          let x = items[e.index]
          items.delete(e.index)
          items.insert(x, e.to)
  run(3)
  click(rows[0], rows[0].w div 3)
  run(1)
  key(KeySpace)
  run(1)
  key(KeyDown)
  run(1)
  key(KeyDown)
  run(1)
  key(KeySpace)
  run(2)
  check items == @["Beta", "Gamma", "Alpha"], "Space, Down, Down, Space: moved two down (" & $items & ")"
  check said.len >= 3 and said[0].startsWith("Picked up Alpha") and said[^1].startsWith("Dropped Alpha"),
        "...each step said: " & $said
  # (Esc: put back)
  click(rows[0], rows[0].w div 3)
  key(KeySpace)
  run(1)
  key(KeyDown)
  run(1)
  key(KeyEsc)
  run(2)
  check items == @["Beta", "Gamma", "Alpha"], "picked up, moved, Esc: where it was"
  check said[^1].startsWith("Moved Beta back"), "...said: " & said[^1]
  accessRelays.announce = nil
  setControlSizes(csDesktop)
  uiLook = lookClassic
  ui.theme = Classic

# ---- what an agent may do with a control ------------------------------------------------------

block:
  accessKeep = true
  var deleted = 0
  var byAgentSeen = false
  var note = "private"
  var code = "1234"
  view = proc () =
    agentConfirm("Deletes the message")
    if button("Delete"):
      inc deleted
      if byAgent(): byAgentSeen = true
    discard button("Archive")
    agentSecret()
    edit(code)
    agentHidden:
      label "Recovery codes"
      edit(note)
  run(3)
  var conf, sec, hid = 0
  for i, n in accessLast:
    let m = agentMarksLast.getOrDefault(n.id)
    if m.confirm == "Deletes the message": inc conf
    if m.secret: inc sec
    if m.hidden: inc hid
  check conf == 1, "agentConfirm: the next control marked"
  check sec == 1, "agentSecret: the next control's value kept from agents"
  check hid >= 2, "agentHidden: what it draws hidden"
  var answers: seq[JsonNode]
  driveAsk("""{"cmd":"press","name":"Delete"}""", proc (a: string) = answers.add parseJson(a))
  run(8)
  check answers.len == 1 and not answers[0]{"ok"}.getBool and "needs the person" in answers[0]{"error"}.getStr,
        "an agent's press on it, no one to ask: refused -- " & $answers[0]{"error"}
  check deleted == 0, "...nothing deleted"
  driveAsk("""{"cmd":"press","name":"Archive"}""", proc (a: string) = answers.add parseJson(a))
  run(8)
  check answers.len == 2 and answers[1]{"ok"}.getBool, "a control not marked: pressed"
  var asked = ""
  agentAllow = proc (what: string; answer: proc (allowed: bool) {.closure.}) =
    asked = what
    answer(true)
  driveAsk("""{"cmd":"press","name":"Delete"}""", proc (a: string) = answers.add parseJson(a))
  run(10)
  check asked == "Deletes the message", "the app asked its user: " & asked
  check answers.len == 3 and answers[2]{"ok"}.getBool and deleted == 1, "...allowed: done"
  check byAgentSeen, "byAgent: the change came from the agent"
  agentAllow = proc (what: string; answer: proc (allowed: bool) {.closure.}) = answer(false)
  driveAsk("""{"cmd":"press","name":"Delete"}""", proc (a: string) = answers.add parseJson(a))
  run(10)
  check answers.len == 4 and not answers[3]{"ok"}.getBool and deleted == 1, "...not allowed: not done"
  agentAllow = nil
  driveAsk("""{"cmd":"tree"}""", proc (a: string) = answers.add parseJson(a))
  run(6)
  var names: seq[string]
  var secretSeen = false
  var codeShown = false
  for n in answers[^1]{"nodes"}.getElems:
    names.add n{"name"}.getStr
    if n{"secret"}.getBool: secretSeen = true
    if n{"value"}.getStr == "1234": codeShown = true
  check "Recovery codes" notin names, "the tree an agent gets: the hidden part not in it"
  check secretSeen and not codeShown, "...the secret field's value not in it"
  check not byAgent(), "after the agent's command: byAgent false"

echo "test_v093: ", passed, " checks passed"
