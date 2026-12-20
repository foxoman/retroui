## Mermaid diagrams drawn by the kit (0.99.38): a fenced block of a Markdown text whose language is
## `mermaid` (`markdown`, `markdownView`) shows as its picture, and `mermaid(src)` draws one in the
## layout. Seven kinds are read:
##
## - flowcharts (`graph` or `flowchart`, `TD`/`TB`, `BT`, `LR`, `RL`): nodes as boxes `A[..]`,
##   round `A(..)`, stadiums `A([..])`, circles `A((..))`, diamonds `A{..}`, hexagons `A{{..}}`,
##   databases `A[(..)]`, subroutines `A[[..]]` and flags `A>..]`; links plain `-->`, open `---`,
##   dotted `-.->`, thick `==>`, both ways `<-->`, ending in a circle `--o` or a cross `--x`, their
##   words `-->|yes|` or `-- yes -->`; chains `A --> B --> C`, `A & B --> C`; `subgraph` ... `end`
## - sequence diagrams (`sequenceDiagram`): `participant`, `actor`, `as`; messages `->>`, `-->>`,
##   `->`, `-->`, `-x`, `--x`, `-)`, `--)`, `<<->>`; `Note left of`, `right of`, `over A,B`;
##   `loop`, `alt` / `else`, `opt`, `par` / `and`, `critical` / `option`, `break`, `rect` ... `end`;
##   `autonumber`
## - pie charts (`pie`, `showData`, `title`, `"Label" : value`)
## - Gantt charts (`gantt`, `title`, `dateFormat YYYY-MM-DD`, `axisFormat` with `%Y %y %m %d %e %b`,
##   `section`, tasks `Name :done, active, crit, milestone, id, 2026-01-05, 3d` -- a start a date or
##   `after id`, an end a date or days, weeks, hours)
## - (0.99.39) state diagrams (`stateDiagram`, `stateDiagram-v2`): `[*]` a start or an end, `A -->
##   B : words`, `state "Words" as A`, `A : words`, a state with states in it `state A { ... }` (a
##   link to it goes to its start), `<<choice>>`, `<<fork>>`, `<<join>>`, `direction`; notes left
##   out
## - (0.99.39) class diagrams (`classDiagram`): `class A`, a body `class A { +int age; +run() }` or
##   `A : +int age`, `<<interface>>`, generics `List~int~`, `A["Words"]`; relations `<|--`, `*--`,
##   `o--`, `-->`, `--`, `..>`, `..|>`, `..`, either way round, numbers at their ends `"1"` `"*"`,
##   words `: has`; `direction`; notes and styles left out
## - (0.99.39) entity diagrams (`erDiagram`): entities and their attributes `A { string name PK }`;
##   relations `A ||--o{ B : words` -- each end's crow's feet as numbers ("1", "0..1", "0..*",
##   "1..*"), `..` dashed
##
## Mind maps, timelines, journeys, Git graphs, quadrant and XY charts are not read: Markdown shows
## them as code.
##
## The colors are the theme's, picked when drawn: a diagram laid out once follows a light or dark
## change. A text that is none of these, or that gives nothing to draw, is `mkNone`: Markdown shows
## it as code.
##
## .. code-block:: nim
##   mermaid("""graph LR
##     A[Start] --> B{Ready?}
##     B -->|yes| C([Go])
##     B -->|no| A""")
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, math, tables, hashes, algorithm, sequtils]
import core, widgets

type
  MermaidKind* = enum
    ## What a Mermaid text draws (`mermaidKind`); `mkNone`: nothing this kit reads.
    mkNone = "none", mkFlowchart = "flowchart", mkSequence = "sequence", mkPie = "pie",
    mkGantt = "gantt", mkState = "state", mkClass = "class", mkEr = "er"

  OpKind = enum okShape, okLine, okText, okSlice
  Tone = enum
    tNode, tEdge, tLine, tText, tMuted, tBack, tFrame, tBand, tNote, tBad, tDone, tPal, tPalSoft,
    tOnPal, tNone
  Shape = enum
    shBox, shRound, shStadium, shCircle, shDiamond, shHexagon, shDatabase, shSubroutine, shFlag,
    shStick, shTag, shNote, shDot, shStart, shEnd, shBar
  EndMark = enum emNone, emArrow, emOpen, emCircle, emCross, emTriangle, emDiamond, emDiamondOpen

  MOp = object
    kind: OpKind
    x, y, w, h: float             # a shape's box, a text's (left, top, its width and height)
    pts: seq[(float, float)]      # a line's points
    shape: Shape
    text: string
    size: float                   # a text's style size
    bold: bool
    tone, edge: Tone              # fill (a text's color) and outline
    pal: int                      # tPal...: which of the palette
    dash: bool
    width: float
    head, tail: EndMark
    a0, a1: float                 # a slice's angles

  MermaidDiagram* = object
    ## A Mermaid text laid out (`layoutMermaid`): what it is and its size in pixels; drawn with
    ## `drawMermaid`.
    kind*: MermaidKind
    w*, h*: int
    ops: seq[MOp]

# ---- what is common ------------------------------------------------------------------------------

proc tw(s: string; size: float; bold = false): float = float(textWidth(s, style(bold = bold, size = size)))
proc lh(size: float): float = float(lineHeight(style(size = size)))

