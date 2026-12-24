## What `retrokit check` sees of an app as it runs (0.99.48): the app built with `-d:retroCheck
## -d:retroInkCheck`, started in a window kept in memory (`RETRO_SNAPSHOT`) as a desktop's, a
## phone's, in the dark -- and its last frame looked at: a control no screen reader can name, words
## that do not read on what they lie on, words cut in a control too narrow for them, a control too
## small for a finger. Each a line of `RETRO_CHECK`'s file: the kind, where, what.
##
## An app's own test can ask the same of a frame it drew: `checkShown(nodes, picture)`.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables]
import core, gfx
when defined(retroInkCheck): from widgets import contrastOf
import uirelays/[access, coords]

type ShownFault* = object
  kind*: string       ## "no name", "hard to read", "words cut", "small"
  r*: Rect            ## Where, in the window's own pixels.
  what*: string       ## What is wrong with what.

const
  pressed = {arButton, arToggleButton, arCheckBox, arRadioButton, arTab, arMenuItem, arLink}
  filled = {arTextField, arTextArea, arPasswordField, arComboBox, arSlider, arSpinButton}
  Reads = 3.0                 # (WCAG's least, for large words and pictures; the kit's own test holds to it)
  Finger = 24                 # (WCAG 2.2's least: 24 by 24)

proc plainWords(s: string): string =
  ## (a label without its & and its pictures' letters)
  s.replace("&", "").strip

proc nodeWords(r: AccessRole): string =
  case r
  of arToggleButton: "a toggle"
  of arCheckBox: "a check box"
  of arRadioButton: "a radio button"
  of arTextField, arTextArea: "a text box"
  of arPasswordField: "a password box"
  of arComboBox: "a drop-down list"
  of arSlider: "a slider"
  of arSpinButton: "a number box"
  of arTab: "a tab"
  of arMenuItem: "a menu's item"
  of arLink: "a link"
  else: "a button"

