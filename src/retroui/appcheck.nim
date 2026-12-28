## `retrokit check` (0.99.48): an app's own source read for what the compiler does not say and a
## person finds on another screen -- a width scaled twice or not at all, a name the kit has no more,
## a button that is a picture alone -- and what the app asks the user's leave for.
##
## .. code-block:: nim
##   for f in checkSource("app.nim", readFile("app.nim")):
##     echo f.line, ": ", f.what, " -- ", f.write
##   for a in asksOf("app.nim", readFile("app.nim")): echo a       # "camera", "place"...
##
## Words and comments are not code: nothing in them is found. It reads one line after the other (a
## call that goes on over a few is followed), it does not compile: what it says of a width or a name
## is so; what an app does another way it may not see.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables, sets, algorithm]

type
  CheckKind* = enum
    ckScaledTwice      ## `row([dp(80), -1])`: the kit scales it again
    ckNotScaled        ## `button("Go", w = 60)`: 60 of the screen's pixels on every screen
    ckOldName          ## a name the kit had once
    ckNoName           ## a control that is a picture alone, no tip: a screen reader cannot say it
  CheckFound* = object
    file*: string
    line*, col*: int   ## From 1, as an editor counts.
    kind*: CheckKind
    what*: string      ## What is there.
    write*: string     ## What to write instead.
    fixFrom*, fixTo*: int   ## `mended`'s: this part of the text ...
    fixBy*: string          ## ... becomes this (`fixTo` 0: nothing it can put right by itself).

const oldNames* = {
  # (the names that went, and what does their work: CHANGELOG 0.99.20, 0.99.31, 0.99.38)
  "lookMatte": "lookGlass", "MatteLight": "GlassLight", "MatteDark": "GlassDark",
  "matteLook": "glassLook", "ufSuhar": "ufSans", "ufW98": "ufSans", "ufRetro": "ufSans", "ufSmooth": "ufSans",
  "ufOpenSans": "ufSans", "ufKawkab": "ufMono", "ufFixedsys": "ufMono",
  "fSuhar": "fSans", "fSuharBold": "fSansBold", "fSuharItalic": "fSansItalic",
  "fSuharBoldItalic": "fSansBoldItalic", "fSuharLight": "fSans", "fSuharLightBold": "fSansBold",
  "fSuharLightItalic": "fSansItalic", "fSuharLightBoldItalic": "fSansBoldItalic", "fSuharRead": "fSans",
  "fSuharReadBold": "fSansBold", "fSuharReadItalic": "fSansItalic", "fSuharReadBoldItalic": "fSansBoldItalic",
  "suharFace": "", "setPixelFont": "setUiFont(ufSans)", "usesPixelFont": "",
  "drawWithVulkanGl": "drawWithVulkan", "vkglCopiesInPass": "vulkanCopiesInPass", "vulkanRendererRelays": "",
  "setWholeWindowSurface": "", "useVulkanVideo": "setVulkanVideo", "useDmabufVideo": "setDmabufVideo",
  "forceAccessTree": "setAccessTree", "setGpuPaths": "setGpuPathCover",
  "vulkanFramesOff": "setVulkanFrames(false)", "d3d11FramesOff": "setD3d11Frames(false)",
  "videoTextOff": "setVideoText(key, false)", "accessOff": "accessStates(enabled)",
  "scrollPan2": "scrollPanXY", "loadModel3": "loadScene",
  "uiLanguageCode": "uiLanguage", "dismissToast": "hideToast"}.toTable
  ## A name the kit has no more, or not after this 0.99 (the last line's: 0.99.55): what to write in its place
  ## ("": nothing -- it did nothing any more).

const
  goingNames = ["uiLanguageCode", "dismissToast"]
  oldParameters* = {"toolButton": ("caption", "label"), "link": ("caption", "label"), "field": ("caption", "label"),
                    "msgBox": ("msg", "message"), "videoView": ("under", ""), "glueView": ("under", ""),
                    "streamView": ("under", "")}.toTable
    ## (0.99.55) A call whose parameter has another name now, or none ("").