proc labelLines(s: string): seq[string] =
  ## (a label's lines: `<br>`, `<br/>`, `\n` break it; its quotes and `&quot;` read)
  var t = s.multiReplace(("<br/>", "\n"), ("<br />", "\n"), ("<br>", "\n"), ("\\n", "\n"),
                         ("&quot;", "\""), ("#quot;", "\""), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"))
  for l in t.split('\n'):
    # (Font Awesome's names -- `fa:fa-car` -- are left out: no icons of theirs here)
    var words: seq[string]
    for w in l.splitWhitespace:
      if not (w.startsWith("fa:fa-") or w.startsWith("fab:fa-") or w.startsWith("fas:fa-")): words.add w
    result.add words.join(" ")
  if result.len == 0: result.add ""

proc textSize(lines: seq[string]; size: float; bold = false): (float, float) =
  var w = 0.0
  for l in lines: w = max(w, tw(l, size, bold))
  (w, float(lines.len) * lh(size))

proc addText(ops: var seq[MOp]; s: string; x, y, size: float; tone = tText; bold = false; pal = 0) =
  if s.len == 0: return
  ops.add MOp(kind: okText, x: x, y: y, w: tw(s, size, bold), h: lh(size), text: s, size: size,
              bold: bold, tone: tone, pal: pal)

proc addLines(ops: var seq[MOp]; lines: seq[string]; cx, top, size: float; tone = tText;
              bold = false; pal = 0) =
  ## (lines centred on `cx`, from `top`)
  var y = top
  for l in lines:
    ops.addText(l, cx - tw(l, size, bold) / 2, y, size, tone, bold, pal)
    y += lh(size)

proc addShape(ops: var seq[MOp]; sh: Shape; x, y, w, h: float; tone = tNode; edge = tEdge; pal = 0;
              width = 1.2; dash = false) =
  ops.add MOp(kind: okShape, shape: sh, x: x, y: y, w: w, h: h, tone: tone, edge: edge, pal: pal,
              width: width, dash: dash)

proc addLine(ops: var seq[MOp]; pts: seq[(float, float)]; tone = tLine; width = 1.3; dash = false;
             head = emNone; tail = emNone) =
  ops.add MOp(kind: okLine, pts: pts, tone: tone, width: width, dash: dash, head: head, tail: tail)

proc finish(kind: MermaidKind; ops: sink seq[MOp]; margin: float): MermaidDiagram =
  ## (the parts moved so the first is `margin` from the top left; the size from what they cover)
  var x0, y0 = Inf
  var x1, y1 = -Inf
  for o in ops:
    case o.kind
    of okLine:
      for (x, y) in o.pts:
        x0 = min(x0, x - 6); y0 = min(y0, y - 6); x1 = max(x1, x + 6); y1 = max(y1, y + 6)
    of okSlice:
      x0 = min(x0, o.x - o.w); y0 = min(y0, o.y - o.w); x1 = max(x1, o.x + o.w); y1 = max(y1, o.y + o.w)
    else:
      x0 = min(x0, o.x); y0 = min(y0, o.y); x1 = max(x1, o.x + o.w); y1 = max(y1, o.y + o.h)
  if x0 == Inf: return MermaidDiagram(kind: mkNone)
  result = MermaidDiagram(kind: kind, ops: ops)
  let dx = margin - x0
  let dy = margin - y0
  for o in result.ops.mitems:
    o.x += dx
    o.y += dy
    for p in o.pts.mitems: p = (p[0] + dx, p[1] + dy)
  result.w = int(ceil(x1 - x0 + 2 * margin))
  result.h = int(ceil(y1 - y0 + 2 * margin))

proc statements(src: string): seq[string] =
  ## (a line each, `;` ending one too -- not in quotes or brackets; `%%` comments and the front
  ## matter between `---` lines left out)
  var front = false
  var started = false
  for raw in src.splitLines:
    let line = raw.strip
    if line.len == 0 or line.startsWith("%%"): continue
    if front:
      if line == "---": front = false
      continue
    if not started and line == "---":
      front = true
      continue
    started = true
    var cur = ""
    var depth = 0
    var quoted = false
    for c in line:
      if c == '"': quoted = not quoted
      elif not quoted:
        if c in {'[', '(', '{'}: inc depth
        elif c in {']', ')', '}'}: depth = max(0, depth - 1)
        elif c == ';' and depth == 0:
          if cur.strip.len > 0: result.add cur.strip
          cur = ""
          continue
      cur.add c
    if cur.strip.len > 0: result.add cur.strip

proc firstWord(s: string): string =
  var i = 0
  while i < s.len and s[i] notin Whitespace: inc i
  s[0 ..< i].toLowerAscii

proc unquote(s: string): string =
  result = s.strip
  if result.len >= 2 and result[0] == '"' and result[^1] == '"': result = result[1 .. ^2]

proc mermaidKind*(src: string): MermaidKind =
  ## What the first statement of a Mermaid text says it is (`mkNone`: none of those drawn here).
  for s in statements(src):
    case firstWord(s)
    of "graph", "flowchart": return mkFlowchart
    of "sequencediagram": return mkSequence
    of "pie": return mkPie
    of "gantt": return mkGantt
    of "statediagram", "statediagram-v2": return mkState
    of "classdiagram", "classdiagram-v2": return mkClass
    of "erdiagram": return mkEr
    else: return mkNone
  mkNone

# ---- flowcharts ----------------------------------------------------------------------------------

type
  FNode = object
    id: string
    lines: seq[string]
    shape: Shape
    shaped: bool
    group: int
    w, h: float
    rank, order: int
    cross, main: float          # the centre along a layer, and across them
    dummy: bool
    bold: bool                  # (0.99.39: a class's or an entity's name, bold over its parts)
    anno: string                # (a class's `<<interface>>`, shown over its name)
    parts: seq[seq[string]]     # (its boxes under the name: a class's fields and methods, an
                                # entity's attributes)
  FEdge = object
    a, b: int
    label: string
    dash, thick: bool
    head, tail: EndMark
    rev: bool                   # (drawn against the ranks: a cycle's back edge)
    aText, bText: string        # (0.99.39: words at its ends -- a relation's "1", "0..*")
    path: seq[int]              # (its nodes in the ranks' order, dummies between)
  FGroup = object
    title: string
    parent: int
  Flow = object
    nodes: seq[FNode]
    edges: seq[FEdge]
    groups: seq[FGroup]
    byId: Table[string, int]
    stack: seq[int]
    dir: string

proc isIdChar(c: char): bool = c in IdentChars or ord(c) >= 128

proc skipSpaces(s: string; i: var int) =
  while i < s.len and s[i] in Whitespace: inc i

proc nodeOf(f: var Flow; id: string): int =
  if id in f.byId: return f.byId[id]
  result = f.nodes.len
  f.byId[id] = result
  f.nodes.add FNode(id: id, lines: @[id], shape: shBox,
                    group: if f.stack.len > 0: f.stack[^1] else: -1)

proc readNode(f: var Flow; s: string; i: var int): int =
  ## (a node at `i`: its id, its shape and words if it has them)
  skipSpaces(s, i)
  let st = i
  while i < s.len and isIdChar(s[i]): inc i
  if i == st: return -1
  let n = f.nodeOf(s[st ..< i])
  const opens = [("(((", ")))", shCircle), ("((", "))", shCircle), ("([", "])", shStadium),
                 ("[[", "]]", shSubroutine), ("[(", ")]", shDatabase), ("{{", "}}", shHexagon),
                 ("[/", "/]", shBox), ("[\\", "\\]", shBox), ("[", "]", shBox), ("(", ")", shRound),
                 ("{", "}", shDiamond), (">", "]", shFlag)]
  for (o, c, sh) in opens:
    if not s.continuesWith(o, i): continue
    var j = i + o.len
    var label = ""
    var k = -1
    if j < s.len and s[j] == '"':
      let q = s.find('"', j + 1)
      if q < 0: continue
      label = s[j + 1 ..< q]
      k = s.find(c, q + 1)
    else:
      k = s.find(c, j)
      if o in ["[/", "[\\"]:
        let k2 = s.find(if c == "/]": "\\]" else: "/]", j)
        if k2 >= 0 and (k < 0 or k2 < k): k = k2
      if k >= 0: label = s[j ..< k]
    if k < 0: continue
    if not f.nodes[n].shaped:
      f.nodes[n].lines = labelLines(label)
      f.nodes[n].shape = sh
      f.nodes[n].shaped = true
    i = k + c.len
    break
  if s.continuesWith(":::", i):
    i += 3
    while i < s.len and (isIdChar(s[i]) or s[i] == '-'): inc i
  n

proc readNodes(f: var Flow; s: string; i: var int): seq[int] =
  ## (one node, or several joined by `&`)
  while true:
    let n = f.readNode(s, i)
    if n < 0: break
    result.add n
    var j = i
    skipSpaces(s, j)
    if j < s.len and s[j] == '&':
      i = j + 1
    else: break

proc readEdge(s: string; i: var int; e: var FEdge): bool =
  ## (a link at `i`: its kind, its ends, its words)
  var j = i
  skipSpaces(s, j)
  var tail = emNone
  if j < s.len and s[j] == '<': (tail = emArrow; inc j)
  elif j + 1 < s.len and s[j] in {'o', 'x'} and s[j + 1] in {'-', '='}:
    tail = if s[j] == 'o': emCircle else: emCross
    inc j
  let b0 = j
  while j < s.len and s[j] in {'-', '=', '.'}: inc j
  var body = s[b0 ..< j]
  if body.len < 2: return false
  var label = ""
  if body in ["--", "==", "-."] and j < s.len and s[j] == ' ' and tail == emNone:
    # (`-- words -->`: the words, then the link's other half)
    let closers = case body
                  of "--": @["-->", "---", "--o", "--x"]
                  of "==": @["==>", "===", "==o", "==x"]
                  else: @[".->", ".-"]
    var k = -1
    for c in closers:
      let at = s.find(c, j)
      if at >= 0 and (k < 0 or at < k): k = at
    if k < 0: return false
    label = s[j ..< k].strip
    j = k
    while j < s.len and s[j] in {'-', '=', '.'}: inc j
    body.add s[k ..< j]
  var head = emNone
  if j < s.len:
    if s[j] == '>': (head = emArrow; inc j)
    elif s[j] in {'o', 'x'} and (j + 1 >= s.len or not isIdChar(s[j + 1])):
      head = if s[j] == 'o': emCircle else: emCross
      inc j
  var k = j
  skipSpaces(s, k)
  if k < s.len and s[k] == '|':
    let q = s.find('|', k + 1)
    if q > 0:
      label = s[k + 1 ..< q].strip
      j = q + 1
  e = FEdge(label: unquote(label), dash: '.' in body, thick: '=' in body, head: head, tail: tail)
  i = j
  true

proc parseFlow(src: string): Flow =
  var first = true
  for st in statements(src):
    let w = firstWord(st)
    if first:
      first = false
      let parts = st.splitWhitespace
      result.dir = if parts.len > 1: parts[1].toUpperAscii else: "TD"
      if result.dir notin ["TD", "TB", "BT", "LR", "RL"]: result.dir = "TD"
      continue
    case w
    of "subgraph":
      var rest = st[8 .. ^1].strip
      var title = rest
      let b = rest.find('[')
      if b > 0 and rest.endsWith("]"): title = rest[b + 1 .. ^2]
      result.groups.add FGroup(title: unquote(title),
                               parent: if result.stack.len > 0: result.stack[^1] else: -1)
      result.stack.add result.groups.high
    of "end":
      if result.stack.len > 0: discard result.stack.pop()
    of "direction", "classdef", "class", "style", "linkstyle", "click", "acctitle", "accdescr":
      discard
    else:
      var i = 0
      var prev = result.readNodes(st, i)
      if prev.len == 0: continue
      while true:
        var e: FEdge
        if not readEdge(st, i, e): break
        let next = result.readNodes(st, i)
        if next.len == 0: break
        for a in prev:
          for b in next:
            var x = e
            x.a = a
            x.b = b
            result.edges.add x
        prev = next

# ---- state, class and entity diagrams (0.99.39): read into a flowchart's nodes and links ----------

proc readDir(st: string; f: var Flow) =
  let p = st.splitWhitespace
  if p.len > 1 and p[1].toUpperAscii in ["TD", "TB", "BT", "LR", "RL"]: f.dir = p[1].toUpperAscii

proc parseState(src: string): Flow =
  ## (`[*]` a start where a link leaves it, an end where one comes to it -- each group its own;
  ## a state with states in it a group, a link to it going to its start; `<<choice>>` a diamond,
  ## `<<fork>>` and `<<join>>` a bar; notes and `--` left out)
  var f = Flow(dir: "TB")
  var ids: seq[string]
  var where: Table[string, int]            # (the group a state was first named in)
  var labels: Table[string, seq[string]]
  var shapes: Table[string, Shape]
  var composite: Table[string, int]        # (a state with states in it: its group)
  var raw: seq[(string, string, string)]
  var stack: seq[int]
  var first = true
  var inNote = false
  template curGroup: int = (if stack.len > 0: stack[^1] else: -1)
  template mention(id: string) =
    if id.len > 0 and id notin where:
      where[id] = curGroup
      ids.add id
  for st in statements(src):
    if first:
      first = false
      continue
    let w = firstWord(st)
    if inNote:
      if st.toLowerAscii == "end note": inNote = false
      continue
    if w == "note":
      if ':' notin st: inNote = true
      continue
    if w in ["direction"]:
      readDir(st, f)
      continue
    if st == "}":
      if stack.len > 0: discard stack.pop()
      continue
    if st == "--" or w in ["classdef", "class", "style", "click", "acctitle", "accdescr"]: continue
    if w == "state":
      var rest = st[5 .. ^1].strip
      let opens = rest.endsWith("{")
      if opens: rest = rest[0 .. ^2].strip
      var shape = shRound
      for (tag, sh) in [("<<choice>>", shDiamond), ("<<fork>>", shBar), ("<<join>>", shBar)]:
        if rest.endsWith(tag):
          rest = rest[0 ..< rest.len - tag.len].strip
          shape = sh
      var id = rest
      var label = ""
      if rest.startsWith("\""):
        let q = rest.find('"', 1)
        if q > 0:
          label = rest[1 ..< q]
          let after = rest[q + 1 .. ^1].strip
          id = if after.toLowerAscii.startsWith("as "): after[3 .. ^1].strip else: label
      else:
        let k = rest.find(" as ")
        if k > 0:
          id = rest[0 ..< k].strip
          label = unquote(rest[k + 4 .. ^1])
      if id.len == 0: continue
      mention(id)
      if label.len > 0: labels[id] = labelLines(label)
      if shape != shRound: shapes[id] = shape
      if opens:
        f.groups.add FGroup(title: if label.len > 0: label else: id, parent: curGroup)
        composite[id] = f.groups.high
        stack.add f.groups.high
      continue
    let arrow = st.find("-->")
    if arrow > 0:
      let a = st[0 ..< arrow].strip
      var rest = st[arrow + 3 .. ^1]
      var words = ""
      let c = rest.find(':')
      if c >= 0:
        words = rest[c + 1 .. ^1].strip
        rest = rest[0 ..< c]
      let b = rest.strip
      let ida = if a == "[*]": "[*]>" & $curGroup else: a
      let idb = if b == "[*]": "[*]<" & $curGroup else: b
      mention(ida)
      mention(idb)
      raw.add (ida, idb, words)
      continue
    let c = st.find(':')
    if c > 0:
      # (`Id : words`: what the state says, under its name the first time, then more lines)
      let id = st[0 ..< c].strip
      mention(id)
      let more = labelLines(st[c + 1 .. ^1].strip)
      if id in labels and labels[id] != @[id]: labels[id].add more
      else: labels[id] = more
    elif st.allCharsInSet(IdentChars + {'-', '.'}): mention(st)
  for id in ids:
    if id in composite: continue
    var n = FNode(id: id, group: where[id], shape: shRound, lines: labels.getOrDefault(id, @[id]))
    if id.startsWith("[*]>"): (n.shape = shStart; n.lines = @[""])
    elif id.startsWith("[*]<"): (n.shape = shEnd; n.lines = @[""])
    elif id in shapes:
      n.shape = shapes[id]
      if id notin labels: n.lines = @[""]
    f.byId[id] = f.nodes.len
    f.nodes.add n
  proc endOf(f: Flow; composite: Table[string, int]; id: string; arriving: bool): int =
    if id in f.byId: return f.byId[id]
    if id notin composite: return -1
    let g = composite[id]
    let key = (if arriving: "[*]>" else: "[*]<") & $g
    if key in f.byId: return f.byId[key]
    if arriving:
      for k in 0 ..< f.nodes.len:
        if f.nodes[k].group == g: return k
    else:
      for k in countdown(f.nodes.high, 0):
        if f.nodes[k].group == g: return k
    -1
  for (a, b, words) in raw:
    let x = endOf(f, composite, a, false)
    let y = endOf(f, composite, b, true)
    if x >= 0 and y >= 0: f.edges.add FEdge(a: x, b: y, label: words, head: emArrow)
  f

proc generics(s: string): string =
  ## (`List~int~` as `List<int>`)
  var open = false
  for c in s:
    if c == '~':
      result.add(if open: '>' else: '<')
      open = not open
    else: result.add c

type Rel = object
  a, b, aCard, bCard, label: string
  tail, head: EndMark
  dash: bool

proc cardOf(m: string): string =
  ## (an entity relation's end: crow's feet as words)
  case m
  of "|o", "o|": "0..1"
  of "||": "1"
  of "}o", "o{": "0..*"
  of "}|", "|{": "1..*"
  else: ""

proc readRelation(st: string; er: bool; r: var Rel): bool =
  ## (`A "1" <|-- "*" B : words`; an entity's `A ||--o{ B : words`)
  var quoted = false
  var at = -1
  for i in 0 ..< st.len - 1:
    if st[i] == '"': quoted = not quoted
    elif not quoted and st[i] in {'-', '.'} and st[i + 1] == st[i]:
      at = i
      break
  if at < 0: return false
  var e = at + 2
  while e < st.len and st[e] == st[at]: inc e
  r.dash = st[at] == '.'
  var l = at
  if er:
    if l < 2 or e + 2 > st.len: return false
    r.aCard = cardOf(st[l - 2 ..< l])
    r.bCard = cardOf(st[e ..< e + 2])
    if r.aCard.len == 0 or r.bCard.len == 0: return false
    l -= 2
    e += 2
  else:
    template sep(k: int): bool = k < 0 or k >= st.len or st[k] in Whitespace or st[k] == '"'
    if l >= 2 and st[l - 2 ..< l] == "<|": (r.tail = emTriangle; l -= 2)
    elif l >= 1 and st[l - 1] == '*': (r.tail = emDiamond; dec l)
    elif l >= 1 and st[l - 1] == '<': (r.tail = emArrow; dec l)
    elif l >= 1 and st[l - 1] == 'o' and sep(l - 2): (r.tail = emDiamondOpen; dec l)
    if e + 2 <= st.len and st[e ..< e + 2] == "|>": (r.head = emTriangle; e += 2)
    elif e < st.len and st[e] == '*': (r.head = emDiamond; inc e)
    elif e < st.len and st[e] == '>': (r.head = emArrow; inc e)
    elif e < st.len and st[e] == 'o' and sep(e + 1): (r.head = emDiamondOpen; inc e)
  var left = st[0 ..< l].strip
  var right = st[e .. ^1]
  let c = right.find(':')
  if c >= 0:
    r.label = unquote(right[c + 1 .. ^1])
    right = right[0 ..< c]
  right = right.strip
  if not er and left.endsWith("\""):
    let q = left.rfind('"', last = left.len - 2)
    if q >= 0:
      r.aCard = left[q + 1 .. ^2]
      left = left[0 ..< q].strip
  if not er and right.startsWith("\""):
    let q = right.find('"', 1)
    if q > 0:
      r.bCard = right[1 ..< q]
      right = right[q + 1 .. ^1].strip
  r.a = left
  r.b = right
  r.a.len > 0 and r.b.len > 0

proc classNode(f: var Flow; raw: string): int =
  ## (`Name`, `Name~T~`, `Name["Label"]`, `` `Name` ``, `Name:::style`)
  var id = raw.strip
  let st = id.find(":::")
  if st >= 0: id = id[0 ..< st].strip
  var label = ""
  let b = id.find('[')
  if b > 0 and id.endsWith("]"):
    label = unquote(id[b + 1 .. ^2])
    id = id[0 ..< b].strip
  id = id.strip(chars = {'`'})
  var shown = id
  let g = id.find('~')
  if g > 0:
    shown = generics(id)
    id = id[0 ..< g]
  if id.len == 0: return -1
  result = f.nodeOf(id)
  f.nodes[result].bold = true
  if label.len > 0: f.nodes[result].lines = labelLines(label)
  elif g > 0: f.nodes[result].lines = @[shown]

proc addMember(f: var Flow; n: int; m: string) =
  let t = generics(m.strip)
  if t.len == 0: return
  if f.nodes[n].parts.len < 2: f.nodes[n].parts.setLen(2)
  f.nodes[n].parts[if '(' in t: 1 else: 0].add t

proc parseClass(src: string): Flow =
  ## (classes, their fields and methods -- a body or `Name : member` --, `<<interface>>`; the
  ## relations with their ends' marks, numbers and words; notes, styles and links left out)
  var f = Flow(dir: "TB")
  var open = -1
  var first = true
  for st in statements(src):
    if first:
      first = false
      continue
    let w = firstWord(st)
    if open >= 0:
      if st == "}": open = -1
      elif st.startsWith("<<") and st.endsWith(">>"): f.nodes[open].anno = st[2 .. ^3].strip
      else: f.addMember(open, st)
      continue
    if w == "direction":
      readDir(st, f)
      continue
    if w in ["note", "classdef", "cssclass", "style", "click", "callback", "link", "acctitle",
             "accdescr", "namespace"] or st == "}":
      continue
    if w == "class":
      var rest = st[5 .. ^1].strip
      let opens = rest.endsWith("{")
      if opens: rest = rest[0 .. ^2].strip
      let n = f.classNode(rest)
      if n >= 0 and opens:
        open = n
        if f.nodes[n].parts.len < 2: f.nodes[n].parts.setLen(2)
      continue
    if st.startsWith("<<"):
      let k = st.find(">>")
      if k > 0:
        let n = f.classNode(st[k + 2 .. ^1])
        if n >= 0: f.nodes[n].anno = st[2 ..< k].strip
      continue
    var r: Rel
    if readRelation(st, false, r):
      let a = f.classNode(r.a)
      let b = f.classNode(r.b)
      if a >= 0 and b >= 0:
        f.edges.add FEdge(a: a, b: b, label: r.label, dash: r.dash, head: r.head, tail: r.tail,
                          aText: r.aCard, bText: r.bCard)
      continue
    let c = st.find(':')
    if c > 0:
      let n = f.classNode(st[0 ..< c])
      if n >= 0: f.addMember(n, st[c + 1 .. ^1])
  f

proc parseEr(src: string): Flow =
  ## (entities, their attributes -- `type name PK "comment"`, the comment left out --, the
  ## relations: crow's feet as their numbers, `..` dashed)
  var f = Flow(dir: "TB")
  var open = -1
  var first = true
  for st in statements(src):
    if first:
      first = false
      continue
    if open >= 0:
      if st == "}": open = -1
      else:
        var t = st
        let q = t.find('"')
        if q > 0: t = t[0 ..< q]
        let words = t.splitWhitespace
        if words.len > 0:
          if f.nodes[open].parts.len < 1: f.nodes[open].parts.setLen(1)
          f.nodes[open].parts[0].add words.join(" ")
      continue
    if firstWord(st) == "direction":
      readDir(st, f)
      continue
    var r: Rel
    if readRelation(st, true, r):
      let a = f.classNode(r.a)
      let b = f.classNode(r.b)
      if a >= 0 and b >= 0:
        f.edges.add FEdge(a: a, b: b, label: r.label, dash: r.dash, aText: r.aCard, bText: r.bCard)
      continue
    if st.endsWith("{"):
      let n = f.classNode(st[0 .. ^2])
      if n >= 0:
        open = n
        if f.nodes[n].parts.len < 1: f.nodes[n].parts.setLen(1)
    elif st.allCharsInSet(IdentChars + {'-'}): discard f.classNode(st)
  f

proc annoLine(n: FNode): string = (if n.anno.len > 0: "\u00AB" & n.anno & "\u00BB" else: "")

proc titleHeight(n: FNode; s: float): float =
  ## (a class's or an entity's name, its `<<interface>>` over it)
  textSize(n.lines, s, true)[1] + (if n.anno.len > 0: lh(s * 0.85) else: 0.0)

proc partHeight(p: seq[string]; s: float): float = float(max(1, p.len)) * lh(s * 0.92) + 6 * s

proc sizeNodes(f: var Flow; s: float) =
  let padX = 14 * s
  let padY = 8 * s
  for n in f.nodes.mitems:
    if n.bold:
      # (0.99.39: a class or an entity -- its name bold, its parts under it, each left aligned)
      var w = max(textSize(n.lines, s, true)[0], tw(annoLine(n), s * 0.85))
      var h = titleHeight(n, s) + 2 * padY
      for p in n.parts:
        w = max(w, textSize(p, s * 0.92)[0])
        h += partHeight(p, s)
      (n.w, n.h) = (max(w + 2 * padX, 60 * s), h)
      continue
    let (w, h) = textSize(n.lines, s)
    case n.shape
    of shStart, shEnd:
      (n.w, n.h) = (16 * s, 16 * s)
      continue
    of shBar:
      (n.w, n.h) = if f.dir in ["LR", "RL"]: (7 * s, 60 * s) else: (60 * s, 7 * s)
      continue
    of shDiamond:
      if n.lines == @[""]:
        (n.w, n.h) = (24 * s, 24 * s)          # (a choice: a small diamond, no words)
        continue
      (n.w, n.h) = (w * 1.5 + 2 * padX, h * 2.4 + 2 * padY)
    of shCircle:
      let d = max(w, h) + 2 * padY + 6 * s
      (n.w, n.h) = (d, d)
    of shHexagon: (n.w, n.h) = (w + 2 * padX + (h + 2 * padY) * 0.6, h + 2 * padY)
    of shStadium: (n.w, n.h) = (w + 2 * padX + (h + 2 * padY) * 0.4, h + 2 * padY)
    of shFlag: (n.w, n.h) = (w + 2 * padX + (h + 2 * padY) * 0.35, h + 2 * padY)
    of shSubroutine: (n.w, n.h) = (w + 2 * padX + 12 * s, h + 2 * padY)
    of shDatabase: (n.w, n.h) = (w + 2 * padX, h + 2 * padY + 10 * s)
    else: (n.w, n.h) = (w + 2 * padX, h + 2 * padY)
    n.w = max(n.w, 40 * s)

proc rankNodes(f: var Flow) =
  ## (each node's layer: the longest way to it, a cycle's back links turned round; the nodes that
  ## only lead somewhere moved next to what they lead to; dummies on links that skip layers)
  let n = f.nodes.len
  var outs = newSeq[seq[int]](n)
  for k, e in f.edges:
    if e.a != e.b: outs[e.a].add k
  var state = newSeq[int](n)
  proc visit(v: int; f: var Flow; outs: seq[seq[int]]; state: var seq[int]) =
    state[v] = 1
    for k in outs[v]:
      let w = f.edges[k].b
      if state[w] == 1: f.edges[k].rev = true
      elif state[w] == 0: visit(w, f, outs, state)
    state[v] = 2
  for v in 0 ..< n:
    if state[v] == 0: visit(v, f, outs, state)
  var preds = newSeq[seq[int]](n)
  var succ = newSeq[seq[int]](n)
  var indeg = newSeq[int](n)
  for e in f.edges:
    if e.a == e.b: continue
    let (u, v) = if e.rev: (e.b, e.a) else: (e.a, e.b)
    succ[u].add v
    preds[v].add u
    inc indeg[v]
  var order: seq[int]
  var q: seq[int]
  for v in 0 ..< n:
    if indeg[v] == 0: q.add v
  var qi = 0
  while qi < q.len:
    let v = q[qi]
    inc qi
    order.add v
    for w in succ[v]:
      f.nodes[w].rank = max(f.nodes[w].rank, f.nodes[v].rank + 1)
      dec indeg[w]
      if indeg[w] == 0: q.add w
  for k in countdown(order.high, 0):
    let v = order[k]
    if preds[v].len == 0 and succ[v].len > 0:
      var lo = high(int)
      for w in succ[v]: lo = min(lo, f.nodes[w].rank)
      f.nodes[v].rank = max(f.nodes[v].rank, lo - 1)
  for e in f.edges.mitems:
    if e.a == e.b: continue
    let (u, v) = if e.rev: (e.b, e.a) else: (e.a, e.b)
    e.path = @[u]
    let (r0, r1) = (f.nodes[u].rank + 1, f.nodes[v].rank)   # (read before the adds: an iterator reads its bounds in place)
    for r in r0 ..< r1:
      f.nodes.add FNode(dummy: true, rank: r, group: -1)
      e.path.add f.nodes.high
    e.path.add v

proc placeNodes(f: var Flow; s: float; gapCross, gapMain: float) =
  let n = f.nodes.len
  var top = 0
  for v in f.nodes: top = max(top, v.rank)
  var layers = newSeq[seq[int]](top + 1)
  for v in 0 ..< n: layers[f.nodes[v].rank].add v
  var up = newSeq[seq[int]](n)       # (the nodes a layer before, joined to it)
  var down = newSeq[seq[int]](n)
  for e in f.edges:
    for k in 0 ..< e.path.len - 1:
      down[e.path[k]].add e.path[k + 1]
      up[e.path[k + 1]].add e.path[k]
  proc renumber(layers: seq[seq[int]]; f: var Flow) =
    for L in layers:
      for k, v in L: f.nodes[v].order = k
  renumber(layers, f)
  # (the order in each layer: the mean place of its neighbours, a few times down and up)
  for round in 0 ..< 6:
    let goDown = round mod 2 == 0
    for li in (if goDown: 1 else: 0) .. (if goDown: top else: top - 1):
      let r = if goDown: li else: top - 1 - li
      var keys: seq[(float, int, int)]
      for k, v in layers[r]:
        let nb = if goDown: up[v] else: down[v]
        var key = float(k)
        if nb.len > 0:
          var sum = 0.0
          for w in nb: sum += float(f.nodes[w].order)
          key = sum / float(nb.len)
        keys.add (key, k, v)
      keys.sort(proc (a, b: (float, int, int)): int =
        result = cmp(a[0], b[0])
        if result == 0: result = cmp(a[1], b[1]))
      for k in 0 ..< keys.len: layers[r][k] = keys[k][2]
      renumber(layers, f)
  let vertical = f.dir in ["TD", "TB", "BT"]
  proc crossSize(v: FNode; vertical: bool; s: float): float =
    if v.dummy: 6 * s elif vertical: v.w else: v.h
  proc mainSize(v: FNode; vertical: bool): float =
    if v.dummy: 0.0 elif vertical: v.h else: v.w
  # (along each layer: packed, then each moved toward its neighbours' middle, keeping order)
  for L in layers:
    var at = 0.0
    for v in L:
      let sz = crossSize(f.nodes[v], vertical, s)
      f.nodes[v].cross = at + sz / 2
      at += sz + gapCross
  for round in 0 ..< 8:
    for li in 0 .. top:
      let r = if round mod 2 == 0: li else: top - li
      let L = layers[r]
      if L.len == 0: continue
      var want = newSeq[float](L.len)
      for k, v in L:
        let nb = up[v] & down[v]
        if nb.len == 0: want[k] = f.nodes[v].cross
        else:
          var sum = 0.0
          for w in nb: sum += f.nodes[w].cross
          want[k] = sum / float(nb.len)
      var left = newSeq[float](L.len)
      var right = newSeq[float](L.len)
      for k, v in L:
        left[k] = want[k]
        if k > 0:
          let need = crossSize(f.nodes[L[k - 1]], vertical, s) / 2 + gapCross +
                     crossSize(f.nodes[v], vertical, s) / 2
          left[k] = max(left[k], left[k - 1] + need)
      for k in countdown(L.high, 0):
        right[k] = want[k]
        if k < L.high:
          let need = crossSize(f.nodes[L[k + 1]], vertical, s) / 2 + gapCross +
                     crossSize(f.nodes[L[k]], vertical, s) / 2
          right[k] = min(right[k], right[k + 1] - need)
      for k, v in L: f.nodes[v].cross = (left[k] + right[k]) / 2
  # (across the layers: each as deep as its deepest node)
  var at = 0.0
  for L in layers:
    var deep = 0.0
    for v in L: deep = max(deep, mainSize(f.nodes[v], vertical))
    for v in L: f.nodes[v].main = at + deep / 2
    at += deep + gapMain

proc borderPoint(v: FNode; cx, cy, px, py: float): (float, float) =
  ## (where the line from a node's middle toward (px, py) leaves its shape)
  let dx = px - cx
  let dy = py - cy
  if v.dummy or (dx == 0 and dy == 0): return (cx, cy)
  let hw = v.w / 2
  let hh = v.h / 2
  var t: float
  case v.shape
  of shDiamond: t = 1 / (abs(dx) / hw + abs(dy) / hh)
  of shCircle, shStart, shEnd: t = hw / sqrt(dx * dx + dy * dy)
  else: t = min(if dx != 0: hw / abs(dx) else: Inf, if dy != 0: hh / abs(dy) else: Inf)
  (cx + dx * t, cy + dy * t)

proc layoutGraph(read: sink Flow; kind: MermaidKind; s: float): MermaidDiagram =
  ## (a flowchart laid out in layers; a state, class or entity diagram read into one, 0.99.39)
  var f = read
  let real = f.nodes.len
  if real == 0: return MermaidDiagram(kind: mkNone)
  f.sizeNodes(s)
  f.rankNodes()
  var labels = false
  for e in f.edges:
    if e.label.len > 0: labels = true
  let vertical = f.dir in ["TD", "TB", "BT"]
  let gapCross = (if vertical: 26.0 else: 18.0) * s
  var gapMain = (if vertical: 34.0 else: 44.0) * s
  if labels: gapMain += lh(s * 0.92) + (if vertical: 4 * s else: 30 * s)
  if f.groups.len > 0: gapMain += lh(s) + 8 * s
  var ends = false
  for e in f.edges:
    if e.aText.len > 0 or e.bText.len > 0: ends = true
  if ends: gapMain += lh(s * 0.85) + 6 * s
  f.placeNodes(s, gapCross, gapMain)
  var deepest = 0.0
  for v in f.nodes: deepest = max(deepest, v.main)
  proc xy(v: FNode): (float, float) =
    let m = if f.dir in ["BT", "RL"]: deepest - v.main else: v.main
    if vertical: (v.cross, m) else: (m, v.cross)
  var ops: seq[MOp]
  # (subgraphs: their frames behind, the inner ones after the outer)
  var boxes = newSeq[(float, float, float, float)](f.groups.len)
  for g in 0 ..< f.groups.len: boxes[g] = (Inf, Inf, -Inf, -Inf)
  let pad = 10 * s
  let titleH = lh(s * 0.92) + 6 * s
  var depthOf = newSeq[int](f.groups.len)
  for g in 0 ..< f.groups.len:
    var p = f.groups[g].parent
    while p >= 0:
      inc depthOf[g]
      p = f.groups[p].parent
  var byDepth = toSeq(0 ..< f.groups.len)
  byDepth.sort(proc (a, b: int): int = cmp(depthOf[b], depthOf[a]))
  for v in 0 ..< real:
    let g = f.nodes[v].group
    if g < 0: continue
    let (cx, cy) = xy(f.nodes[v])
    let n = f.nodes[v]
    boxes[g] = (min(boxes[g][0], cx - n.w / 2), min(boxes[g][1], cy - n.h / 2),
                max(boxes[g][2], cx + n.w / 2), max(boxes[g][3], cy + n.h / 2))
  for g in byDepth:
    if boxes[g][0] == Inf: continue
    let p = f.groups[g].parent
    var b = boxes[g]
    b = (b[0] - pad, b[1] - pad - titleH, b[2] + pad, b[3] + pad)
    b[2] = max(b[2], b[0] + tw(f.groups[g].title, s * 0.92, true) + 2 * pad)
    boxes[g] = b
    if p >= 0:
      boxes[p] = (min(boxes[p][0], b[0]), min(boxes[p][1], b[1]), max(boxes[p][2], b[2]), max(boxes[p][3], b[3]))
  var outerFirst = byDepth
  outerFirst.reverse()
  for g in outerFirst:
    let b = boxes[g]
    if b[0] == Inf: continue
    ops.addShape(shBox, b[0], b[1], b[2] - b[0], b[3] - b[1], tBand, tFrame)
    ops.addText(f.groups[g].title, b[0] + pad, b[1] + 3 * s, s * 0.92, tText, bold = true)
  # links
  var labelOps: seq[MOp]
  var pairs: Table[(int, int), int]
  for e in f.edges:
    let na = f.nodes[e.a]
    if e.a == e.b:
      let (cx, cy) = xy(na)
      let r = 16 * s
      let pts = if vertical: @[(cx + na.w / 2, cy - na.h / 4), (cx + na.w / 2 + r, cy - na.h / 4),
                               (cx + na.w / 2 + r, cy + na.h / 4), (cx + na.w / 2, cy + na.h / 4)]
                else: @[(cx - na.w / 4, cy + na.h / 2), (cx - na.w / 4, cy + na.h / 2 + r),
                        (cx + na.w / 4, cy + na.h / 2 + r), (cx + na.w / 4, cy + na.h / 2)]
      ops.addLine(pts, tLine, if e.thick: 2.6 * s else: 1.3 * s, e.dash, e.head, e.tail)
      if e.label.len > 0:
        let (lw, lhh) = textSize(labelLines(e.label), s * 0.92)
        let (mx, my) = if vertical: (cx + na.w / 2 + r + 4 * s + lw / 2, cy - lhh / 2)
                       else: (cx, cy + na.h / 2 + r + 2 * s)
        labelOps.addLines(labelLines(e.label), mx, my, s * 0.92, tText)
      continue
    var pts: seq[(float, float)]
    for v in e.path: pts.add xy(f.nodes[v])
    let a = f.nodes[e.path[0]]
    let b = f.nodes[e.path[^1]]
    let pair = (min(e.a, e.b), max(e.a, e.b))
    let again = pairs.getOrDefault(pair)
    pairs[pair] = again + 1
    if again > 0 and pts.len == 2:
      # (a second link between the same two: bent aside, the next to the other side)
      let (mx, my) = ((pts[0][0] + pts[1][0]) / 2, (pts[0][1] + pts[1][1]) / 2)
      let (dx, dy) = (pts[1][0] - pts[0][0], pts[1][1] - pts[0][1])
      let l = max(0.001, sqrt(dx * dx + dy * dy))
      # (0.99.39: words on it, as far aside as they are wide: the straight one's beside them)
      let room = if e.label.len > 0: max(16 * s, textSize(labelLines(e.label), s * 0.92)[0] + 8 * s) else: 16 * s
      let off = room * float((again + 1) div 2) * (if again mod 2 == 1: 1.0 else: -1.0)
      pts.insert((mx - dy / l * off, my + dx / l * off), 1)
    pts[0] = borderPoint(a, pts[0][0], pts[0][1], pts[1][0], pts[1][1])
    pts[^1] = borderPoint(b, pts[^1][0], pts[^1][1], pts[^2][0], pts[^2][1])
    if e.rev: pts.reverse()
    ops.addLine(pts, tLine, if e.thick: 2.6 * s else: 1.3 * s, e.dash, e.head, e.tail)
    # (0.99.39: the words at its ends -- a relation's numbers -- beside the line, off its end)
    for (txt, tip, nxt) in [(e.aText, pts[0], pts[1]), (e.bText, pts[^1], pts[^2])]:
      if txt.len == 0: continue
      let (dx, dy) = (nxt[0] - tip[0], nxt[1] - tip[1])
      let l = max(0.001, sqrt(dx * dx + dy * dy))
      let (ux, uy) = (dx / l, dy / l)
      let tw0 = tw(txt, s * 0.85)
      let along = 14 * s + (if abs(ux) > 0.5: tw0 / 2 else: lh(s * 0.85) / 2)
      let cx = tip[0] + ux * along - uy * (8 * s + tw0 / 2)
      let cy = tip[1] + uy * along + ux * (6 * s + lh(s * 0.85) / 2)
      labelOps.addText(txt, cx - tw0 / 2, cy - lh(s * 0.85) / 2, s * 0.85, tMuted)
    if e.label.len > 0:
      let ls = labelLines(e.label)
      let (lw, lhh) = textSize(ls, s * 0.92)
      var mx, my: float
      if pts.len > 2:
        (mx, my) = pts[pts.len div 2]
      else:
        (mx, my) = ((pts[0][0] + pts[1][0]) / 2, (pts[0][1] + pts[1][1]) / 2)
      labelOps.addShape(shBox, mx - lw / 2 - 3 * s, my - lhh / 2 - 1 * s, lw + 6 * s, lhh + 2 * s,
                        tBack, tNone)
      labelOps.addLines(ls, mx, my - lhh / 2, s * 0.92, tText)
  # nodes
  for v in 0 ..< real:
    let n = f.nodes[v]
    let (cx, cy) = xy(n)
    let (x0, y0) = (cx - n.w / 2, cy - n.h / 2)
    if n.bold:
      # (0.99.39: a class or an entity: its name, then each part under a line)
      ops.addShape(shBox, x0, y0, n.w, n.h)
      var yy = y0 + 8 * s
      if n.anno.len > 0:
        ops.addLines(@[annoLine(n)], cx, yy, s * 0.85, tMuted)
        yy += lh(s * 0.85)
      ops.addLines(n.lines, cx, yy, s, tText, bold = true)
      yy = y0 + titleHeight(n, s) + 16 * s
      for p in n.parts:
        ops.addLine(@[(x0, yy), (x0 + n.w, yy)], tEdge, 1.0 * s)
        var ly = yy + 3 * s
        for l in p:
          ops.addText(l, x0 + 10 * s, ly, s * 0.92)
          ly += lh(s * 0.92)
        yy += partHeight(p, s)
      continue
    case n.shape
    of shStart:
      ops.addShape(shDot, x0, y0, n.w, n.h, tLine, tNone)
      continue
    of shEnd:
      ops.addShape(shCircle, x0, y0, n.w, n.h, tBack, tLine, width = 1.4 * s)
      ops.addShape(shDot, x0 + 4 * s, y0 + 4 * s, n.w - 8 * s, n.h - 8 * s, tLine, tNone)
      continue
    of shBar:
      ops.addShape(shNote, x0, y0, n.w, n.h, tLine, tNone)
      continue
    else: discard
    ops.addShape(n.shape, x0, y0, n.w, n.h)
    let (_, th) = textSize(n.lines, s)
    let top = cy - th / 2 + (if n.shape == shDatabase: 4 * s else: 0.0)
    ops.addLines(n.lines, cx + (if n.shape == shFlag: n.h * 0.12 else: 0.0), top, s)
  ops.add labelOps
  finish(kind, ops, 4 * s)

proc layoutFlow(src: string; s: float): MermaidDiagram =
  layoutGraph(parseFlow(src), mkFlowchart, s)

# ---- sequence diagrams ---------------------------------------------------------------------------

type
  SPart = object
    id: string
    lines: seq[string]
    actor: bool
  SEventKind = enum seMsg, seNote, seOpen, seElse, seEnd
  SEvent = object
    kind: SEventKind
    a, b: int                 # message: from, to; note: the participants it is by
    text: string
    dash: bool
    head, tail: EndMark
    side: int                 # note: -1 left of, 1 right of, 0 over
    word: string              # a block's keyword

proc partOf(parts: var seq[SPart]; byId: var Table[string, int]; id: string): int =
  if id in byId: return byId[id]
  parts.add SPart(id: id, lines: @[id])
  byId[id] = parts.high
  parts.high

proc layoutSequence(src: string; s: float): MermaidDiagram =
  var parts: seq[SPart]
  var byId: Table[string, int]
  var events: seq[SEvent]
  var numbered = false
  var title = ""
  const arrows = ["<<-->>", "<<->>", "-->>", "->>", "--x", "-x", "--)", "-)", "-->", "->"]
  var first = true
  for st in statements(src):
    if first:
      first = false
      continue
    let w = firstWord(st)
    case w
    of "participant", "actor":
      var rest = st[w.len .. ^1].strip
      var id = rest
      var label = rest
      let k = rest.find(" as ")
      if k > 0:
        id = rest[0 ..< k].strip
        label = rest[k + 4 .. ^1].strip
      let p = partOf(parts, byId, id)
      parts[p].lines = labelLines(unquote(label))
      parts[p].actor = w == "actor"
    of "autonumber": numbered = true
    of "title": title = st[5 .. ^1].strip
    of "activate", "deactivate", "create", "destroy", "links", "link", "properties", "details": discard
    of "note":
      let colon = st.find(':')
      if colon < 0: continue
      let head = st[4 ..< colon].strip.toLowerAscii
      let text = st[colon + 1 .. ^1].strip
      var side = 0
      var who = ""
      if head.startsWith("left of"): (side = -1; who = st[4 ..< colon].strip[7 .. ^1])
      elif head.startsWith("right of"): (side = 1; who = st[4 ..< colon].strip[8 .. ^1])
      elif head.startsWith("over"): (side = 0; who = st[4 ..< colon].strip[4 .. ^1])
      else: continue
      let names = who.split(',')
      let a = partOf(parts, byId, names[0].strip)
      let b = if names.len > 1: partOf(parts, byId, names[1].strip) else: a
      events.add SEvent(kind: seNote, a: min(a, b), b: max(a, b), side: side, text: text)
    of "loop", "alt", "opt", "par", "critical", "break", "rect", "box":
      events.add SEvent(kind: seOpen, word: w, text: st[w.len .. ^1].strip)
    of "else", "and", "option":
      events.add SEvent(kind: seElse, word: w, text: st[w.len .. ^1].strip)
    of "end": events.add SEvent(kind: seEnd)
    else:
      var at = -1
      var arrow = ""
      for a in arrows:
        let k = st.find(a)
        if k > 0 and (at < 0 or k < at or (k == at and a.len > arrow.len)):
          at = k
          arrow = a
      if at < 0: continue
      let colon = st.find(':', at + arrow.len)
      let left = st[0 ..< at].strip
      var right = (if colon > 0: st[at + arrow.len ..< colon] else: st[at + arrow.len .. ^1]).strip
      while right.len > 0 and right[0] in {'+', '-'}: right = right[1 .. ^1].strip
      if left.len == 0 or right.len == 0: continue
      let a = partOf(parts, byId, left)
      let b = partOf(parts, byId, right)
      var e = SEvent(kind: seMsg, a: a, b: b, text: if colon > 0: st[colon + 1 .. ^1].strip else: "",
                     dash: arrow.startsWith("--") or arrow.startsWith("<<--"))
      e.head = if 'x' in arrow: emCross elif ')' in arrow: emOpen elif ">>" in arrow: emArrow else: emNone
      if arrow.startsWith("<<"): e.tail = emArrow
      events.add e
  if parts.len == 0: return MermaidDiagram(kind: mkNone)
  let padX = 12 * s
  let padY = 7 * s
  let ms = s * 0.92                     # (the messages' and notes' words)
  let n = parts.len
  var boxW = newSeq[float](n)
  var boxH = 0.0
  for k, p in parts:
    let (w, h) = textSize(p.lines, s)
    boxW[k] = if p.actor: max(w, 36 * s) else: max(w + 2 * padX, 72 * s)
    boxH = max(boxH, if p.actor: 34 * s + h else: h + 2 * padY)
  var d = newSeq[float](max(0, n - 1))
  for k in 0 ..< n - 1: d[k] = boxW[k] / 2 + 40 * s + boxW[k + 1] / 2
  var leftM = boxW[0] / 2
  var rightM = boxW[^1] / 2
  proc span(d: seq[float]; a, b: int): float =
    for k in a ..< b: result += d[k]
  for e in events:
    case e.kind
    of seMsg:
      var w = 0.0
      for l in labelLines(e.text): w = max(w, tw(l, ms))
      if numbered: w += 22 * s
      if e.a == e.b:
        if e.a < n - 1: d[e.a] = max(d[e.a], w + 40 * s)
        else: rightM = max(rightM, w + 40 * s)
      else:
        let (a, b) = (min(e.a, e.b), max(e.a, e.b))
        let have = span(d, a, b)
        if have < w + 28 * s: d[b - 1] += w + 28 * s - have
    of seNote:
      let (w, _) = textSize(labelLines(e.text), ms)
      let nw = w + 2 * padX
      if e.side == 1:
        if e.a < n - 1: d[e.a] = max(d[e.a], nw + 24 * s)
        else: rightM = max(rightM, nw + 16 * s)
      elif e.side == -1:
        if e.a > 0: d[e.a - 1] = max(d[e.a - 1], nw + 24 * s)
        else: leftM = max(leftM, nw + 16 * s)
      else:
        if e.a == e.b:
          if e.a == 0: leftM = max(leftM, nw / 2)
          if e.a == n - 1: rightM = max(rightM, nw / 2)
        else:
          let have = span(d, e.a, e.b) + 40 * s
          if have < nw: d[e.b - 1] += nw - have
    else: discard
  var cx = newSeq[float](n)
  cx[0] = leftM + 10 * s
  for k in 1 ..< n: cx[k] = cx[k - 1] + d[k - 1]
  var lifeOps, frameOps, ops: seq[MOp]
  var y = 0.0
  if title.len > 0:
    let tt = labelLines(title)
    ops.addLines(tt, (cx[0] + cx[^1]) / 2, y, s * 1.1, tText, bold = true)
    y += float(tt.len) * lh(s * 1.1) + 10 * s
  let top = y
  proc partBox(ops: var seq[MOp]; k: int; y: float) =
    let p = parts[k]
    if p.actor:
      ops.addShape(shStick, cx[k] - 12 * s, y, 24 * s, 30 * s, tNode, tEdge, width = 1.5 * s)
      ops.addLines(p.lines, cx[k], y + 34 * s, s)
    else:
      ops.addShape(shBox, cx[k] - boxW[k] / 2, y, boxW[k], boxH)
      let (_, h) = textSize(p.lines, s)
      ops.addLines(p.lines, cx[k], y + (boxH - h) / 2, s)
  for k in 0 ..< n: ops.partBox(k, top)
  y = top + boxH + 18 * s
  type Open = tuple[word, text: string; y: float; lo, hi: int; seps: seq[(float, string)]; depth: int]
  var stack: seq[Open]
  var number = 0
  for e in events:
    case e.kind
    of seMsg:
      let ls = if e.text.len > 0: labelLines(e.text) else: @[]
      let th = float(ls.len) * lh(ms)
      if e.a == e.b:
        let x = cx[e.a]
        var tx = x + 8 * s
        if numbered:
          inc number
          ops.addShape(shDot, x - 8 * s, y + th - 4 * s, 16 * s, 16 * s, tEdge, tNone)
          ops.addText($number, x - tw($number, s * 0.75, true) / 2, y + th - 4 * s + (16 * s - lh(s * 0.75)) / 2,
                      s * 0.75, tOnPal, bold = true, pal = -1)
          tx += 10 * s
        for i, l in ls: ops.addText(l, tx, y + float(i) * lh(ms), ms)
        let ly = y + th + 4 * s
        ops.addLine(@[(x, ly), (x + 30 * s, ly), (x + 30 * s, ly + 18 * s), (x, ly + 18 * s)], tLine,
                    1.3 * s, e.dash, e.head, e.tail)
        y = ly + 18 * s + 16 * s
      else:
        let (x0, x1) = (cx[e.a], cx[e.b])
        for i, l in ls: ops.addText(l, (x0 + x1) / 2 - tw(l, ms) / 2, y + float(i) * lh(ms), ms)
        let ly = y + th + 5 * s
        ops.addLine(@[(x0, ly), (x1, ly)], tLine, 1.3 * s, e.dash, e.head, e.tail)
        if numbered:
          inc number
          ops.addShape(shDot, x0 - 8 * s, ly - 8 * s, 16 * s, 16 * s, tEdge, tNone)
          ops.addText($number, x0 - tw($number, s * 0.75, true) / 2, ly - lh(s * 0.75) / 2, s * 0.75,
                      tOnPal, bold = true, pal = -1)
        y = ly + 16 * s
      for o in stack.mitems:
        o.lo = min(o.lo, min(e.a, e.b))
        o.hi = max(o.hi, max(e.a, e.b))
    of seNote:
      let ls = labelLines(e.text)
      let (w, h) = textSize(ls, ms)
      let nw = w + 2 * padX
      let nh = h + 2 * padY
      var x: float
      var width = nw
      case e.side
      of 1: x = cx[e.a] + 10 * s
      of -1: x = cx[e.a] - 10 * s - nw
      else:
        if e.a == e.b:
          width = max(nw, 80 * s)
          x = cx[e.a] - width / 2
        else:
          x = cx[e.a] - 20 * s
          width = max(nw, cx[e.b] - cx[e.a] + 40 * s)
      ops.addShape(shNote, x, y, width, nh, tNote, tFrame)
      ops.addLines(ls, x + width / 2, y + padY, ms)
      y += nh + 12 * s
      for o in stack.mitems:
        o.lo = min(o.lo, e.a)
        o.hi = max(o.hi, e.b)
    of seOpen:
      stack.add (word: e.word, text: e.text, y: y, lo: high(int), hi: -1,
                 seps: newSeq[(float, string)](), depth: stack.len)
      y += lh(ms) + 14 * s
    of seElse:
      if stack.len > 0:
        stack[^1].seps.add (y, e.text)
        y += lh(ms) + 12 * s
    of seEnd:
      if stack.len == 0: continue
      let o = stack.pop()
      if stack.len > 0:
        stack[^1].lo = min(stack[^1].lo, o.lo)
        stack[^1].hi = max(stack[^1].hi, o.hi)
      if o.word == "box": continue
      let (lo, hi) = if o.lo > o.hi: (0, n - 1) else: (o.lo, o.hi)
      let m = max(8 * s, 26 * s - 7 * s * float(o.depth))
      let x0 = cx[lo] - max(boxW[lo] / 2, 30 * s) - m + 10 * s
      let x1 = cx[hi] + max(boxW[hi] / 2, 30 * s) + m - 10 * s
      let bottom = y + 2 * s
      if o.word == "rect":
        frameOps.addShape(shBox, x0, o.y, x1 - x0, bottom - o.y, tBand, tNone)
      else:
        frameOps.addShape(shBox, x0, o.y, x1 - x0, bottom - o.y, tNone, tFrame)
        let tag = o.word
        let tagW = tw(tag, s * 0.8, true) + 14 * s
        let tagH = lh(s * 0.8) + 4 * s
        frameOps.addShape(shTag, x0, o.y, tagW, tagH, tBand, tFrame)
        frameOps.addText(tag, x0 + 6 * s, o.y + 2 * s, s * 0.8, tText, bold = true)
        if o.text.len > 0:
          frameOps.addText("[" & o.text & "]", x0 + tagW + 8 * s, o.y + 2 * s, ms, tText, bold = true)
        for (sy, st) in o.seps:
          frameOps.addLine(@[(x0, sy), (x1, sy)], tFrame, 1.0 * s, dash = true)
          if st.len > 0:
            frameOps.addText("[" & st & "]", (x0 + x1) / 2 - tw("[" & st & "]", ms, true) / 2, sy + 3 * s,
                             ms, tText, bold = true)
      y = bottom + 12 * s
  let lifeEnd = y + 4 * s
  for k in 0 ..< n:
    let y0 = top + (if parts[k].actor: 30 * s else: boxH)
    lifeOps.addLine(@[(cx[k], y0), (cx[k], lifeEnd)], tFrame, 1.0 * s, dash = true)
    ops.partBox(k, lifeEnd)
  finish(mkSequence, lifeOps & frameOps & ops, 4 * s)

# ---- pie charts ----------------------------------------------------------------------------------

proc layoutPie(src: string; s: float; avail: int): MermaidDiagram =
  var title = ""
  var showData = false
  var slices: seq[(string, float)]
  var first = true
  for st in statements(src):
    if first:
      first = false
      let rest = st[3 .. ^1].strip
      if rest.toLowerAscii.startsWith("showdata"): showData = true
      let t = rest.toLowerAscii.find("title")
      if t >= 0: title = rest[t + 5 .. ^1].strip
      continue
    let w = firstWord(st)
    if w == "title": title = st[5 .. ^1].strip
    elif w == "showdata": showData = true
    else:
      let colon = st.rfind(':')
      if colon < 0: continue
      let v = try: parseFloat(st[colon + 1 .. ^1].strip) except ValueError: -1.0
      if v > 0: slices.add (unquote(st[0 ..< colon]), v)
  if slices.len == 0: return MermaidDiagram(kind: mkNone)
  var total = 0.0
  for (_, v) in slices: total += v
  var ops: seq[MOp]
  var legend: seq[string]
  var lw = 0.0
  for (name, v) in slices:
    var t = name
    if showData:
      t.add " ["
      var num = formatFloat(v, ffDecimal, 2)
      num.trimZeros()
      t.add num
      t.add "]"
    legend.add t
    lw = max(lw, tw(t, s))
  let lrow = lh(s) + 6 * s
  var d = 240 * s
  let side = 14 * s + 8 * s + lw
  var below = false
  if avail > 0:
    if d + 30 * s + side > float(avail) - 8 * s:
      if float(avail) - side - 40 * s >= 140 * s: d = float(avail) - side - 40 * s
      else:
        below = true
        d = min(d, float(avail) - 16 * s)
  var y = 0.0
  if title.len > 0:
    let tl = labelLines(title)
    let cxT = if below: d / 2 else: (d + 30 * s + side) / 2
    ops.addLines(tl, cxT, 0, s * 1.15, tText, bold = true)
    y = float(tl.len) * lh(s * 1.15) + 12 * s
  let r = d / 2
  let (cx, cy) = (r, y + r)
  var a = -PI / 2
  for k, (name, v) in slices:
    let b = a + v / total * 2 * PI
    ops.add MOp(kind: okSlice, x: cx, y: cy, w: r, a0: a, a1: b, tone: tPal, pal: k)
    a = b
  a = -PI / 2
  for k, (name, v) in slices:
    let b = a + v / total * 2 * PI
    if slices.len > 1:
      ops.addLine(@[(cx, cy), (cx + cos(a) * r, cy + sin(a) * r)], tBack, 1.5 * s)
    let frac = v / total
    if frac >= 0.045:
      let pc = $int(round(frac * 100)) & "%"
      let m = (a + b) / 2
      let size = s * 0.9
      ops.addText(pc, cx + cos(m) * r * 0.64 - tw(pc, size, true) / 2, cy + sin(m) * r * 0.64 - lh(size) / 2,
                  size, tOnPal, bold = true, pal = k)
    a = b
  let lx = if below: 0.0 else: d + 30 * s
  var ly = if below: cy + r + 16 * s else: cy - float(slices.len) * lrow / 2
  for k, t in legend:
    ops.addShape(shBox, lx, ly + (lrow - 14 * s) / 2, 14 * s, 14 * s, tPal, tNone, pal = k)
    ops.addText(t, lx + 22 * s, ly + (lrow - lh(s)) / 2, s)
    ly += lrow
  finish(mkPie, ops, 6 * s)

# ---- Gantt charts --------------------------------------------------------------------------------

proc dayOf(y, m, d: int): int =
  ## (days since 1970-01-01 of a date: Howard Hinnant's days_from_civil)
  let yy = if m <= 2: y - 1 else: y
  let era = (if yy >= 0: yy else: yy - 399) div 400
  let yoe = yy - era * 400
  let mp = (m + 9) mod 12
  let doy = (153 * mp + 2) div 5 + d - 1
  let doe = yoe * 365 + yoe div 4 - yoe div 100 + doy
  era * 146097 + doe - 719468

proc civilOf(z0: int): (int, int, int) =
  let z = z0 + 719468
  let era = (if z >= 0: z else: z - 146096) div 146097
  let doe = z - era * 146097
  let yoe = (doe - doe div 1460 + doe div 36524 - doe div 146096) div 365
  let doy = doe - (365 * yoe + yoe div 4 - yoe div 100)
  let mp = (5 * doy + 2) div 153
  let d = doy - (153 * mp + 2) div 5 + 1
  let m = if mp < 10: mp + 3 else: mp - 9
  (yoe + era * 400 + (if m <= 2: 1 else: 0), m, d)

proc parseDay(s: string; v: var float): bool =
  ## (YYYY-MM-DD, a time HH:mm after it read too)
  let t = s.strip
  if t.len < 10 or t[4] != '-' or t[7] != '-': return false
  try:
    v = float(dayOf(parseInt(t[0 .. 3]), parseInt(t[5 .. 6]), parseInt(t[8 .. 9])))
    if t.len >= 16 and t[13] == ':':
      v += (float(parseInt(t[11 .. 12])) + float(parseInt(t[14 .. 15])) / 60) / 24
    true
  except ValueError: false

proc parseSpan(s: string; v: var float): bool =
  ## (a length: 3d, 1w, 12h, 30m)
  let t = s.strip.toLowerAscii
  if t.len < 2: return false
  let n = try: parseFloat(t[0 .. ^2]) except ValueError: return false
  case t[^1]
  of 'd': v = n
  of 'w': v = n * 7
  of 'h': v = n / 24
  of 'm': v = n / 1440
  of 's': v = n / 86400
  else: return false
  true

const monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

proc dayText(day: int; fmt: string): string =
  let (y, m, d) = civilOf(day)
  var i = 0
  while i < fmt.len:
    if fmt[i] == '%' and i + 1 < fmt.len:
      case fmt[i + 1]
      of 'Y': result.add $y
      of 'y': result.add ($y)[^2 .. ^1]
      of 'm': result.add align($m, 2, '0')
      of 'd': result.add align($d, 2, '0')
      of 'e': result.add $d
      of 'b': result.add monthNames[m - 1]
      else: discard
      i += 2
    else:
      result.add fmt[i]
      inc i

proc layoutGantt(src: string; s: float; avail: int): MermaidDiagram =
  type Task = object
    name, id: string
    section: int
    start, stop: float
    done, active, crit, milestone: bool
  var title = ""
  var axis = "%Y-%m-%d"
  var sections: seq[string]
  var tasks: seq[Task]
  var finishes: Table[string, float]
  var first = true
  for st in statements(src):
    if first:
      first = false
      continue
    let w = firstWord(st)
    case w
    of "title": title = st[5 .. ^1].strip
    of "dateformat":
      if st[10 .. ^1].strip.toUpperAscii notin ["YYYY-MM-DD", "YYYY-MM-DD HH:MM"]:
        return MermaidDiagram(kind: mkNone)
    of "axisformat": axis = st[10 .. ^1].strip
    of "section": sections.add st[7 .. ^1].strip
    of "excludes", "includes", "todaymarker", "tickinterval", "weekday", "inclusiveenddates",
       "topaxis", "displaymode": discard
    else:
      let colon = st.find(':')
      if colon < 0: continue
      var t = Task(name: st[0 ..< colon].strip, section: sections.high)
      var items: seq[string]
      for p in st[colon + 1 .. ^1].split(','):
        let q = p.strip
        case q.toLowerAscii
        of "done": t.done = true
        of "active": t.active = true
        of "crit": t.crit = true
        of "milestone": t.milestone = true
        else:
          if q.len > 0: items.add q
      let prevEnd = if tasks.len > 0: tasks[^1].stop else: NaN
      var startS, endS: string
      case items.len
      of 0: continue
      of 1: endS = items[0]
      of 2:
        var v: float
        if parseDay(items[0], v) or items[0].toLowerAscii.startsWith("after "):
          (startS, endS) = (items[0], items[1])
        else:
          (t.id, endS) = (items[0], items[1])
      else: (t.id, startS, endS) = (items[0], items[1], items[2])
      if startS.len == 0:
        if prevEnd.isNaN: continue
        t.start = prevEnd
      elif startS.toLowerAscii.startsWith("after "):
        var at = NaN
        for id in startS[6 .. ^1].splitWhitespace:
          if id in finishes: at = (if at.isNaN: finishes[id] else: max(at, finishes[id]))
        if at.isNaN:
          if prevEnd.isNaN: continue
          at = prevEnd
        t.start = at
      elif not parseDay(startS, t.start): continue
      var len: float
      if parseSpan(endS, len): t.stop = t.start + len
      elif parseDay(endS, t.stop): discard
      else: continue
      if t.id.len > 0: finishes[t.id] = t.stop
      tasks.add t
  if tasks.len == 0: return MermaidDiagram(kind: mkNone)
  var lo = Inf
  var hi = -Inf
  for t in tasks:
    lo = min(lo, t.start)
    hi = max(hi, max(t.stop, t.start))
  lo = floor(lo)
  hi = max(ceil(hi), lo + 1)
  let small = s * 0.9
  var leftW = 0.0
  for sct in sections: leftW = max(leftW, tw(sct, small, true))
  if leftW > 0: leftW += 16 * s
  let width = if avail > 0: float(avail) - 12 * s else: max(560 * s, (hi - lo) * 28 * s + leftW)
  let chartX = leftW
  let chartW = max(120 * s, width - leftW - 8 * s)
  let ppd = chartW / (hi - lo)
  let rowH = lh(small) + 12 * s
  let barH = lh(small) + 5 * s
  var ops: seq[MOp]
  var y = 0.0
  if title.len > 0:
    let tl = labelLines(title)
    ops.addLines(tl, chartX + chartW / 2, 0, s * 1.15, tText, bold = true)
    y = float(tl.len) * lh(s * 1.15) + 10 * s
  let rowsTop = y
  let rowsH = float(tasks.len) * rowH
  # (the sections: a band each, every other one tinted, its name at the left)
  var k = 0
  while k < tasks.len:
    var e = k
    while e < tasks.len and tasks[e].section == tasks[k].section: inc e
    let sec = tasks[k].section
    let by = rowsTop + float(k) * rowH
    let bh = float(e - k) * rowH
    if sec mod 2 == 1:
      ops.addShape(shBox, 0, by, chartX + chartW, bh, tBand, tNone)
    if sec >= 0:
      let name = sections[sec]
      ops.addText(name, 4 * s, by + bh / 2 - lh(small) / 2, small, tText, bold = true)
    k = e
  # (the time: its ticks as far apart as a date is wide)
  let label0 = dayText(int(lo), axis)
  let need = tw(label0, small) + 16 * s
  var step = 1
  for c in [1, 2, 3, 7, 14, 28, 56, 91, 182, 365, 730, 1461]:
    step = c
    if float(c) * ppd >= need: break
  var day = int(lo)
  while float(day) <= hi:
    let x = chartX + (float(day) - lo) * ppd
    ops.addLine(@[(x, rowsTop), (x, rowsTop + rowsH)], tBand, 1.0 * s)
    let t = dayText(day, axis)
    let lx = clamp(x - tw(t, small) / 2, 0.0, chartX + chartW - tw(t, small))
    ops.addText(t, lx, rowsTop + rowsH + 4 * s, small, tMuted)
    day += step
  for i, t in tasks:
    let ry = rowsTop + float(i) * rowH + (rowH - barH) / 2
    let x0 = chartX + (t.start - lo) * ppd
    let pal = max(0, t.section)
    let (fill, edge) = if t.crit: (if t.done or t.active: (tPalSoft, tBad) else: (tBad, tNone))
                       elif t.done: (tDone, tNone)
                       elif t.active: (tPalSoft, tPal)
                       else: (tPal, tNone)
    var textAt: float
    var onBar = false
    let tw0 = tw(t.name, small)
    if t.milestone:
      ops.addShape(shDiamond, x0 - barH / 2, ry, barH, barH, (if t.crit: tBad else: tPal), tNone, pal = pal)
      textAt = x0 + barH / 2 + 4 * s
    else:
      let bw = max(2 * s, (t.stop - t.start) * ppd)
      ops.addShape(shRound, x0, ry, bw, barH, fill, edge, pal = pal, width = 1.5 * s)
      if tw0 + 10 * s <= bw:
        textAt = x0 + (bw - tw0) / 2
        onBar = true
      elif x0 + bw + 4 * s + tw0 <= chartX + chartW: textAt = x0 + bw + 4 * s
      else: textAt = max(0.0, x0 - 4 * s - tw0)
    let tone = if not onBar: tText
               elif fill in {tPal, tBad}: tOnPal
               else: tText
    ops.addText(t.name, textAt, ry + (barH - lh(small)) / 2, small, tone,
                pal = if fill == tBad: -2 else: pal)
  finish(mkGantt, ops, 4 * s)

# ---- laid out, drawn -----------------------------------------------------------------------------

proc layoutMermaid*(src: string; w = 0): MermaidDiagram =
  ## A Mermaid text laid out at the UI's text size, no wider than `w` when it can be (0: as wide as
  ## it is): a flowchart, a sequence, state, class or entity diagram too wide is drawn smaller, to
  ## half size at most; a pie and a Gantt chart take the width. `kind` `mkNone`: nothing it can draw (its text as code then).
  let kind = mermaidKind(src)
  var s = 1.0
  for attempt in 0 .. 1:
    result = case kind
             of mkFlowchart: layoutFlow(src, s)
             of mkSequence: layoutSequence(src, s)
             of mkPie: layoutPie(src, s, w)
             of mkGantt: layoutGantt(src, s, w)
             of mkState: layoutGraph(parseState(src), mkState, s)
             of mkClass: layoutGraph(parseClass(src), mkClass, s)
             of mkEr: layoutGraph(parseEr(src), mkEr, s)
             of mkNone: MermaidDiagram(kind: mkNone)
    if w <= 0 or result.w <= w or kind notin {mkFlowchart, mkSequence, mkState, mkClass, mkEr} or
       attempt == 1: break
    s = max(0.5, float(w) / float(result.w) * 0.98)

const palLight = [color(76, 114, 176), color(221, 132, 82), color(85, 168, 104), color(196, 78, 82),
                  color(129, 114, 179), color(147, 120, 96), color(218, 139, 195), color(140, 140, 140),
                  color(204, 185, 116), color(100, 181, 205)]

proc palColor(i: int; dark: bool): Color =
  let c = palLight[((i mod palLight.len) + palLight.len) mod palLight.len]
  if dark: mixColor(c, color(255, 255, 255), 0.12) else: c

proc colorOf(t: Tone; pal: int; back, ink, acc: Color; dark: bool): Color =
  case t
  of tNode: mixColor(back, acc, if dark: 0.30 else: 0.12)
  of tEdge: mixColor(back, acc, if dark: 0.85 else: 0.75)
  of tLine: mixColor(back, ink, 0.75)
  of tText: ink
  of tMuted: mixColor(back, ink, 0.62)
  of tBack, tNone: back
  of tFrame: mixColor(back, ink, 0.45)
  of tBand: mixColor(back, ink, if dark: 0.08 else: 0.05)
  of tNote: (if dark: color(84, 78, 44) else: color(255, 247, 200))
  of tBad: (if dark: color(226, 98, 98) else: color(208, 58, 58))
  of tDone: mixColor(back, ink, 0.28)
  of tPal: palColor(pal, dark)
  of tPalSoft: mixColor(back, palColor(pal, dark), 0.4)
  of tOnPal:
    # (black or white, whichever shows on what it is over)
    let c = if pal == -1: mixColor(back, acc, if dark: 0.85 else: 0.75)
            elif pal == -2: (if dark: color(226, 98, 98) else: color(208, 58, 58))
            else: palColor(pal, dark)
    if int(c.r) * 299 + int(c.g) * 587 + int(c.b) * 114 > 150_000: color(20, 20, 20)
    else: color(255, 255, 255)

proc shortened(a, b: (float, float); by: float): (float, float) =
  ## (`b` moved `by` back toward `a`)
  let dx = b[0] - a[0]
  let dy = b[1] - a[1]
  let l = sqrt(dx * dx + dy * dy)
  if l > by + 1: (b[0] - dx / l * by, b[1] - dy / l * by) else: b

proc endMark(mark: EndMark; tip, src: (float, float); al, width: float; c, back: Color) =
  let dx = tip[0] - src[0]
  let dy = tip[1] - src[1]
  let l = max(0.001, sqrt(dx * dx + dy * dy))
  let (ux, uy) = (dx / l, dy / l)
  case mark
  of emArrow, emOpen:
    let bx = tip[0] - ux * al
    let by = tip[1] - uy * al
    let hw = al * 0.5
    if mark == emArrow:
      polygon([tip, (bx - uy * hw, by + ux * hw), (bx + uy * hw, by - ux * hw)], c)
    else:
      thickLine(tip[0], tip[1], bx - uy * hw, by + ux * hw, width, c)
      thickLine(tip[0], tip[1], bx + uy * hw, by - ux * hw, width, c)
  of emCircle:
    let r = al * 0.42
    let box = rect(int(tip[0] - ux * r - r), int(tip[1] - uy * r - r), int(2 * r) + 1, int(2 * r) + 1)
    roundRect(box, r, back)
    roundFrame(box, r, width, c)
  of emTriangle:
    # (0.99.39: a class's parent: a hollow triangle)
    let bx = tip[0] - ux * al * 1.2
    let by = tip[1] - uy * al * 1.2
    let hw = al * 0.65
    let pts = [tip, (bx - uy * hw, by + ux * hw), (bx + uy * hw, by - ux * hw)]
    polygon(pts, back)
    for k in 0 .. 2: thickLine(pts[k][0], pts[k][1], pts[(k + 1) mod 3][0], pts[(k + 1) mod 3][1], width, c)
  of emDiamond, emDiamondOpen:
    # (what it is made of, `*`, filled; a part of it, `o`, hollow)
    let L = al * 1.7
    let hw = al * 0.5
    let (mx, my) = (tip[0] - ux * L / 2, tip[1] - uy * L / 2)
    let pts = [tip, (mx - uy * hw, my + ux * hw), (tip[0] - ux * L, tip[1] - uy * L), (mx + uy * hw, my - ux * hw)]
    polygon(pts, if mark == emDiamond: c else: back)
    for k in 0 .. 3: thickLine(pts[k][0], pts[k][1], pts[(k + 1) mod 4][0], pts[(k + 1) mod 4][1], width, c)
  of emCross:
    let r = al * 0.45
    let cx = tip[0] - ux * r
    let cy = tip[1] - uy * r
    thickLine(cx - r, cy - r, cx + r, cy + r, width + 0.4, c)
    thickLine(cx - r, cy + r, cx + r, cy - r, width + 0.4, c)
  of emNone: discard

proc segment(a, b: (float, float); width: float; dash: bool; c: Color) =
  if not dash:
    thickLine(a[0], a[1], b[0], b[1], width, c)
    return
  let l = sqrt((b[0] - a[0]) ^ 2 + (b[1] - a[1]) ^ 2)
  if l <= 0: return
  let on = 5.0 * max(1.0, width / 1.3)
  var t = 0.0
  while t < l:
    let t2 = min(l, t + on)
    thickLine(a[0] + (b[0] - a[0]) * t / l, a[1] + (b[1] - a[1]) * t / l,
              a[0] + (b[0] - a[0]) * t2 / l, a[1] + (b[1] - a[1]) * t2 / l, width, c)
    t += on * 1.8

proc drawMermaid*(d: MermaidDiagram; x, y: int; back = ui.theme.field; ink = ui.theme.fieldText) =
  ## Draws a laid out diagram (`layoutMermaid`) with its top left at (`x`, `y`), on `back` (what it
  ## is drawn over: a word's box under a link, a pie's gaps) in the theme's colors, `ink` its words.
  if d.kind == mkNone: return
  let dark = int(back.r) + int(back.g) + int(back.b) < 384
  let acc = accentColor()
  let clip = clipRect()
  if y > clip.y + clip.h or y + d.h < clip.y: return
  let fx = float(x)
  let fy = float(y)
  for o in d.ops:
    case o.kind
    of okText:
      text(x + int(round(o.x)), y + int(round(o.y)), o.text, colorOf(o.tone, o.pal, back, ink, acc, dark),
           style(bold = o.bold, size = o.size))
    of okSlice:
      pieSlice(fx + o.x, fy + o.y, o.w, o.a0, o.a1, colorOf(o.tone, o.pal, back, ink, acc, dark))
    of okLine:
      let n = o.pts.len
      if n < 2: continue
      let c = colorOf(o.tone, o.pal, back, ink, acc, dark)
      template at(k: int): (float, float) = (o.pts[k][0] + fx, o.pts[k][1] + fy)
      let al = 8.0 * max(0.6, o.width / 1.3)       # (an arrow's length)
      # (the line stops short of an arrow's point: a thick line's end would show past it)
      var first = at(0)
      var last = at(n - 1)
      proc back(m: EndMark; al: float): float =
        case m
        of emArrow, emCircle: al * 0.7
        of emTriangle: al * 1.2
        of emDiamond, emDiamondOpen: al * 1.7
        else: 0.0
      if back(o.head, al) > 0: last = shortened(at(n - 2), last, back(o.head, al))
      if back(o.tail, al) > 0: first = shortened(at(1), first, back(o.tail, al))
      for k in 0 ..< n - 1:
        segment(if k == 0: first else: at(k), if k == n - 2: last else: at(k + 1), o.width, o.dash, c)
      endMark(o.head, at(n - 1), at(n - 2), al, o.width, c, back)
      endMark(o.tail, at(0), at(1), al, o.width, c, back)
    of okShape:
      let fillC = colorOf(o.tone, o.pal, back, ink, acc, dark)
      let edgeC = colorOf(o.edge, o.pal, back, ink, acc, dark)
      let r = rect(x + int(round(o.x)), y + int(round(o.y)), int(round(o.w)), int(round(o.h)))
      let (ox, oy, ow, oh) = (fx + o.x, fy + o.y, o.w, o.h)
      let lw = max(1.0, o.width)
      template outline(pts: openArray[(float, float)]) =
        if o.edge != tNone:
          for k in 0 ..< pts.len:
            let a = pts[k]
            let b = pts[(k + 1) mod pts.len]
            thickLine(a[0], a[1], b[0], b[1], lw, edgeC)
      template rounded(radius: float) =
        if o.tone != tNone: roundRect(r, radius, fillC)
        if o.edge != tNone: roundFrame(r, radius, lw, edgeC)
      case o.shape
      of shBox, shSubroutine:
        rounded(min(3.0, oh / 2))
        if o.shape == shSubroutine:
          let k = min(6.0, ow / 6)
          thickLine(ox + k, oy, ox + k, oy + oh, lw, edgeC)
          thickLine(ox + ow - k, oy, ox + ow - k, oy + oh, lw, edgeC)
      of shRound: rounded(min(oh / 2, 10.0 * oh / 34))
      of shStadium: rounded(oh / 2)
      of shCircle, shDot, shStart, shEnd: rounded(min(ow, oh) / 2)
      of shDatabase:
        rounded(min(ow / 2, oh / 6))
        if o.edge != tNone:
          # (a cylinder's top: the lower half of its rim)
          let e = min(oh / 6, 8.0)
          var px = ox + 1
          var py = oy + e * 0.5
          for k in 1 .. 12:
            let t = float(k) / 12
            let nx = ox + 1 + (ow - 2) * t
            let ny = oy + e * 0.5 + e * sin(PI * t)
            thickLine(px, py, nx, ny, lw, edgeC)
            (px, py) = (nx, ny)
      of shDiamond:
        let pts = [(ox + ow / 2, oy), (ox + ow, oy + oh / 2), (ox + ow / 2, oy + oh), (ox, oy + oh / 2)]
        if o.tone != tNone: polygon(pts, fillC)
        outline(pts)
      of shHexagon:
        let k = min(oh * 0.3, ow / 4)
        let pts = [(ox + k, oy), (ox + ow - k, oy), (ox + ow, oy + oh / 2), (ox + ow - k, oy + oh),
                   (ox + k, oy + oh), (ox, oy + oh / 2)]
        if o.tone != tNone: polygon(pts, fillC)
        outline(pts)
      of shFlag:
        let k = oh * 0.3
        let pts = [(ox, oy), (ox + ow, oy), (ox + ow, oy + oh), (ox, oy + oh), (ox + k, oy + oh / 2)]
        if o.tone != tNone: polygon(pts, fillC)
        outline(pts)
      of shTag:
        let k = min(6.0, oh / 3)
        let pts = [(ox, oy), (ox + ow, oy), (ox + ow, oy + oh - k), (ox + ow - k, oy + oh), (ox, oy + oh)]
        if o.tone != tNone: polygon(pts, fillC)
        outline(pts)
      of shNote, shBar:
        if o.tone != tNone: fill(r, fillC)
        if o.edge != tNone: box(r, edgeC)
      of shStick:
        let hr = ow * 0.3
        let cxs = ox + ow / 2
        let head = rect(int(cxs - hr), int(oy), int(2 * hr) + 1, int(2 * hr) + 1)
        roundRect(head, hr, fillC)
        roundFrame(head, hr, lw, edgeC)
        let neck = oy + 2 * hr
        let hip = oy + oh * 0.68
        thickLine(cxs, neck, cxs, hip, lw, edgeC)
        thickLine(ox, neck + (hip - neck) * 0.35, ox + ow, neck + (hip - neck) * 0.35, lw, edgeC)
        thickLine(cxs, hip, ox + ow * 0.12, oy + oh, lw, edgeC)
        thickLine(cxs, hip, ox + ow * 0.88, oy + oh, lw, edgeC)

var kept: seq[(Hash, int, int, MermaidDiagram)]   # (a few laid out, by their text, width and size)

proc mermaid*(src: string; w = 0; back = ui.theme.field; ink = ui.theme.fieldText) =
  ## A Mermaid diagram (a flowchart, a sequence diagram, a pie, a Gantt chart; 0.99.39 a state, a
  ## class or an entity diagram: see the module) in
  ## the layout at its own height, `w` wide at most (0: the room there is); laid out once while the
  ## text, the width and the text size are the same. A text it cannot draw shows as itself, in
  ## the code font.
  let width = if w > 0: w else: available()
  let key = hash(src)
  let size = int(textSize() * 100)
  var at = -1
  for i in 0 ..< kept.len:
    if kept[i][0] == key and kept[i][1] == width and kept[i][2] == size:
      at = i
      break
  if at < 0:
    if kept.len >= 16: kept.delete(0)
    kept.add (key, width, size, layoutMermaid(src, width))
    at = kept.high
  let d = addr kept[at][3]
  if d.kind == mkNone:
    let st = style(mono = true)
    var n = 0
    for _ in src.splitLines: inc n
    let r = place(width, n * lineHeight(st))
    var yy = r.y
    for line in src.splitLines:
      text(r.x, yy, line, ink, st)
      yy += lineHeight(st)
    return
  let r = place(width, d.h)
  drawMermaid(d[], r.x + max(0, (r.w - d.w) div 2), r.y, back, ink)
  ui.lastRect = r
