## A code editor: `codeEdit(source)` -- the text in a monospaced font with
## its line numbers, the language's colors (Nim, Python, C and its kin,
## JSON, shell), indentation kept on Enter and made by Tab, comments by
## Ctrl+/, its own undo, and what `find` names shown and found (F3).
##
## .. code-block:: nim
##   var src = "proc hello() =\n  echo \"Hello\"\n"
##   var needle = ""
##   app "Script", 520, 360:
##     row([60, -1]):
##       label "&Find:"
##       edit needle
##     if codeEdit(src, lines = -1, lang = clNim, find = needle): saved = false
##
## Keys: the arrows (with Shift: a selection; with Ctrl: by words), Home
## (the line's first letter, then its start), End, Page Up and Down,
## Ctrl+Home and End; Enter (the line's indentation kept, one more after
## ":" or "{"), Tab and Shift+Tab (the lines selected moved in and out),
## Ctrl+/ (comment or uncomment them), Ctrl+A, C, X, V, Z and Y (Shift+Z),
## F3 and Shift+F3 (the next and the last `find`). A double click picks a
## word; the wheel and the scroll bars scroll.
##
## (0.99.35) `server`: a language server's (`retroui/lspclient`, `startLanguageServer`) -- the
## text sent to it as it changes, what it finds wrong a wavy line under the letters (red, amber,
## blue), its message where the mouse rests on it; Ctrl+Space (and a ".") its list of what can be
## typed there (Up, Down, Enter or Tab, Esc; a click), the word under a resting mouse explained.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables]
import gfx, core, widgets, lspclient
import uirelays/[input, access]
from std/unicode import runeLen
export lspclient

template th: untyped = ui.theme

type
  CodeLang* = enum
    ## How the code is colored.
    clNone = "Text"
    clNim = "Nim"
    clPython = "Python"
    clC = "C"            ## C, C++, Java, JavaScript, Go, Rust, Swift: // and /* */
    clJson = "JSON"
    clShell = "Shell"

  TokKind = enum tkText, tkKeyword, tkType, tkString, tkComment, tkNumber, tkPragma
  CodeWord* = enum
    ## (0.99.60) The kinds of word a code box colours (`codeColors`), in `TokKind`'s order.
    cwKeyword, cwType, cwString, cwComment, cwNumber, cwPragma

  CodeMemo = object
    undo, redo: seq[tuple[s: string; caret: int]]
    lastEdit: int
    dragging: bool

var codeColors*: array[CodeWord, Color]
  ## (0.99.60) The colours of code, every code box's: `codeColors[cwComment] = color(120, 130, 140)`, set once beside the
  ## app's theme. One left out (alpha 0) is the kit's own, fitted to a light or a dark field.

const
  nimWords = ["addr", "and", "as", "asm", "bind", "block", "break", "case", "cast",
              "concept", "const", "continue", "converter", "defer", "discard", "distinct",
              "div", "do", "elif", "else", "end", "enum", "except", "export", "finally",
              "for", "from", "func", "if", "import", "in", "include", "interface", "is",
              "isnot", "iterator", "let", "macro", "method", "mixin", "mod", "nil", "not",
              "notin", "object", "of", "or", "out", "proc", "ptr", "raise", "ref", "return",
              "shl", "shr", "static", "template", "try", "tuple", "type", "using", "var",
              "when", "while", "xor", "yield", "true", "false", "result"]
  pyWords = ["and", "as", "assert", "async", "await", "break", "class", "continue", "def",
             "del", "elif", "else", "except", "finally", "for", "from", "global", "if",
             "import", "in", "is", "lambda", "nonlocal", "not", "or", "pass", "raise",
             "return", "try", "while", "with", "yield", "True", "False", "None", "self"]
  cWords = ["auto", "break", "case", "catch", "char", "class", "const", "continue",
            "default", "delete", "do", "double", "else", "enum", "extern", "false", "float",
            "for", "func", "function", "go", "if", "import", "int", "interface", "let",
            "long", "new", "null", "nullptr", "package", "private", "protected", "public",
            "return", "short", "signed", "static", "struct", "switch", "this", "throw",
            "true", "try", "typedef", "union", "unsigned", "var", "void", "volatile",
            "while", "fn", "impl", "mut", "pub", "use", "match", "const", "export"]
  shWords = ["if", "then", "else", "elif", "fi", "for", "while", "do", "done", "case",
             "esac", "in", "function", "return", "export", "local", "echo", "exit", "set"]

var memos: Table[Id, CodeMemo]

type LspView = object
  ## (0.99.35: an editor's side of its language server)
  dirty: bool                  # the text changed, not sent yet
  changedAt: int
  open: bool                   # the completion list shown
  asked, wordAt: int           # where it was asked for; the word's start then
  sel, top: int
  shown: seq[int]              # the offers that start with the word typed
  popup: Rect                  # where the list was drawn
  mx, my, restSince, hoverAsked: int
var lspViews: Table[Id, LspView]