const
  scaledCalls = ["row", "dialog", "beginDialog", "form", "wizard"]
    # (their numbers are design pixels: the kit scales them)
  screenCalls = ["button", "toolButton", "glassButton", "edit", "combo", "comboEdit", "comboBox", "numberEdit",
                 "intEdit", "floatEdit", "spin", "searchBox", "datePicker", "timePicker", "dateEdit", "timeEdit",
                 "slider", "passwordEdit", "maskEdit", "fileEdit", "folderEdit", "propertyGrid", "chart",
                 "emptyState", "scannerView", "cameraView", "videoView", "exoView", "picture", "wheelPicker",
                 "dial", "gauge", "progress", "progressBar", "webView", "mapView", "memo", "image"]
    # (their `w =` and `h =` are the screen's)
  sizedCalls = {"avatar": 1, "avatarGroup": 2}.toTable
    # (0.99.51: ... and these one's `size`, at this place without its name)
  pictureCalls = ["button", "toolButton", "glassButton", "iconButton"]
  asks = {
    "camera": ["cameraView", "cameraPhoto", "cameraFrame", "cameraRecord", "askCamera", "scannerView", "spCamera"],
    "microphone": ["recordSound", "cameraRecord", "askMicrophone", "spMicrophone", "", "", ""],
    "place": ["location", "askPlace", "spPlace", "", "", "", ""],
    "notifications": ["notify", "notifyAt", "setBadge", "askNotifications", "spNotifications", "", ""],
    "contacts": ["contacts", "askContacts", "spContacts", "", "", "", ""],
    "calendar": ["calendarEvents", "askCalendar", "spCalendar", "", "", "", ""],
    "photos": ["photos", "askPhotos", "spPhotos", "", "", "", ""],
    "bluetooth": ["bluetoothState", "", "", "", "", "", ""]}

proc nimName(s: string): string =
  ## (as Nim compares names: the first letter as it is, the rest without case or `_`)
  for i, c in s:
    if i == 0: result.add c
    elif c != '_': result.add c.toLowerAscii

proc code*(text: string): string =
  ## `text` with its words and comments blank -- as long as it was, its lines where they were.
  result = text
  var i = 0
  template blank(a, b: int) =
    for k in a ..< min(b, result.len):
      if result[k] != '\n': result[k] = ' '
  while i < text.len:
    case text[i]
    of '#':
      if i + 1 < text.len and text[i + 1] == '[' or (i + 2 < text.len and text[i + 1] == '#' and text[i + 2] == '['):
        var depth = 0
        var k = i
        while k < text.len:
          if text.continuesWith("#[", k): (inc depth; k += 2)
          elif text.continuesWith("]#", k):
            dec depth
            k += 2
            if depth == 0: break
          else: inc k
        blank(i, k)
        i = k
      else:
        var k = i
        while k < text.len and text[k] != '\n': inc k
        blank(i, k)
        i = k
    of '"':
      if text.continuesWith("\"\"\"", i):
        var k = text.find("\"\"\"", i + 3)
        k = if k < 0: text.len else: k + 3
        while k < text.len and text[k] == '"': inc k        # (a text that ends in quotes itself)
        blank(i + 1, k - 1)
        i = k
      else:
        # (r"..." and name"...": a \ is itself in it, "" a quote)
        let raw = i > 0 and text[i - 1] in IdentChars
        var k = i + 1
        while k < text.len and text[k] != '\n':
          if text[k] == '\\' and not raw: k += 2
          elif text[k] == '"':
            if raw and k + 1 < text.len and text[k + 1] == '"': k += 2
            else: break
          else: inc k
        blank(i + 1, k)
        i = k + 1
    of '\'':
      # (a character; not a type's suffix, 1'f32)
      if i > 0 and text[i - 1] in IdentChars: inc i
      else:
        var k = i + 1
        if k < text.len and text[k] == '\\': k += 2
        while k < text.len and text[k] notin {'\'', '\n'}: inc k
        if k < text.len and text[k] == '\'':
          blank(i + 1, k)
          i = k + 1
        else: inc i
    else: inc i