proc faceOf(p: Bitmap; r: Rect; ink: Color): tuple[face: Color; inked: bool] =
  ## (what most of `r` is, and whether any of it is near `ink`: words under a menu are not there)
  var seen: CountTable[uint32]
  for y in countup(r.y, r.y + r.h - 1, max(1, r.h div 16)):
    for x in countup(r.x, r.x + r.w - 1, max(1, r.w div 160)):
      let v = p.px[y * p.w + x]
      seen.inc(v and 0xF8F8F8'u32)
      let d = abs(int(v shr 16 and 255) - int(ink.r)) + abs(int(v shr 8 and 255) - int(ink.g)) +
              abs(int(v and 255) - int(ink.b))
      if d < 60: result.inked = true
  if seen.len > 0:
    let v = seen.largest.key
    result.face = color(uint8(v shr 16), uint8(v shr 8), uint8(v))

proc checkShown*(nodes: openArray[AccessNode]; picture: Bitmap; finger = fingers()): seq[ShownFault] =
  ## What is wrong with the frame just drawn: `nodes` the access tree's, `picture` its pixels
  ## (words measured only in a program built with `-d:retroInkCheck`); `finger`: controls held to a
  ## finger's size too.
  let k = max(1, pxScale)
  var told: seq[string]
  template fault(kd: string; where: Rect; w: string) =
    let key = kd & w
    if key notin told:
      told.add key
      result.add ShownFault(kind: kd, r: where, what: w)
  for n in nodes:
    let r = rect(n.x, n.y, n.w, n.h)
    if n.w <= 0 or n.h <= 0 or (picture != nil and intersect(r, rect(0, 0, picture.w, picture.h)).w <= 0): continue
    if n.role in pressed + filled and n.name.strip.len == 0 and n.help.len == 0:
      fault("no name", r, nodeWords(n.role) & " with no name" &
            (if n.value.len > 0: " (" & n.value.substr(0, 30) & ")" else: "") & ": " &
            (if n.role in filled: "a label before it, or accessName \"...\"" else: "words, a tip, or accessName \"...\""))
    if finger and n.role in pressed - {arLink, arMenuItem} and asDisabled notin n.states and
       min(n.w, n.h) < Finger * k and picture != nil and n.x >= 0 and n.y >= 0 and n.x + n.w <= picture.w and
       n.y + n.h <= picture.h:
      fault("small", r, nodeWords(n.role) & (if n.name.len > 0: " \"" & plainWords(n.name) & "\"" else: "") & " is " &
            $(n.w div k) & " by " & $(n.h div k) & ": a finger wants " & $Finger & " by " & $Finger & " at least")
  when defined(retroInkCheck):
    proc device(r: Rect): Rect = rect(r.x * k, r.y * k, r.w * k, r.h * k)
    let mirrored = rightToLeft()
    template placed(q: Rect): Rect =
      (if mirrored and picture != nil: rect(picture.w - device(q).x - device(q).w, device(q).y, device(q).w, device(q).h)
       else: device(q))
    for w in wordsSeen:
      let r = placed(w.r)
      let head = plainWords(w.s)
      if head.len < 2: continue
      for n in nodes:
        if n.role notin {arButton, arToggleButton, arTab, arCheckBox, arRadioButton}: continue
        let mid = r.y + r.h div 2
        let across = r.x + r.w div 2
        if mid < n.y or mid >= n.y + n.h or across < n.x or across >= n.x + n.w: continue
        let whole = plainWords(n.name)
        if head.endsWith("\u2026") and whole.startsWith(head[0 ..< head.len - 3].strip) and whole != head:
          fault("words cut", rect(n.x, n.y, n.w, n.h), "\"" & whole & "\" shows as \"" & head & "\"")
        elif whole == head and r.w > n.w + 1:
          fault("words cut", rect(n.x, n.y, n.w, n.h), "\"" & whole & "\" is " & $((r.w - n.w) div k) &
                " pixels too long for its " & nodeWords(n.role)[2 .. ^1])
        break
    if picture != nil:
      for l in inkSeen:
        let r = intersect(placed(l.r), rect(0, 0, picture.w, picture.h))
        let words = plainWords(l.s)
        if words.len < 2 or r.w < 4 or r.h < 4 or l.c.a < 200: continue
        var off = false                      # (a control that can't be used now is faint on purpose)
        for n in nodes:
          if asDisabled in n.states and r.x + r.w div 2 >= n.x and r.x + r.w div 2 < n.x + n.w and
             r.y + r.h div 2 >= n.y and r.y + r.h div 2 < n.y + n.h: off = true
        if off: continue
        let (face, inked) = faceOf(picture, r, l.c)
        if not inked: continue
        let c = contrastOf(color(l.c.r, l.c.g, l.c.b), face)
        if c < Reads:
          fault("hard to read", r, "\"" & words.substr(0, 40) & "\" stands off its ground " &
                formatFloat(c, ffDecimal, 1) & " to 1: " & $Reads.int & " at least, 4.5 for small words")

when defined(retroCheck):
  import std/os
  import drive

  let checkFile = getEnv("RETRO_CHECK")
  if checkFile.len > 0 and getEnv("RETRO_SNAPSHOT").len > 0:
    snapshotSeen = proc (picture: Bitmap; nodes: openArray[AccessNode]) {.nimcall.} =
      var text = ""
      for f in checkShown(nodes, picture):
        text.add f.kind & "\t" & $f.r.x & "," & $f.r.y & "\t" & f.what.replace('\n', ' ').replace('\t', ' ') & "\n"
      try: writeFile(getEnv("RETRO_CHECK"), text & "checked\n")
      except IOError, OSError: discard
    when defined(retroInkCheck):
      beginFrameHooks.add proc () =
        inkSeen.setLen 0
        wordsSeen.setLen 0