proc wordStart(s: string; p: int): int =
  ## (where the word that ends at `p` starts)
  result = p
  while result > 0 and s[result - 1] in IdentChars: dec result

proc isWord(lang: CodeLang; line: string; i, j: int): bool =
  ## (`line[i ..< j]` one of the language's words: compared in place -- 0.99.27, the list was
  ## copied for each line and each word cut out of it, every frame)
  template look(list: openArray[string]) =
    for w in list:
      if w.len == j - i and line.continuesWith(w, i): return true
  case lang
  of clNim: look(nimWords)
  of clPython: look(pyWords)
  of clC: look(cWords)
  of clShell: look(shWords)
  of clJson: look(["true", "false", "null"])
  of clNone: discard

proc lineComment(lang: CodeLang): string =
  case lang
  of clNim, clPython, clShell: "#"
  of clC: "//"
  else: ""

proc tokens(line: string; lang: CodeLang; inBlock: var bool):
    seq[tuple[a, b: int; k: TokKind]] =
  ## The colored parts of `line` (`inBlock`: a block comment or a long
  ## string goes on from the line before, and on to the next).
  if lang == clNone: return
  var i = 0
  let n = line.len
  template add(a0, b0: int; k0: TokKind) = result.add (a0, b0, k0)
  if inBlock:
    let close = case lang
                of clNim: (if line.find("\"\"\"") >= 0: "\"\"\"" else: "]#")
                of clPython: "\"\"\""
                of clC: "*/"
                else: ""
    let e = if close.len > 0: line.find(close) else: -1
    if e < 0:
      add(0, n, (if close == "\"\"\"": tkString else: tkComment))
      return
    add(0, e + close.len, (if close == "\"\"\"": tkString else: tkComment))
    i = e + close.len
    inBlock = false
  while i < n:
    let c = line[i]
    if lang == clNim and line.continuesWith("#[", i):
      let e = line.find("]#", i + 2)
      if e < 0:
        add(i, n, tkComment); inBlock = true; return
      add(i, e + 2, tkComment); i = e + 2; continue
    if lang == clC and line.continuesWith("/*", i):
      let e = line.find("*/", i + 2)
      if e < 0:
        add(i, n, tkComment); inBlock = true; return
      add(i, e + 2, tkComment); i = e + 2; continue
    let lc = lineComment(lang)
    if lc.len > 0 and line.continuesWith(lc, i):
      add(i, n, tkComment); return
    if lang in {clNim, clPython} and line.continuesWith("\"\"\"", i):
      let e = line.find("\"\"\"", i + 3)
      if e < 0:
        add(i, n, tkString); inBlock = true; return
      add(i, e + 3, tkString); i = e + 3; continue
    if lang == clNim and line.continuesWith("{.", i):
      let e = line.find(".}", i + 2)
      let b = if e < 0: n else: e + 2
      add(i, b, tkPragma); i = b; continue
    if c == '"' or (c == '\'' and lang != clNim) or (c == '\'' and i + 2 < n and line[i + 2] == '\''):
      var j = i + 1
      while j < n and line[j] != c:
        if line[j] == '\\': inc j
        inc j
      let b = min(n, j + 1)
      add(i, b, tkString); i = b; continue
    if c.isDigit and (i == 0 or line[i - 1] notin IdentChars):
      var j = i
      while j < n and (line[j] in HexDigits + {'x', 'X', '_', '.', '\''} or
                       line[j] in {'u', 'i', 'f'} and j > i): inc j
      add(i, j, tkNumber); i = j; continue
    if c in IdentStartChars:
      var j = i
      while j < n and line[j] in IdentChars: inc j
      if isWord(lang, line, i, j): add(i, j, tkKeyword)
      elif lang in {clNim, clC} and line[i].isUpperAscii: add(i, j, tkType)
      i = j
      continue
    inc i

proc tokColor(k: TokKind; dark: bool): Color =
  if k != tkText and codeColors[CodeWord(ord(k) - 1)].a != 0: return codeColors[CodeWord(ord(k) - 1)]
  if dark:
    case k
    of tkKeyword: color(110, 170, 255)
    of tkType: color(80, 200, 190)
    of tkString: color(230, 160, 110)
    of tkComment: color(120, 180, 110)
    of tkNumber: color(200, 150, 240)
    of tkPragma: color(150, 150, 150)
    of tkText: th.fieldText
  else:
    case k
    of tkKeyword: color(0, 0, 160)
    of tkType: color(0, 120, 120)
    of tkString: color(160, 0, 0)
    of tkComment: color(0, 128, 0)
    of tkNumber: color(128, 0, 128)
    of tkPragma: color(110, 110, 110)
    of tkText: th.fieldText

proc lineStarts(s: string): seq[int] =
  result = newSeqOfCap[int](s.count('\n') + 1)       # (0.99.27: made once, not grown)
  result.add 0
  for i, c in s:
    if c == '\n': result.add i + 1

proc lineOfPos(starts: seq[int]; p: int): int =
  var lo = 0
  var hi = starts.high
  while lo < hi:
    let m = (lo + hi + 1) div 2
    if starts[m] <= p: lo = m else: hi = m - 1
  lo