iterator names(src: string): tuple[at, stop: int] =
  var i = 0
  while i < src.len:
    if src[i] in IdentStartChars and (i == 0 or src[i - 1] notin IdentChars):
      var k = i
      while k < src.len and src[k] in IdentChars: inc k
      yield (i, k)
      i = k
    else: inc i

proc insideEnd(src: string; at: int): int =
  ## (where the bracket opened before `at` closes)
  var depth = 1
  result = at
  while result < src.len:
    case src[result]
    of '(', '[', '{': inc depth
    of ')', ']', '}':
      dec depth
      if depth == 0: return
    else: discard
    inc result

proc parts(src: string; a, b: int): seq[tuple[a, b: int]] =
  ## (what stands between the top level's commas)
  var depth = 0
  var start = a
  for i in a ..< b:
    case src[i]
    of '(', '[', '{': inc depth
    of ')', ']', '}': dec depth
    of ',':
      if depth == 0:
        result.add (start, i)
        start = i + 1
    else: discard
  result.add (start, b)

proc trimmed(src: string; p: tuple[a, b: int]): tuple[a, b: int] =
  result = p
  while result.a < result.b and src[result.a] in Whitespace: inc result.a
  while result.b > result.a and src[result.b - 1] in Whitespace: dec result.b

proc scaled(src: string; p: tuple[a, b: int]): bool =
  ## (`dp(...)`, `dpf(...)`, or a choice of them)
  let s = src[p.a ..< p.b].strip(chars = Whitespace + {'('})
  if s.startsWith("dp(") or s.startsWith("dpf("): return true
  s.startsWith("if ") and ("dp(" in s or "dpf(" in s)

proc plainDp(s: string): string =
  ## ("dp(80)" is 80, for `mended`; "" when it is more than a number)
  let t = s.strip
  if t.startsWith("dp(") and t.endsWith(")") and t.len > 4 and t[3 .. ^2].allCharsInSet(Digits): t[3 .. ^2] else: ""

proc ownNames*(text: string): HashSet[string] =
  ## The names the source `text` declares itself: an app's own `contacts` is not the kit's.
  var before = ""
  let src = code(text)
  for (a, b) in names(src):
    let n = src[a ..< b]
    if before in ["proc", "func", "template", "macro", "iterator", "var", "let", "const"]: result.incl nimName(n)
    # (one in a group of its own: `name* = 1` under a `var`)
    elif b < src.len and src[b] == '*' and (a == 0 or src[a - 1] in {' ', '\n', '`'}): result.incl nimName(n)
    before = n