proc lineText(s: string; starts: seq[int]; k: int): string =
  let a = starts[k]
  let b = if k < starts.high: starts[k + 1] - 1 else: s.len
  s[a ..< b]

proc indentOf(line: string): int =
  while result < line.len and line[result] == ' ': inc result

type CodeLayout = object
  ## (0.99.27) an editor's text as last drawn and its lines' colored parts
  text: string
  lang: CodeLang
  toks: seq[seq[tuple[a, b: int; k: TokKind]]]

var
  layouts: Table[Id, CodeLayout]
  lnBuf, pieceBuf, numBuf: string    # (a line, a part of it, a line's number: written in place)

proc addPart(d: var string; s: string; a, b: int) =
  ## (`s[a ..< b]` added to `d`: nothing made once `d` has the room)
  if b <= a: return
  let at = d.len
  d.setLen(at + b - a)
  copyMem(addr d[at], unsafeAddr s[a], b - a)

proc layoutOf(id: Id; s: string; starts: seq[int]; lang: CodeLang): ptr CodeLayout =
  ## (0.99.27: the lines' parts found again only when the text changes -- each frame every line
  ## above the view was gone through for a comment going on, the ones in view cut into words: 66
  ## allocations a frame for a short text, more the further down it is scrolled)
  result = addr layouts.mgetOrPut(id, CodeLayout())
  if result.text == s and result.lang == lang and result.toks.len == starts.len: return
  result.text = s
  result.lang = lang
  result.toks.setLen(starts.len)
  var inBlock = false
  for k in 0 ..< starts.len:
    if lang == clNone: result.toks[k].setLen(0)
    else: result.toks[k] = tokens(lineText(s, starts, k), lang, inBlock)

var caretMoved: Table[Id, int]   # (when each editor's caret last moved: it blinks a while from there)