proc checkSource*(file, text: string; own = ownNames(text)): seq[CheckFound] =
  ## What is found in one file, `text` its source, from the top down (`own`: the app's own names).
  let src = code(text)
  var starts = @[0]
  for i, c in text:
    if c == '\n': starts.add i + 1
  var lineAt = 0
  var olds: Table[string, string]
  for k, v in oldNames: olds[nimName(k)] = v
  proc spot(at: int): tuple[line, col: int] =
    while lineAt + 1 < starts.len and starts[lineAt + 1] <= at: inc lineAt
    while lineAt > 0 and starts[lineAt] > at: dec lineAt
    (lineAt + 1, at - starts[lineAt] + 1)
  var found: seq[CheckFound]
  proc say(at: int; kind: CheckKind; what, write: string; fixFrom = 0; fixTo = 0; fixBy = "") =
    let (l, c) = spot(at)
    found.add CheckFound(file: file, line: l, col: c, kind: kind, what: what, write: write,
                         fixFrom: fixFrom, fixTo: fixTo, fixBy: fixBy)
  proc twice(call: string; p: tuple[a, b: int]) =
    let t = trimmed(src, p)
    let n = plainDp(src[t.a ..< t.b])
    say(t.a, ckScaledTwice, call & " scales its numbers itself: " & text[t.a ..< t.b] & " is scaled twice",
        if n.len > 0: n else: "the number without dp()", (if n.len > 0: t.a else: 0), (if n.len > 0: t.b else: 0), n)
  for (a, b) in names(src):
    let name = src[a ..< b]
    let key = nimName(name)
    if key in olds and key notin own:
      let new = olds[key]
      let plain = new.len > 0 and new.allCharsInSet(IdentChars)
      say(a, ckOldName, name & (if name in goingNames: " goes in 1.0" else: " is gone from the kit"),
          (if new.len > 0: new else: "nothing: it did nothing any more"),
          (if plain: a else: 0), (if plain: b else: 0), (if plain: new else: ""))
      continue
    # (a call: its bracket right after it, or its words after a space -- `row [80, -1]:`)
    if a > 0 and src[a - 1] in {'`', '.'} or key in own: continue
    if b >= src.len: continue
    let opened = src[b] == '('
    # (0.99.55: a parameter by its old name -- to the call's end, over as many lines as it has)
    if opened and name in oldParameters:
      let (was, now) = oldParameters[name]
      for p in parts(src, b + 1, insideEnd(src, b + 1)):
        let t = trimmed(src, p)
        var e = t.a
        while e < t.b and src[e] in IdentChars: inc e
        let word = e
        while e < t.b and src[e] == ' ': inc e
        if nimName(src[t.a ..< word]) != was or e >= t.b or src[e] != '=' or (e + 1 < t.b and src[e + 1] == '='): continue
        if now.len > 0: say(t.a, ckOldName, name & "'s " & was & " has another name", now & " =", t.a, word, now)
        else:
          # (with the comma before it)
          var c = p.a
          while c > b and src[c] != ',' and src[c] != '(': dec c
          say(t.a, ckOldName, name & " takes no " & was & " any more: its picture always lies under what is drawn after it",
              "nothing", (if src[c] == ',': c else: 0), (if src[c] == ',': p.b else: 0))
    # (`openApp(app)`, one thing: another app opened, `system`'s; the window's `openApp` has its size after its title)
    if opened and name == "openApp":
      let ps = parts(src, b + 1, insideEnd(src, b + 1))
      if ps.len == 1 and src[ps[0].a ..< ps[0].b].strip.len > 0 and '"' notin src[ps[0].a ..< ps[0].b]:
        say(a, ckOldName, "openApp opens a window; another app is opened by launchApp", "launchApp", a, b, "launchApp")
    if name in scaledCalls:
      var first = b
      while first < src.len and src[first] == ' ': inc first
      if not opened and (first == b or first >= src.len or src[first] in {'=', '\n', ':', ',', ')', '.'}): continue
      let start = if opened: b + 1 else: first
      let stop =
        if opened: insideEnd(src, start)
        else:
          # (to the end of its line, before the ":" of its block)
          var k = start
          var depth = 0
          while k < src.len and (src[k] != '\n' or depth > 0):
            if src[k] in {'(', '[', '{'}: inc depth
            elif src[k] in {')', ']', '}'}: dec depth
            elif src[k] == ':' and depth == 0: break
            inc k
          k
      if not opened and (stop >= src.len or src[stop] != ':'): continue
      let ps = parts(src, start, stop)
      case name
      of "row":
        let t = trimmed(src, ps[0])
        if t.a < t.b and src[t.a] in {'[', '(', '@'}:
          let inner = if src[t.a] == '@': t.a + 2 else: t.a + 1
          for p in parts(src, inner, insideEnd(src, inner)):
            if scaled(src, p): twice("row", p)
      of "form":
        if scaled(src, ps[0]): twice("form", ps[0])
      else:
        if ps.len > 1:
          for p in ps[1 .. ^1]:
            if scaled(src, p): twice(name, p)
    elif opened and name in screenCalls:
      let stop = insideEnd(src, b + 1)
      let ps = parts(src, b + 1, stop)
      for p in ps:
        let t = trimmed(src, p)
        let eq = src.find('=', t.a, t.b - 1)
        if eq < 0 or src[t.a ..< eq].strip notin ["w", "h", "width", "height"]: continue
        let v = trimmed(src, (eq + 1, t.b))
        let n = src[v.a ..< v.b]
        # (0, 1 and -1 say "as wide as it needs", "the room there is")
        if n.len >= 2 and n.allCharsInSet(Digits):
          say(v.a, ckNotScaled, name & "'s " & src[t.a ..< eq].strip & " is the screen's pixels: " & n &
              " is a third of the size on a phone", "dp(" & n & ")", v.a, v.b, "dp(" & n & ")")
    elif opened and name in sizedCalls:
      for i, p in parts(src, b + 1, insideEnd(src, b + 1)):
        let t = trimmed(src, p)
        let eq = src.find('=', t.a, t.b - 1)
        if eq >= 0 and src[t.a ..< eq].strip != "size" or eq < 0 and i != sizedCalls[name]: continue
        let v = trimmed(src, ((if eq < 0: t.a else: eq + 1), t.b))
        let n = src[v.a ..< v.b]
        if n.len >= 2 and n.allCharsInSet(Digits):
          say(v.a, ckNotScaled, name & "'s size is the screen's pixels: " & n & " is a third of the size on a phone",
              "dp(" & n & ")", v.a, v.b, "dp(" & n & ")")
    if opened and name in screenCalls:
      let stop = insideEnd(src, b + 1)
      let ps = parts(src, b + 1, stop)
      if name in pictureCalls:
        let t = trimmed(src, ps[0])
        let it = src[t.a ..< t.b]
        let glyph = it.len > 3 and it.allCharsInSet(IdentChars) and it[0 .. 1] in ["nf", "px"] and it[2] in {'A' .. 'Z'}
        var told = false
        for p in ps[1 .. ^1]:
          let q = src[p.a ..< p.b].strip
          if q.startsWith("tip") or q.startsWith("hint") or q.startsWith("\"") or q.startsWith("tr" & "(") or q.startsWith("&\""):
            told = true
        if name == "toolButton" and ps.len > 1 and not told:
          # (its second is its tip, whatever gives it)
          let q = src[ps[1].a ..< ps[1].b].strip
          var k = 0
          while k < q.len and q[k] in IdentChars: inc k
          while k < q.len and q[k] == ' ': inc k
          told = not (k > 0 and k + 1 < q.len and q[k] == '=' and q[k + 1] != '=')
        # (`accessName "Save"` on the line before, a `tooltip` on the next: named too)
        let from0 = max(0, src.rfind('\n', 0, max(0, src.rfind('\n', 0, a) - 1)))
        var to0 = stop
        for _ in 0 ..< 3:
          let n = src.find('\n', to0 + 1)
          to0 = if n < 0: src.len else: n
        let near = src[from0 ..< to0]
        if glyph and not told and "accessName" notin near and "tooltip" notin near and "accessLabel" notin near:
          say(a, ckNoName, name & "(" & it & ") is a picture alone: nothing says what it does",
              if name == "toolButton": "toolButton(" & it & ", \"what it does\")" else: "accessName \"what it does\" before it, or a tooltip after it")
  found.sort(proc (a, b: CheckFound): int = cmp((a.line, a.col), (b.line, b.col)))
  found

proc asksOf*(text: string; own = ownNames(text)): seq[string] =
  ## What the source `text` uses that the user is asked for: "camera", "microphone", "place",
  ## "notifications", "contacts", "calendar", "photos", "bluetooth" (`own`: the app's own names).
  let src = code(text)
  var used: HashSet[string]
  for (a, b) in names(src):
    if b < src.len and (src[b] == '(' or src[a ..< b].startsWith("sp")): used.incl nimName(src[a ..< b])
  for (what, calls) in asks:
    for c in calls:
      if c.len > 0 and nimName(c) in used and nimName(c) notin own:
        result.add what
        break

proc mended*(text: string; found: openArray[CheckFound]): tuple[text: string; count: int] =
  ## `text` with those of `found` put right that have one plain answer -- a number's `dp`, a name's
  ## new one --, and how many.
  result.text = text
  # (from the last place to the first, however they were found: one in another's brackets keeps its place)
  var order: seq[CheckFound]
  for f in found:
    if f.fixTo > f.fixFrom: order.add f
  order.sort(proc (a, b: CheckFound): int = cmp(b.fixFrom, a.fixFrom))
  var upTo = text.len
  for f in order:
    if f.fixTo > upTo: continue      # (a part of what was put right already)
    result.text = result.text[0 ..< f.fixFrom] & f.fixBy & result.text[f.fixTo .. ^1]     # (`fixBy` "": taken out)
    upTo = f.fixFrom
    inc result.count