proc codeEdit*(s: var string; lines = 12; lang = clNim; w = 0; readOnly = false;
               lineNumbers = true; find = ""; tabSize = 2;
               server: LanguageServer = nil): bool {.discardable.} =
  ## A code editor bound to `s` (see the module's notes), `lines` lines
  ## high (-1: the height left); true when the text changed. `server` (0.99.35): a language
  ## server's diagnostics, completion and hover (the module's notes).
  let mono = TextStyle(mono: true)
  let lh = FontH
  let h = if lines < 0: fillH() else: lines * lh + 6
  let r = place(if w > 0: w else: 0, h, fill = w <= 0)
  let id = idOf(s, "code")
  var st = state(id)
  var memo = memos.getOrDefault(id)
  let dark = themeIsDark(ui.theme)
  let hit = interact(id, r)
  let kb = ui.nextKeyboard
  ui.nextKeyboard.set = false
  if hit.focused:
    ui.editsText = true                   # (a caret in it: the arrows are its own)
    ui.takesText = true                   # (0.99.50: a phone's keyboard comes up for it)
    ui.takesEnter = true
    ui.keyboard = if kb.set: kb.kind else: kbCode
  var starts = lineStarts(s)
  if not caretMoved.hasKey(id): caretMoved[id] = ui.now
  let cw = max(1, textWidth("M", mono))
  let gutter = if lineNumbers: textWidth($starts.len, mono) + dp(12) else: dp(4)
  let sb = SbW
  let inner = rect(r.x + 2, r.y + 2, r.w - 4 - sb, r.h - 4)
  let textX = inner.x + gutter
  let viewW = max(1, inner.w - gutter - dp(4))
  let visLines = max(1, inner.h div lh)
  var changed = false
  var moved = false
  st.caret = clamp(st.caret, 0, s.len)
  st.anchor = clamp(st.anchor, 0, s.len)
  # (0.99.35: a language server's answers taken in; the text sent the first frame)
  var lv: LspView
  if server != nil:
    pollServer(server)
    if id notin lspViews:
      lspViews[id] = LspView(dirty: true, asked: -1, hoverAsked: -1)
    lv = move(lspViews[id])
  let lspRowH = lh + dp(2)
  # (0.99.60: code reads left to right in every interface, the mouse in it too -- its words, each drawn in its color, came
  # one before the other right to left; the scroll bar stays on the interface's side)
  beginKeepSides(inner)
  let onPopup = server != nil and lv.open and lv.popup.w > 0 and mouseIn(lv.popup)

  template caretLine(): int = lineOfPos(starts, st.caret)
  template xOfPos(p: int): int =
    (let k = lineOfPos(starts, p); textWidth(s[starts[k] ..< p], mono))
  template posAt(mx, my: int): int =
    (block:
      let k = clamp((my - inner.y + st.scrollY) div lh, 0, starts.high)
      let ln = lineText(s, starts, k)
      let want = mx - textX + st.scrollX
      var c = 0
      while c < ln.len and textWidth(ln[0 ..< c + 1], mono) - cw div 2 < want: inc c
      starts[k] + c)
  template keep(): untyped =
    if memo.undo.len == 0 or ui.now - memo.lastEdit > 1000:
      memo.undo.add (s, st.caret)
      if memo.undo.len > 200: memo.undo.delete(0)
    memo.redo.setLen(0)
    memo.lastEdit = ui.now
  template replaceRange(a, b: int; t: string) =
    if not readOnly:
      keep()
      s = s[0 ..< a] & t & s[b .. ^1]
      st.caret = a + t.len
      st.anchor = st.caret
      starts = lineStarts(s)
      changed = true
      moved = true
  template replaceSel(t: string) =
    replaceRange(min(st.caret, st.anchor), max(st.caret, st.anchor), t)
  template moveTo(p: int; sel: bool) =
    st.caret = clamp(p, 0, s.len)
    if not sel: st.anchor = st.caret
    moved = true
  template selLines(): (int, int) =
    (lineOfPos(starts, min(st.caret, st.anchor)),
     lineOfPos(starts, max(st.caret, max(st.anchor - 1, min(st.caret, st.anchor)))))
  template eachLine(k0, k1: int; body: untyped) =
    # (each line from k0 to k1 changed by `body` on `ln`; the selection kept
    # over them)
    if not readOnly:
      keep()
      var outL: seq[string]
      for k in 0 .. starts.high:
        var ln {.inject.} = lineText(s, starts, k)
        if k in k0 .. k1: body
        outL.add ln
      s = outL.join("\n")
      starts = lineStarts(s)
      st.anchor = starts[k0]
      st.caret = if k1 < starts.high: starts[k1 + 1] - 1 else: s.len
      changed = true
      moved = true

  # the mouse (a click on the completion list: that offer)
  var pickItem = -1
  if onPopup and ui.pressed:
    let i = lv.top + (ui.my - lv.popup.y) div lspRowH
    if i in 0 ..< lv.shown.len: pickItem = i
  if onPopup: discard
  elif hit.down or (ui.active == id and ui.mouseDown):
    if ui.pressed and mouseIn(inner):
      ui.focus = id
      let p = posAt(ui.mx, ui.my)
      if ui.clicks >= 2:
        var a = p
        var b = p
        while a > 0 and s[a - 1] in IdentChars: dec a
        while b < s.len and s[b] in IdentChars: inc b
        st.anchor = a
        st.caret = b
      else:
        moveTo(p, ShiftPressed in ui.mods)
      memo.dragging = true
    elif memo.dragging and ui.mouseDown:
      moveTo(posAt(ui.mx, ui.my), true)
  if not ui.mouseDown: memo.dragging = false

  # the keys
  let focused = ui.focus == id
  # (the completion list's keys first: Up, Down, Enter or Tab, Esc)
  if server != nil and lv.open and lv.shown.len > 0 and focused and canInput() and not ui.keyUsed:
    case ui.key
    of KeyUp:
      lv.sel = max(0, lv.sel - 1)
      ui.keyUsed = true
    of KeyDown:
      lv.sel = min(lv.shown.high, lv.sel + 1)
      ui.keyUsed = true
    of KeyEnter, KeyTab:
      pickItem = lv.sel
      ui.keyUsed = true
    of KeyEsc:
      lv.open = false
      ui.keyUsed = true
    else: discard
  if server != nil and lv.open and lv.shown.len > 0 and focused: ui.takesEnter = true   # (the list's)
  if server != nil and lv.open and pickItem in 0 ..< lv.shown.len:
    let it = server.items[lv.shown[pickItem]]
    let ws = wordStart(s, st.caret)
    replaceRange(ws, st.caret, it.insert)
    lv.open = false
    ui.focus = id
  if focused and canInput() and not ui.keyUsed:
    let shift = ShiftPressed in ui.mods
    let ctrl = CtrlPressed in ui.mods
    let a0 = min(st.caret, st.anchor)
    let b0 = max(st.caret, st.anchor)
    var used = true
    case ui.key
    of KeySpace:
      # (0.99.35: Ctrl+Space, what can be typed here -- the text sent first, as it is now)
      if ctrl and server != nil:
        sendText(server, s)
        lv.dirty = false
        askCompletion(server, st.caret)
        lv.open = true
        lv.asked = st.caret
        lv.wordAt = wordStart(s, st.caret)
        lv.sel = 0
        lv.top = 0
      else: used = false
    of KeyLeft:
      if not shift and a0 != b0: moveTo(a0, false)
      elif ctrl:
        var p = st.caret
        while p > 0 and s[p - 1] notin IdentChars: dec p
        while p > 0 and s[p - 1] in IdentChars: dec p
        moveTo(p, shift)
      else: moveTo(st.caret - (if st.caret > 0 and (s[st.caret - 1].uint8 and 0xC0) == 0x80: 2 else: 1), shift)
    of KeyRight:
      if not shift and a0 != b0: moveTo(b0, false)
      elif ctrl:
        var p = st.caret
        while p < s.len and s[p] in IdentChars: inc p
        while p < s.len and s[p] notin IdentChars and s[p] != '\n': inc p
        moveTo(p, shift)
      else:
        var p = min(s.len, st.caret + 1)
        while p < s.len and (s[p].uint8 and 0xC0) == 0x80: inc p
        moveTo(p, shift)
    of KeyUp, KeyDown, KeyPageUp, KeyPageDown:
      let k = caretLine()
      let x = xOfPos(st.caret)
      let d = case ui.key
              of KeyUp: -1
              of KeyDown: 1
              of KeyPageUp: -visLines
              else: visLines
      let t = clamp(k + d, 0, starts.high)
      let ln = lineText(s, starts, t)
      var c = 0
      while c < ln.len and textWidth(ln[0 ..< c + 1], mono) - cw div 2 < x: inc c
      moveTo(starts[t] + c, shift)
    of KeyHome:
      if ctrl: moveTo(0, shift)
      else:
        let k = caretLine()
        let first = starts[k] + indentOf(lineText(s, starts, k))
        moveTo(if st.caret == first: starts[k] else: first, shift)
    of KeyEnd:
      if ctrl: moveTo(s.len, shift)
      else:
        let k = caretLine()
        moveTo(starts[k] + lineText(s, starts, k).len, shift)
    of KeyBackspace:
      if a0 != b0: replaceSel("")
      elif st.caret > 0:
        let k = caretLine()
        let col = st.caret - starts[k]
        let ln = lineText(s, starts, k)
        if col > 0 and indentOf(ln) >= col:
          # (in the indentation: back to the last tab stop)
          let back = ((col - 1) mod tabSize) + 1
          replaceRange(st.caret - back, st.caret, "")
        else:
          var p = st.caret - 1
          while p > 0 and (s[p].uint8 and 0xC0) == 0x80: dec p
          replaceRange(p, st.caret, "")
    of KeyDelete:
      if a0 != b0: replaceSel("")
      elif st.caret < s.len:
        var p = st.caret + 1
        while p < s.len and (s[p].uint8 and 0xC0) == 0x80: inc p
        replaceRange(st.caret, p, "")
    of KeyEnter:
      let k = caretLine()
      let ln = lineText(s, starts, k)
      var ind = indentOf(ln)
      let before = ln[0 ..< clamp(st.caret - starts[k], 0, ln.len)].strip(leading = false)
      if before.len > 0 and (before[^1] == ':' and lang in {clNim, clPython} or
                             before[^1] == '{' and lang in {clC, clJson} or
                             before.endsWith("=") and lang == clNim):
        ind += tabSize
      replaceSel("\n" & spaces(ind))
    of KeyTab:
      let (k0, k1) = selLines()
      if a0 != b0 and k1 > k0 or shift:
        if shift:
          eachLine(k0, k1):
            ln = ln[min(indentOf(ln), tabSize) .. ^1]
        else:
          eachLine(k0, k1):
            if ln.len > 0: ln = spaces(tabSize) & ln
      else:
        let col = st.caret - starts[caretLine()]
        replaceSel(spaces(tabSize - col mod tabSize))
    of KeySlash:
      if ctrl and lineComment(lang).len > 0:
        let lc = lineComment(lang)
        let (k0, k1) = selLines()
        var all = true
        for k in k0 .. k1:
          let ln = lineText(s, starts, k)
          if ln.strip.len > 0 and not ln.strip.startsWith(lc): all = false
        eachLine(k0, k1):
          let i = indentOf(ln)
          if all:
            if ln.continuesWith(lc & " ", i): ln = ln[0 ..< i] & ln[i + lc.len + 1 .. ^1]
            elif ln.continuesWith(lc, i): ln = ln[0 ..< i] & ln[i + lc.len .. ^1]
          elif ln.strip.len > 0:
            ln = ln[0 ..< i] & lc & " " & ln[i .. ^1]
      else: used = false
    of KeyA:
      if ctrl: (st.anchor = 0; st.caret = s.len)
      else: used = false
    of KeyC:
      if ctrl and a0 != b0: putClipboardText(s[a0 ..< b0])
      else: used = ctrl
    of KeyX:
      if ctrl and a0 != b0:
        putClipboardText(s[a0 ..< b0])
        replaceSel("")
      else: used = ctrl
    of KeyV:
      if ctrl: replaceSel(getClipboardText().replace("\r\n", "\n").replace("\t", spaces(tabSize)))
      else: used = false
    of KeyZ:
      if ctrl and not shift and memo.undo.len > 0 and not readOnly:
        memo.redo.add (s, st.caret)
        let u = memo.undo.pop()
        s = u.s
        moveTo(u.caret, false)
        starts = lineStarts(s)
        changed = true
        memo.lastEdit = 0
      elif ctrl and shift and memo.redo.len > 0 and not readOnly:
        memo.undo.add (s, st.caret)
        let u = memo.redo.pop()
        s = u.s
        moveTo(u.caret, false)
        starts = lineStarts(s)
        changed = true
        memo.lastEdit = 0
      else: used = ctrl
    of KeyY:
      if ctrl and memo.redo.len > 0 and not readOnly:
        memo.undo.add (s, st.caret)
        let u = memo.redo.pop()
        s = u.s
        moveTo(u.caret, false)
        starts = lineStarts(s)
        changed = true
        memo.lastEdit = 0
      else: used = ctrl
    of KeyF3:
      if find.len > 0:
        let back = shift
        var p = if back: s.rfind(find, 0, max(0, a0 - 1)) else: s.find(find, b0)
        if p < 0: p = if back: s.rfind(find) else: s.find(find)     # (round again)
        if p >= 0:
          st.anchor = p
          st.caret = p + find.len
          moved = true
      else: used = false
    else: used = false
    if used: ui.keyUsed = true
    if ui.typed.len > 0 and not ctrl:
      var t = ""
      for ch in ui.typed:
        if ch >= ' ' or ch.uint8 >= 0x80: t.add ch
      if t.len > 0: replaceSel(t)
      # (0.99.35: a "." typed: what follows it asked for)
      if server != nil and t.len > 0 and t[^1] == '.':
        sendText(server, s)
        lv.dirty = false
        askCompletion(server, st.caret)
        lv.open = true
        lv.asked = st.caret
        lv.wordAt = st.caret
        lv.sel = 0
        lv.top = 0

  if server != nil:
    if changed:
      lv.dirty = true
      lv.changedAt = ui.now
    if lv.dirty:
      # (sent when the typing paused 300 ms: not each letter)
      if ui.now - lv.changedAt >= 300:
        sendText(server, s)
        lv.dirty = false
      else: wakeIn(300 - (ui.now - lv.changedAt))
    if lv.open:
      let ws = wordStart(s, st.caret)
      if st.caret < lv.wordAt or ws != lv.wordAt or st.caret != st.anchor or not focused:
        lv.open = false
      elif server.itemsFor == lv.asked:
        lv.shown.setLen(0)
        let word = s[ws ..< st.caret]
        for i, it in server.items:
          if word.len == 0 or it.label.toLowerAscii.startsWith(word.toLowerAscii): lv.shown.add i
        lv.sel = clamp(lv.sel, 0, max(0, lv.shown.high))
      else: lv.shown.setLen(0)

  # the caret in view
  let ck = caretLine()
  if moved or changed: caretMoved[id] = ui.now
  let caretAt = caretMoved.getOrDefault(id, ui.now)
  let maxY = max(0, starts.len * lh - inner.h + lh div 2)
  # (0.99.48: the wheel glides, a touch pad's fingers are followed, as in every list)
  scrollWheel(id, st.scrollY, maxY, (if ui.rtl: rect(r.x - sb, r.y, r.w, r.h) else: r), 3 * lh)     # (the bar beside it)
  scrollTick(id, st.scrollY, maxY)
  if moved:
    if ck * lh < st.scrollY: st.scrollY = ck * lh
    if (ck + 1) * lh > st.scrollY + inner.h: st.scrollY = (ck + 1) * lh - inner.h
    let cx = xOfPos(st.caret)
    if cx < st.scrollX: st.scrollX = max(0, cx - viewW div 4)
    if cx > st.scrollX + viewW - cw: st.scrollX = cx - viewW + viewW div 4
  st.scrollY = clamp(st.scrollY, 0, maxY)

  endKeepSides()

  # draw: the field, the gutter, the lines in their colors
  let face = beginView(r, th.field)
  beginKeepSides(inner)
  let gutterBg = mixColor(th.field, th.face, 0.5)
  if lineNumbers: fill(rect(inner.x, inner.y, gutter - dp(4), inner.h), gutterBg)
  let a0 = min(st.caret, st.anchor)
  let b0 = max(st.caret, st.anchor)
  let first = clamp(st.scrollY div lh, 0, starts.high)
  let lay = layoutOf(id, s, starts, lang)
  pushClip(inner)
  for k in first .. min(starts.high, first + visLines + 1):
    let y = inner.y + k * lh - st.scrollY
    lnBuf.setLen(0)
    lnBuf.addPart(s, starts[k], if k < starts.high: starts[k + 1] - 1 else: s.len)
    template ln: untyped = lnBuf
    let la = starts[k]
    if lineNumbers:
      numBuf.setLen(0)
      numBuf.addInt(k + 1)
      template num: untyped = numBuf
      text(inner.x + gutter - dp(8) - textWidth(num, mono), y, num,
           if k == ck and focused: th.fieldText else: th.gray, mono)
    pushClip(rect(textX, inner.y, viewW + dp(4), inner.h))
    let x0 = textX - st.scrollX
    if focused and k == ck and a0 == b0:
      fill(rect(textX, y, viewW + dp(4), lh), mixColor(th.field, th.select, 0.08))
    # what `find` names, marked
    if find.len > 0:
      # (a soft yellow; a dark amber in dark schemes: the letters stay read)
      let mark = if dark: color(110, 85, 10) else: color(255, 230, 120)
      var p = ln.find(find)
      while p >= 0:
        fill(rect(x0 + textWidth(ln[0 ..< p], mono), y,
                  textWidth(find, mono), lh), mark)
        p = ln.find(find, p + find.len)
    # the selection under the letters
    if b0 > a0 and b0 >= la and a0 <= la + ln.len:
      let sa = clamp(a0 - la, 0, ln.len)
      let sbb = clamp(b0 - la, 0, ln.len)
      var sw = textWidth(ln[sa ..< sbb], mono)
      if b0 > la + ln.len: sw += cw div 2
      fill(rect(x0 + textWidth(ln[0 ..< sa], mono), y, sw, lh), th.select)
    # the letters, part by part in their colors
    template toks: untyped = lay.toks[k]
    var p = 0
    var x = x0
    template part(e: int; c: Color) =
      if e > p:
        pieceBuf.setLen(0)
        pieceBuf.addPart(ln, p, e)
        template piece: untyped = pieceBuf
        text(x, y, piece, c, mono)
        x += textWidth(piece, mono)
        p = e
    for t in toks:
      part(t.a, th.fieldText)
      part(t.b, tokColor(t.k, dark))
    part(ln.len, th.fieldText)
    # the selected letters again, in the selection's color
    if b0 > a0 and b0 >= la and a0 <= la + ln.len:
      let sa = clamp(a0 - la, 0, ln.len)
      let sbb = clamp(b0 - la, 0, ln.len)
      if sbb > sa:
        text(x0 + textWidth(ln[0 ..< sa], mono), y, ln[sa ..< sbb], th.selectText, mono)
    # (0.99.35: what the language server found wrong, a wavy line under it)
    if server != nil:
      for d in server.diags:
        if k < d.line or k > d.endLine: continue
        var c0 = clamp(if k == d.line: d.col else: 0, 0, ln.len)
        var c1 = clamp(if k == d.endLine: d.endCol else: ln.len, 0, ln.len)
        if c1 <= c0:                     # (a place, not a stretch: the letter there, or one more)
          if c0 >= ln.len: c0 = max(0, ln.len - 1)
          c1 = min(ln.len, c0 + 1)
        let sx = x0 + textWidth(ln[0 ..< c0], mono)
        let sw = max(cw, textWidth(ln[c0 ..< c1], mono))
        let wc = case d.severity
                 of lsError: schemeOr(th.bad, color(220, 40, 40))
                 of lsWarning: schemeOr(th.warn, color(200, 140, 0))
                 else: schemeOr(th.info, color(40, 110, 220))
        let wy = y + lh - max(2, dp(3))
        var i = 0
        while i < sw:
          fill(rect(sx + i, wy + (if (i div max(1, dp(2))) mod 2 == 0: 0 else: max(1, dp(1))), 1,
                    max(1, dp(1))), wc)
          inc i
    if focused and ui.active31 and k == ck and
       ((ui.now div 530) mod 2 == 0 or moved or changed or ui.now - caretAt >= CaretBlinkFor):
      vline(x0 + textWidth(ln[0 ..< clamp(st.caret - la, 0, ln.len)], mono), y, lh, th.fieldText)
    if focused and k == ck and ui.composing.len > 0:    # (0.99.50)
      drawComposed(x0 + textWidth(ln[0 ..< clamp(st.caret - la, 0, ln.len)], mono), y, lh,
                   rect(textX, inner.y, viewW + dp(4), inner.h), th.fieldText, th.field, mono)
    popClip()
  popClip()
  let caretX = globalX(textX - st.scrollX + xOfPos(st.caret))
  endKeepSides()
  endView(face)
  # (it blinks a while after it last moved, then stays: no frames for an editor nobody types in,
  # as a text box's, 0.97)
  if focused and ui.now - caretAt < CaretBlinkFor:
    wakeInShown(r, min(530 - ui.now mod 530, CaretBlinkFor - (ui.now - caretAt)), "a caret blinking")
  if focused and keyboardSees: noteTextAround(s, st.caret, st.anchor)
  if focused:
    noteTextCaret(rect(caretX, inner.y + ck * lh - st.scrollY, 1, lh))

  # the scroll bar
  var sy = st.scrollY
  if scrollbarAt(Id(uint32(id) xor 0x5c0de000'u32), rect(r.x + r.w - 2 - sb, r.y + 2, sb, r.h - 4),
                 true, sy, 0, maxY, max(lh, inner.h - lh), step = lh):
    st.scrollY = sy
  if accessOn:
    # (0.99.63: with the word a phone's keyboard holds, and where the caret is: a reader heard of neither)
    template node(v: string): int =
      accessNode(arTextArea, value = v, id = id, r = r, states = (if readOnly: {asReadOnly} else: {}) + {asMultiLine})
    let (a, b) = (clamp(min(st.caret, st.anchor), 0, s.len), clamp(max(st.caret, st.anchor), 0, s.len))
    if focused and accessWordToo and ui.composing.len > 0:
      let c = s.toOpenArray(0, a - 1).runeLen + ui.composing.toOpenArray(0, clamp(ui.composeCaret, 0, ui.composing.len) - 1).runeLen
      accessText(node(s[0 ..< a] & ui.composing & s[b .. ^1]), c, c, c)
    else:
      let first = s.toOpenArray(0, a - 1).runeLen
      let last = first + (if b > a: s.toOpenArray(a, b - 1).runeLen else: 0)
      accessText(node(s), (if st.caret > st.anchor: last else: first), first, last)
  if server != nil:
    # (0.99.35) the completion list under the caret
    beginKeepSides(inner)
    let off = if mirrorW > 0: mirrorW - 2 * inner.x - inner.w else: 0     # (the window's left edge, from here)
    lv.popup = Rect()
    if lv.open and lv.shown.len > 0:
      let rows = min(8, lv.shown.len)
      if lv.sel < lv.top: lv.top = lv.sel
      if lv.sel >= lv.top + rows: lv.top = lv.sel - rows + 1
      lv.top = clamp(lv.top, 0, max(0, lv.shown.len - rows))
      var pw = dp(120)
      for j in lv.top ..< lv.top + rows:
        let it = server.items[lv.shown[j]]
        pw = max(pw, textWidth(it.label, mono) + (if it.detail.len > 0: min(dp(220), textWidth(it.detail)) + dp(16) else: 0) + dp(12))
      pw = min(pw, dp(520))
      let cx = textX - st.scrollX + xOfPos(st.caret)
      var py = inner.y + (ck + 1) * lh - st.scrollY
      if py + rows * lspRowH > ui.h: py = inner.y + ck * lh - st.scrollY - rows * lspRowH
      let pr = rect(clamp(cx - dp(4), -off, max(0, ui.w - pw) - off), py, pw, rows * lspRowH + 2)
      lv.popup = pr
      pushLayer(LayerPopup)
      fill(rect(pr.x + 3, pr.y + 3, pr.w, pr.h), withAlpha(color(0, 0, 0), 60))
      fill(pr, th.field)
      box(pr, th.frame)
      for j in lv.top ..< lv.top + rows:
        let it = server.items[lv.shown[j]]
        let rr = rect(pr.x + 1, pr.y + 1 + (j - lv.top) * lspRowH, pr.w - 2, lspRowH)
        let chosen = j == lv.sel
        if chosen: fill(rr, th.select)
        elif mouseIn(rr): fill(rr, hoverColor())
        pushClip(rr)
        text(rr.x + dp(6), rr.y + (rr.h - lh) div 2, it.label, if chosen: th.selectText else: th.fieldText, mono)
        if it.detail.len > 0:
          let dw = textWidth(it.detail)
          text(rr.x + rr.w - dw - dp(6), rr.y + (rr.h - FontH) div 2, it.detail,
               if chosen: th.selectText else: th.gray)
        popClip()
      popLayer()
    # (the mouse resting on a word: what is wrong there, and what the word is)
    if hit.hover and canHover() and mouseIn(inner) and not onPopup and not ui.mouseDown:
      if ui.mx != lv.mx or ui.my != lv.my:
        lv.mx = ui.mx
        lv.my = ui.my
        lv.restSince = ui.now
      let rested = ui.now - lv.restSince
      if rested < 500: wakeIn(500 - rested)
      else:
        let p = posAt(ui.mx, ui.my)
        if lv.hoverAsked != p and p < s.len and s[p] in IdentChars and not lv.dirty:
          lv.hoverAsked = p
          askHover(server, p)
        var tip = ""
        let pk = lineOfPos(starts, p)
        let pc = p - starts[pk]
        for d in server.diags:
          if (pk > d.line or pk == d.line and pc >= d.col) and
             (pk < d.endLine or pk == d.endLine and pc <= max(d.endCol, d.col + 1)):
            if tip.len > 0: tip.add "\n"
            tip.add d.message
        if server.hoverFor == lv.hoverAsked and lv.hoverAsked == p and server.hover.len > 0:
          if tip.len > 0: tip.add "\n\n"
          tip.add server.hover
        if tip.len > 0:
          var tl: seq[string]
          for line in tip.splitLines:
            for part in wrapLines(line, dp(420)): tl.add part
            if tl.len >= 14: break
          var tw = 0
          for line in tl: tw = max(tw, textWidth(line))
          let tr0 = rect(clamp(ui.mx + dp(8), -off, max(0, ui.w - tw - dp(14)) - off), ui.my + dp(18),
                         tw + dp(12), tl.len * FontH + dp(8))
          pushLayer(LayerPopup)
          fill(rect(tr0.x + 2, tr0.y + 2, tr0.w, tr0.h), withAlpha(color(0, 0, 0), 50))
          fill(tr0, mixColor(th.field, color(255, 255, 220), if themeIsDark(th): 0.0 else: 0.6))
          box(tr0, th.frame)
          for i, line in tl: text(tr0.x + dp(6), tr0.y + dp(4) + i * FontH, line, th.fieldText)
          popLayer()
    else: lv.mx = -1
    endKeepSides()
    lspViews[id] = move(lv)
  state(id) = st
  memos[id] = memo
  changed
