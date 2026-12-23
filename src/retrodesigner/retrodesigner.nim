## Retro Designer: the visual designer of Retro Nim UI. It opens an
## ordinary .nim file and shows its windows drawn live with the real
## controls; you drop controls from the Widget Box, drag them, put them in
## rows and groups, change their properties, add the events they run -- and
## the designer writes each change into the same file, touching only what
## changed. No form files, no generated code, no code editor: your editor
## opens at the right line when you want to write code, and the designer
## takes the file back when the editor closes.
##
##   retrokit designer [app.nim]        (it builds the designer once, then runs it)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables, osproc, sequtils, math, algorithm]
import compiler/[ast, idents]
import retroui
import source, registry, values, model, evaluate, lock, timeline
import std/macros

const retroDesignerPackages {.strdefine.} = ""
  ## (the Retro packages' designer modules, apart by |: `retrokit designer` builds it with them)

macro importPackages(list: static string): untyped =
  result = newStmtList()
  for p in list.split('|'):
    if p.len > 0: result.add nnkImportStmt.newTree(newLit(p))

importPackages(retroDesignerPackages)

const
  SettingsName = "retrodesigner"
  NewFileText = """import retroui

var name = ""

app "Untitled", 480, 320:
  label "&Name:"
  edit name
  row:
    if button("&OK", isDefault = true):
      discard
"""
  RowLike = ["row", "rowPx", "toolbar", "statusRow", "adaptive", "kpiRow", "menubar"]
  Looks = ["Normal", "Touch screen", "Dark", "Right to left", "Own colors"]

type
  Undo = tuple[text: string; line: int]
  Target = object
    ok: bool
    list, owner: PNode
    index: int
    bar: Rect
  DragKind = enum dkNone, dkPress, dkMove, dkBand

var
  filePath = ""
  src: Src
  design: Design
  ev: Eval
  pageIdx = 0
  sel: seq[Item]
  hoverItem: Item
  undos, redos: seq[Undo]
  dirty = false
  hold: Hold
  readOnly = false                 # another designer has the file
  editorProc: Process
  inEditor = false
  status = "Ready"
  settings: Settings
  # the panes
  leftW = 210
  midW = 600
  treeH = 220
  rightTab = 0
  look = 0
  ownColors = SchemeStarts[0].light   # (0.99.34: the Colors tab's scheme, the page in it by Look: Own colors)
  previewOn = false
  # Widget Box
  boxSearch = ""
  boxSel = ""
  boxOpen: Table[string, bool]
  placing = -1                     # the Widget Box example being placed (-1 none)
  boxPress: tuple[name, title: string; x, y: int]   # (a press on an entry: dragged, it is a drag)
  # Object Tree
  treeLines: seq[string]
  treeItems: seq[Item]
  treeSel = -1
  # Property Editor
  props: seq[Prop]
  propSel = 0
  propMap: seq[tuple[param: int; kind: string]]   # what each property line is
  propsFor: Item
  propsText = ""                    # (the file's text the properties were made for)
  ovParams: seq[Param]
  varProps: seq[Prop]
  varSel = 0
  varsText = ""
  renameTo = ""
  # dialogs
  openDlg, saveDlg, aboutOpen, askSave, settingsOpen: bool
  dlgPath = ""
  afterSave: proc ()
  editorCmd = ""
  # the surface
  pageRect: Rect
  drag: tuple[kind: DragKind; item: Item; x, y: int]
  band: tuple[ok, add: bool; before: seq[Item]; within: Item]   ## (a box drag: what it may choose in)
  onSurface = false                # the window being designed was clicked last: its keys
  target: Target
  # what screen readers and drivers know of the page (`accessKeep`)
  namesOn = false                  # View > Names and Tab Order
  pageNodes: seq[AccessNode]       # the page's nodes, as the last frame drew them
  pageStops: seq[uint32]           # ... and its stops of Tab, in order
  pageDrawn: seq[uint32]           # ... in the order they are drawn
  stopDrag: tuple[on: bool; at: int]   # a number of the Tab order being dragged
  nameAsk = false                  # the Name It dialog
  nameText = ""
  nameFor: Item
  # the Motion pane (0.99.34: the page's lines of keyframes)
  tracks: seq[Track]
  tracksText = ""                  # (the file's text and page they were read for)
  tracksPage = -1
  trackSel = 0
  keySel = -1
  keyDrag = -1                     # a key being dragged along its track
  playing = false
  playStart = 0                    # (ui.now as it began, less where the head was)
  keyMs, keyValue = ""
  animPick = 0

# ---- the file ----------------------------------------------------------------------------------

proc page(): Page =
  if design == nil or design.pages.len == 0: nil
  else: design.pages[clamp(pageIdx, 0, design.pages.high)]

proc selLine(): int =
  if sel.len > 0: sel[0].line else: -1

var afterLines: seq[int]          ## (the lines to choose again after a change: several chosen)

proc selectLine(line: int) =
  sel.setLen(0)
  let pg = page()
  if pg == nil: return
  if afterLines.len > 0:
    # (the controls chosen together: chosen again where they are now)
    for l in afterLines:
      let it = pg.itemAtLine(l)
      if it != nil and it notin sel: sel.add it
    afterLines.setLen(0)
    if sel.len > 0: return
  if line < 0: return
  let it = pg.itemAtLine(line)
  if it != nil: sel.add it

proc load(s: Src; selLineAfter = -1) =
  src = s
  design = readDesign(src)
  let cells = ev.cells
  ev = initEval(design)
  # (the values the designer was showing stay: a tab chosen, a check ticked)
  for k, c in cells:
    if not ev.cells.hasKey(k): ev.cells[k] = c
  if design.pages.len > 0: pageIdx = clamp(pageIdx, 0, design.pages.high)
  propsText = ""
  varsText = ""
  selectLine(selLineAfter)

proc firstDiffLine(a, b: string): int =
  let la = a.split('\n')
  let lb = b.split('\n')
  for i in 0 ..< min(la.len, lb.len):
    if la[i] != lb[i]: return i + 1
  min(la.len, lb.len) + 1

proc change(newText: string; line = -2) =
  ## The file changed by the designer: read again, kept if it parses.
  if readOnly or inEditor:
    status = "The file is not the designer's now"
    return
  let s2 = parseSrc(newText)
  if not s2.ok:
    status = "Not done: the file would not read (line " & $s2.errors[0].line & ": " &
             s2.errors[0].msg & ")"
    return
  undos.add (src.text, selLine())
  if undos.len > 200: undos.delete(0)
  redos.setLen(0)
  let l = if line == -2: firstDiffLine(src.text, newText) else: line
  load(s2, l)
  dirty = true

proc tryChange(f: proc (): string; line = -2) =
  try: change(f(), line)
  except DesignError as e: status = "Not done: " & e.msg

proc noteRecent(path: string) =
  var r = settings.getOrDefault("recent").split('\t').filterIt(it.len > 0 and it != path)
  r.insert(path, 0)
  if r.len > 8: r.setLen(8)
  settings["recent"] = r.join("\t")
  discard saveSettings(SettingsName, settings)

proc openFile(path: string) =
  ## `path` read and shown; the designer holds it (if no other designer does).
  let full = path.absolutePath
  var text: string
  try: text = readFile(full)
  except IOError as e:
    status = "Cannot read " & full & ": " & e.msg
    return
  hold.release()
  filePath = full
  hold = take(full)
  readOnly = not hold.held and hold.by.len > 0
  undos.setLen(0)
  redos.setLen(0)
  dirty = false
  pageIdx = 0
  load(parseSrc(text))
  if not src.ok:
    status = "The file does not read (line " & $src.errors[0].line & "): " & src.errors[0].msg
  elif readOnly:
    status = hold.by & " has this file: shown, not changed"
  else:
    status = $design.pages.len & " page" & (if design.pages.len == 1: "" else: "s") & " in " &
             full.extractFilename
  noteRecent(full)
  setTitle(full.extractFilename & " - Retro Designer")

proc newFile() =
  hold.release()
  filePath = ""
  readOnly = false
  undos.setLen(0)
  redos.setLen(0)
  dirty = true
  pageIdx = 0
  load(parseSrc(NewFileText))
  setTitle("Untitled - Retro Designer")
  status = "A new window: drop controls on it, then save it"

proc writeFileNow(path: string): bool =
  try:
    if hold.held and hold.path == path: hold.writeHeld(src.text)
    else: writeFile(path, src.text)
    dirty = false
    status = "Saved " & path.extractFilename
    true
  except CatchableError as e:
    status = "Not saved: " & e.msg
    false

proc save(then: proc () = nil) =
  if filePath.len == 0:
    dlgPath = "app.nim"
    saveDlg = true
    afterSave = then
    return
  if writeFileNow(filePath) and then != nil: then()

proc saveAs(path: string) =
  let full = path.absolutePath
  hold.release()
  filePath = full
  if not writeFileNow(full): return
  hold = take(full)
  readOnly = false
  noteRecent(full)
  setTitle(full.extractFilename & " - Retro Designer")
  if afterSave != nil:
    let f = afterSave
    afterSave = nil
    f()

proc whenSaved(f: proc ()) =
  ## `f` after the changes are saved (or asked about).
  if dirty and src.text.len > 0:
    afterSave = f
    askSave = true
  else: f()

# ---- the editor ---------------------------------------------------------------------------------

proc editCode(line: int) =
  ## The file given to your editor at `line`; the designer waits for it.
  if filePath.len == 0:
    save(proc () = editCode(line))
    return
  if dirty and not writeFileNow(filePath): return
  let cmd = if editorCmd.len > 0: editorCmd else: defaultEditor()
  hold.release()
  editorProc = startEditor(cmd, filePath, line)
  if editorProc == nil:
    hold = take(filePath)
    status = "The editor did not start: " & cmd & " (Edit > Settings)"
    return
  inEditor = true
  status = "In your editor -- close it there to design again"

proc takeBack() =
  ## The file back from the editor: held again and read again.
  if editorProc != nil:
    editorProc.close()
    editorProc = nil
  inEditor = false
  hold = take(filePath)
  readOnly = not hold.held and hold.by.len > 0
  let keep = selLine()
  try:
    let s2 = parseSrc(readFile(filePath))
    if s2.text != src.text:
      undos.add (src.text, keep)
      redos.setLen(0)
    load(s2, keep)
    dirty = false
    status = if src.ok: "Back from the editor" else:
             "Back from the editor; the file does not read (line " & $src.errors[0].line & ")"
  except IOError as e:
    status = "Cannot read the file: " & e.msg

proc watchEditor() =
  if inEditor and editorProc != nil and not editorProc.running: takeBack()

# ---- items and the Widget Box ------------------------------------------------------------------

proc parentList(it: Item): tuple[list, owner: PNode] =
  ## The body an item is in, and its owner.
  if it.parent == nil: return (nil, nil)
  let p = it.parent
  if p.kind == ikBlock:
    for b in p.bodies:
      if it in b:
        let k = p.bodies.find(b)
        var bs: seq[PNode]
        for i in 1 ..< p.call.len:
          if p.call[i].kind == nkStmtList: bs.add p.call[i]
          elif p.call[i].kind == nkDo and p.call[i].len > 0: bs.add p.call[i][^1]
        if k < bs.len: return (bs[k], p.call)
    return (p.body, p.call)
  if p.kind == ikArm: return (p.body, p.node)
  (it.list, it.owner)

proc renameIn(code: string; old, new: string): string =
  ## Name `old` made `new` in `code` (names only: not in strings, not a
  ## field after a dot, not an argument's or a field's label -- `f(old = 1)`,
  ## `T(old: 1)`).
  var k = 0
  var depth = 0
  while k < code.len:
    let c = code[k]
    if c in {'a'..'z', 'A'..'Z', '_'}:
      let e = tokenEnd(code, k)
      let word = code[k ..< e]
      var p = k - 1
      while p >= 0 and code[p] == ' ': dec p
      var n = e
      while n < code.len and code[n] == ' ': inc n
      let field = p >= 0 and code[p] == '.'
      let labelled = depth > 0 and n < code.len and
                     (code[n] == ':' or (code[n] == '=' and (n + 1 >= code.len or code[n + 1] != '=')))
      if word == old and not field and not labelled: result.add new else: result.add word
      k = e
    elif c in {'(', '[', '{'}:
      inc depth
      result.add c
      inc k
    elif c in {')', ']', '}'}:
      depth = max(0, depth - 1)
      result.add c
      inc k
    elif c == '"' or c == '\'' or c == '#':
      let e = if c == '#': skipTrivia(code, k, false) else: tokenEnd(code, k)
      result.add code[k ..< max(e, k + 1)]
      k = max(e, k + 1)
    else:
      result.add c
      inc k

proc declsAt(): int =
  ## The line where new variables go: after the last top-level `var`, `let`
  ## or `const` before the first page, else after the imports.
  var line = 1
  let firstPage = if design.pages.len > 0: src.lineOfNode(design.pages[0].node) else: high(int)
  for st in src.tree:
    let l = src.lineOfNode(st)
    if l >= firstPage: break
    if st.kind in {nkVarSection, nkLetSection, nkConstSection, nkImportStmt, nkFromStmt,
                   nkIncludeStmt}:
      line = src.stmtLines(st, false).last + 1
  line

proc exampleCode(ex: Example): tuple[code, decls: string] =
  ## The example's code with its variables -- its own, and those its code
  ## makes (`let r = place(...)`) -- named so that they are new here.
  var code = ex.code
  var decls = ex.decls
  var taken: seq[string]
  for part in [decls, code]:
    if part.len == 0: continue
    let ds = parseSrc(part)
    for st in ds.tree:
      if st.kind notin {nkVarSection, nkLetSection, nkConstSection}: continue
      for def in st:
        if def.len == 0: continue
        var nm = def[0]
        if nm.kind == nkPragmaExpr: nm = nm[0]
        if nm.kind == nkPostfix: nm = nm[1]
        if nm.kind != nkIdent: continue
        let old = nm.ident.s
        let fresh = src.freeName(old, taken)
        taken.add fresh
        if fresh != old:
          code = renameIn(code, old, fresh)
          decls = renameIn(decls, old, fresh)
  (code, decls)

proc withImports(text: string; mods: seq[string]): tuple[text: string; added: int] =
  ## `text` importing `mods` too (each one it does not import yet, after
  ## its last import).
  result.text = text
  for m in mods:
    let s2 = parseSrc(result.text)
    if not s2.ok: return
    var has = false
    var after = 1
    let leaf = m.split('/')[^1]
    for st in s2.tree:
      if st.kind in {nkImportStmt, nkFromStmt}:
        after = s2.stmtLines(st, false).last + 1
        # (`import os`, `import std/os`, `import std/[os, strutils]`)
        for w in s2.textOf(st).split({' ', ',', '[', ']', '/', '\n', '\t'}):
          if w == leaf: has = true
    if not has:
      result.text = s2.insertLinesAt(after, "import " & m)
      inc result.added

proc insertExample(ex: Example; t: Target) =
  ## The example put at the target, its variables with the file's, the
  ## modules it needs imported.
  if not t.ok: return
  let (code, decls) = exampleCode(ex)
  var text = ""
  try:
    text = src.insertAt(t.list, t.owner, t.index, code)
  except DesignError as e:
    status = "Not done: " & e.msg
    return
  var line = -2
  if decls.strip.len > 0:
    let s2 = parseSrc(text)
    if not s2.ok:
      status = "Not done: the example would not read here"
      return
    let at = block:
      let d2 = readDesign(s2)
      var l = 1
      let firstPage = if d2.pages.len > 0: s2.lineOfNode(d2.pages[0].node) else: high(int)
      for st in s2.tree:
        let ln = s2.lineOfNode(st)
        if ln >= firstPage: break
        if st.kind in {nkVarSection, nkLetSection, nkConstSection, nkImportStmt, nkFromStmt,
                       nkIncludeStmt}:
          l = s2.stmtLines(st, false).last + 1
      l
    text = s2.insertLinesAt(at, decls)
    line = firstDiffLine(s2.text, text) + decls.strip.count('\n') + 1
    let shift = decls.strip.count('\n') + 1
    let first = firstDiffLine(src.text, s2.text)
    line = if first >= at: first + shift else: first
  if ex.imports.len > 0:
    let (t2, added) = withImports(text, ex.imports)
    if added > 0:
      if line == -2: line = firstDiffLine(src.text, text)
      text = t2
      line += added
  change(text, line)
  status = "Added " & ex.title

proc horizontal(it: Item): bool = it != nil and it.kind == ikBlock and it.name in RowLike

proc containerOf(it: Item): bool =
  it.kind == ikArm or (it.kind == ikBlock and it.bodies.len > 0)

proc bodyItems(it: Item; k = 0): seq[Item] =
  if it.kind == ikBlock:
    (if k < it.bodies.len: it.bodies[k] else: @[])
  else: it.kids

proc bodyNode(it: Item; k = 0): tuple[list, owner: PNode] =
  if it.kind == ikArm: return (it.body, it.node)
  var bs: seq[PNode]
  for i in 1 ..< it.call.len:
    if it.call[i].kind == nkStmtList: bs.add it.call[i]
    elif it.call[i].kind == nkDo and it.call[i].len > 0: bs.add it.call[i][^1]
  if k < bs.len: (bs[k], it.call) else: (it.body, it.call)

proc area(r: Rect): int = max(0, r.w) * max(0, r.h)

proc onOverlay(x, y: int): Item =
  ## The dialog or menu shown over the page, when the point is on it.
  let ov = ev.overlay
  if ov != nil and ov.drawn and ov.rect.contains(point(x, y)): ov else: nil

proc itemAt(x, y: int): Item =
  ## The innermost item drawn at a point (on a dialog or menu shown over
  ## the page: one of its items).
  let pg = page()
  if pg == nil: return nil
  let ov = onOverlay(x, y)
  var best: Item = nil
  for it in pg.root.walk:
    if it == pg.root or not it.drawn or it.kind in {ikCode, ikArm, ikBranch}: continue
    if it.rect.w <= 0 or not it.rect.contains(point(x, y)): continue
    if ov != nil and not it.inside(ov): continue
    if best == nil or it.rect.area <= best.rect.area: best = it
  best

proc targetAt(x, y: int; moving: Item = nil): Target =
  ## Where a control dropped at a point goes: the container under it, the
  ## place among what is in it.
  let pg = page()
  if pg == nil: return
  var cont = pg.root
  var bodyK = 0
  let ov = onOverlay(x, y)
  for it in pg.root.walk:
    if it == pg.root or not it.drawn or not it.containerOf: continue
    if ov != nil and not it.inside(ov): continue
    if moving != nil:
      var inside = false
      var p = it
      while p != nil:
        if p == moving: inside = true
        p = p.parent
      if inside: continue
    if it.rect.w <= 0 or not it.rect.contains(point(x, y)): continue
    if cont == pg.root or it.rect.area <= cont.rect.area: cont = it
  # (a block with two bodies: the side the pointer is on)
  if cont.kind == ikBlock and cont.bodies.len > 1:
    var bestD = high(int)
    for k, b in cont.bodies:
      var u = rect(0, 0, 0, 0)
      for it in b:
        if it.drawn and it.rect.w > 0:
          u = if u.w == 0: it.rect else: rect(min(u.x, it.rect.x), min(u.y, it.rect.y),
              max(u.x + u.w, it.rect.x + it.rect.w) - min(u.x, it.rect.x),
              max(u.y + u.h, it.rect.y + it.rect.h) - min(u.y, it.rect.y))
      let cx = u.x + u.w div 2
      let d = if u.w == 0: high(int) - 1 else: abs(x - cx)
      if d < bestD:
        bestD = d
        bodyK = k
  let (list, owner) = if cont == pg.root: (pg.body, pg.node) else: cont.bodyNode(bodyK)
  if list == nil: return
  let kids = (if cont == pg.root: pg.root.kids else: cont.bodyItems(bodyK)).filterIt(
    it.drawn and it.rect.w > 0 and it.kind != ikCode)
  let stmtsOf = list.stmts
  let hor = cont.horizontal
  var idx = kids.len
  for i, k in kids:
    let before = if hor: x < k.rect.x + k.rect.w div 2 else: y < k.rect.y + k.rect.h div 2
    if before:
      idx = i
      break
  result.ok = true
  result.list = list
  result.owner = owner
  # (the place among the statements: before the kid, else after the last)
  if idx < kids.len:
    result.index = max(0, stmtsOf.find(kids[idx].node))
  elif kids.len > 0:
    result.index = stmtsOf.find(kids[^1].node) + 1
  else:
    result.index = stmtsOf.len
  # where the line is drawn
  let c = if cont == pg.root: pageRect else: cont.rect
  if kids.len == 0:
    result.bar = rect(c.x + 2, c.y + 2, max(4, c.w - 4), 2)
  elif hor:
    let r = if idx < kids.len: kids[idx].rect else: kids[^1].rect
    let bx = if idx < kids.len: r.x - 2 else: r.x + r.w + 1
    result.bar = rect(bx, r.y, 2, max(4, r.h))
  else:
    let r = if idx < kids.len: kids[idx].rect else: kids[^1].rect
    let by = if idx < kids.len: r.y - 2 else: r.y + r.h + 1
    result.bar = rect(c.x + 2, by, max(4, c.w - 4), 2)

# ---- the commands -----------------------------------------------------------------------------

proc bandPicks(r: Rect; within: Item): seq[Item] =
  ## The controls a box chooses: those it touches, and the rows and groups it holds whole --
  ## not what is inside a chosen one, nor `within` itself.
  if within == nil: return
  proc meets(a, b: Rect): bool = a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
  proc holds(a, b: Rect): bool = b.x >= a.x and b.y >= a.y and b.x + b.w <= a.x + a.w and b.y + b.h <= a.y + a.h
  var picked: seq[Item]
  for x in within.walk:
    if x == within or not x.drawn or x.rect.w <= 0 or x.rect.h <= 0: continue
    if x.kind in {ikArm, ikCode}: continue
    let isBox = x.containerOf or x.kind == ikBranch
    if (if isBox: holds(r, x.rect) else: meets(r, x.rect)): picked.add x
  # (what is inside a chosen one: that one stands for it)
  for x in picked:
    var inner = false
    for y in picked:
      if y != x and x.inside(y): inner = true
    if not inner: result.add x

proc deleteSel() =
  if sel.len == 0: return
  let root = page().root
  if sel.len == 1:
    let it = sel[0]
    if it == root: return
    let (list, _) = it.parentList
    let line = it.line
    tryChange(proc (): string = src.deleteStmt(it.node, list), line)
    status = "Deleted"
    return
  # (several chosen: all of them, in one change -- one Undo brings them back)
  var its: seq[tuple[n, list: PNode]]
  var first = high(int)
  for it in sel:
    if it == root or it.kind == ikArm: continue
    let (list, _) = it.parentList
    its.add (it.node, list)
    first = min(first, it.line)
  if its.len == 0: return
  let n = its.len
  tryChange(proc (): string = src.deleteStmts(its), first)
  status = $n & " deleted"

proc copySel(): string =
  if sel.len == 0: return ""
  try:
    var t = ""
    for it in sel: t.add src.stmtText(it.node)
    t
  except DesignError: ""

proc pasteCode(code: string) =
  if code.strip.len == 0: return
  let check = parseSrc(code)
  if not check.ok:
    status = "The clipboard holds no code to paste"
    return
  let pg = page()
  if pg == nil: return
  var t: Target
  if sel.len > 0 and sel[0] != pg.root:
    let it = sel[^1]
    let (list, owner) = it.parentList
    t = Target(ok: true, list: list, owner: owner, index: list.stmts.find(it.node) + 1)
  else:
    t = Target(ok: true, list: pg.body, owner: pg.node, index: pg.body.stmts.len)
  tryChange(proc (): string = src.insertAt(t.list, t.owner, t.index, code))

proc chosenBlock(): tuple[ok: bool; nodes: seq[PNode]; list, owner: PNode] =
  ## (the controls chosen, when they are side by side in one body: in order)
  if sel.len == 0: return
  let (list, owner) = sel[0].parentList
  if list == nil: return
  let ss = list.stmts
  var idx: seq[int]
  for it in sel:
    let (l2, _) = it.parentList
    if l2 != list: return
    idx.add ss.find(it.node)
  idx.sort()
  for k in 1 ..< idx.len:
    if idx[k] != idx[k - 1] + 1: return
  result.ok = idx.len > 0 and idx[0] >= 0
  for k in idx: result.nodes.add ss[k]
  result.list = list
  result.owner = owner

proc moveBy(d: int) =
  ## The selection one place up (-1) or down (+1) among its neighbours.
  if sel.len == 0: return
  if sel.len > 1:
    # (several side by side: together, the neighbour going to their other side)
    let b = chosenBlock()
    if not b.ok:
      status = "Choose controls that follow each other in one place"
      return
    let ss = b.list.stmts
    let i0 = ss.find(b.nodes[0])
    let i1 = ss.find(b.nodes[^1])
    var lines: seq[int]
    let nb = if d < 0 and i0 > 0: src.stmtLines(ss[i0 - 1])
             elif d > 0 and i1 + 1 < ss.len: src.stmtLines(ss[i1 + 1])
             else: (first: 0, last: -1, indent: 0, whole: true)
    let shift = (nb.last - nb.first + 1) * (if d < 0: -1 else: 1)
    for it in sel: lines.add it.line + shift
    try:
      let t = src.moveStmts(b.nodes, b.list, b.owner, d)
      afterLines = lines
      change(t, lines[0])
    except DesignError as e:
      afterLines.setLen(0)
      status = "Not done: " & e.msg
    return
  let it = sel[0]
  let (list, owner) = it.parentList
  if list == nil: return
  let ss = list.stmts
  let i = ss.find(it.node)
  if i < 0: return
  let j = i + d
  if j < 0 or j >= ss.len:
    status = "It is at the " & (if d < 0: "top" else: "bottom") & " already"
    return
  let to = if d < 0: j else: j + 1
  try:
    let t = src.moveStmt(it.node, list, list, owner, to)
    # (the line it goes to: where the neighbour was, or after it)
    let other = src.stmtLines(ss[j])
    let mine = src.stmtLines(it.node)
    let n = mine.last - mine.first + 1
    let nl = if d < 0: other.first + (it.line - mine.first)
             else: other.last - n + 1 + (it.line - mine.first)
    change(t, nl)
  except DesignError as e: status = "Not done: " & e.msg

proc wrapSel(header: string) =
  if sel.len == 0: return
  let (list, _) = sel[0].parentList
  if list == nil: return
  for it in sel:
    let (l2, _) = it.parentList
    if l2 != list:
      status = "Choose controls side by side in one place"
      return
  let b = chosenBlock()
  if not b.ok:
    status = "Choose controls that follow each other"
    return
  let nodes = b.nodes
  let first = src.stmtLines(nodes[0]).first
  tryChange(proc (): string = src.wrapStmts(nodes, header), first)

proc unwrapSel() =
  if sel.len == 0 or not sel[0].containerOf or sel[0].kind == ikArm:
    status = "Choose a row, a column or a group to take its controls out"
    return
  let it = sel[0]
  tryChange(proc (): string = src.unwrap(it.node), it.line)

proc returnsBool(it: Item): bool =
  if it == nil or not controls.hasKey(it.name): return false
  for ov in controls[it.name].overloads:
    if ov.returns == "bool": return true

proc eventName(name: string): string =
  case name
  of "button", "toolButton", "menuItem", "linkButton", "buttonAt", "iconButton", "link",
     "leaf", "picButton": "Clicked"
  of "checkbox", "radio", "toggle", "switch", "edit", "editArea", "combo", "comboEdit",
     "listbox", "slider", "spin", "intEdit", "numberEdit", "datePicker", "maskedEdit",
     "colorPicker", "segmented": "Changed"
  else: "Chosen"

proc eventCode(it: Item) =
  ## The selected control's event: made if it has none, then your editor
  ## at its code.
  if it == nil: return
  if it.kind == ikEvent:
    let body = it.body
    let l = if body != nil and body.stmts.len > 0: src.lineOfNode(body.stmts[0]) else: it.line
    editCode(l)
    return
  if it.kind != ikControl or not it.returnsBool:
    status = "This control has no event to add"
    return
  let line = it.line
  try:
    change(src.makeEvent(it.node, it.call), line)
    status = "Added the " & eventName(it.name) & " event: Edit Code to write what it does"
  except DesignError as e: status = "Not done: " & e.msg

proc doUndo() =
  if undos.len == 0 or inEditor or readOnly: return
  let u = undos.pop()
  redos.add (src.text, selLine())
  load(parseSrc(u.text), u.line)
  dirty = true

proc doRedo() =
  if redos.len == 0 or inEditor or readOnly: return
  let r = redos.pop()
  undos.add (src.text, selLine())
  load(parseSrc(r.text), r.line)
  dirty = true

# ---- the properties -----------------------------------------------------------------------------

proc literalText(n: PNode): tuple[lit: bool; text: string] =
  ## An argument as the inspector shows it: a value written out, else its code.
  if n == nil: return (true, "")
  case n.kind
  of nkStrLit, nkRStrLit, nkTripleStrLit: (true, n.strVal)
  of nkIntLit .. nkUInt64Lit: (true, $n.intVal)
  of nkFloatLit .. nkFloat128Lit: (true, $n.floatVal)
  of nkIdent: (true, n.ident.s)
  of nkPrefix:
    if n.len == 2 and n[0].kind == nkIdent and n[0].ident.s == "-" and
       n[1].kind in {nkIntLit .. nkFloat128Lit}:
      (true, "-" & src.textOf(n[1]))
    else: (false, src.textOf(n))
  of nkBracket:
    var parts: seq[string]
    for c in n:
      if c.kind in {nkStrLit, nkRStrLit, nkTripleStrLit}: parts.add c.strVal
      elif c.kind in {nkIntLit .. nkUInt64Lit}: parts.add $c.intVal
      else: return (false, src.textOf(n))
    (true, parts.join(", "))
  of nkCurly:
    var parts: seq[string]
    for c in n: parts.add src.textOf(c)
    (true, parts.join(", "))
  else: (false, src.textOf(n))

proc chosenOverload(it: Item): seq[Param] =
  if it.kind == ikBlock and blocks.hasKey(it.name):
    var best = -1
    var bestScore = low(int)
    for i, b in blocks[it.name]:
      let (ok, _, score) = ev.argsFor(it.call, b.params)
      if ok and score > bestScore:
        best = i
        bestScore = score
    if best >= 0: return blocks[it.name][best].params
  elif controls.hasKey(it.name):
    var best = -1
    var bestScore = low(int)
    for i, ov in controls[it.name].overloads:
      let (ok, _, score) = ev.argsFor(it.call, ov.params)
      if ok and score > bestScore:
        best = i
        bestScore = score
    if best >= 0: return controls[it.name].overloads[best].params

proc argNode(it: Item; params: seq[Param]; i: int): PNode =
  let named = it.call.namedArg(params[i].name)
  if named != nil: return named
  # (positional: the i-th one that is not named)
  let pos = it.call.positional
  if i < pos.len: return pos[i]
  nil

proc buildProps(it: Item) =
  props.setLen(0)
  propMap.setLen(0)
  ovParams = @[]
  propsFor = it
  propsText = src.text
  if it == nil or it.call == nil: return
  let params = it.chosenOverload
  ovParams = params
  let cat = it.name
  let doc = (if controls.hasKey(it.name): controls[it.name].doc
             elif blocks.hasKey(it.name) and blocks[it.name].len > 0: blocks[it.name][0].doc
             else: "")
  for i, p in params:
    let a = it.argNode(params, i)
    let valNode = if a != nil and a.kind == nkExprEqExpr: a[1] else: a
    let (lit, txt) = literalText(valNode)
    let given = valNode != nil
    let shown = if not given: p.default.strip(chars = {'"'}) elif lit: txt else: "= " & txt
    let help = p.name & ": " & (if p.typ.len > 0: p.typ else: "?") &
               (if p.default.len > 0: " = " & p.default else: "") &
               (if not given: " (not set)" else: "") &
               (if i == 0 and doc.len > 0: " -- " & doc else: "")
    let nm = (if given: "" else: "  ") & p.name
    var pr: Prop
    case p.kind
    of kBool:
      if lit or not given: pr = boolProp(nm, shown == "true", cat, help)
      else: pr = textProp(nm, shown, cat, help)
    of kInt:
      if lit or not given:
        var n = 0
        try: n = parseInt(shown) except ValueError: discard
        pr = intProp(nm, n, cat, help)
      else: pr = textProp(nm, shown, cat, help)
    of kFloat:
      if lit or not given:
        var f = 0.0
        try: f = parseFloat(shown) except ValueError: discard
        pr = numberProp(nm, f, 2, cat, help)
      else: pr = textProp(nm, shown, cat, help)
    of kEnum:
      let vals = enumValues.getOrDefault(p.typ)
      let k = vals.find(shown)
      if vals.len > 0 and (k >= 0 or not given): pr = choiceProp(nm, vals, max(0, k), cat, help)
      else: pr = textProp(nm, shown, cat, help)
    of kNone:
      pr = infoProp(nm, (if given: shown else: "(" & p.typ & ")"), cat, help)
    of kStr:
      # (one of the kit's pictures or symbols by name -- pxOpen, nfSave --:
      #  chosen among the others of its kind)
      if given and valNode.kind == nkIdent and stringConsts.hasKey(txt) and txt.len > 2:
        var vals: seq[string]
        for k in stringConsts.keys:
          if k.len > 2 and k[0 .. 1] == txt[0 .. 1] and k[2] in {'A'..'Z'}: vals.add k
        vals.sort()
        pr = choiceProp(nm, vals, max(0, vals.find(txt)), cat, help)
      else: pr = textProp(nm, shown, cat, help)
    else:
      pr = textProp(nm, shown, cat, help)
    props.add pr
    propMap.add (i, $p.kind)
  # the variable a control changes, and where it starts
  for i, p in params:
    if p.kind in {kVStr, kVInt, kVFloat, kVBool, kVStrs, kVInts}:
      let a = it.argNode(params, i)
      let v = if a != nil and a.kind == nkExprEqExpr: a[1] else: a
      if v != nil and v.kind == nkIdent:
        let vi = design.varOf(v.ident.s)
        if vi >= 0:
          props.add textProp(design.vars[vi].name & " starts as", design.vars[vi].init,
                             "Variable", "The value the variable has when the app starts (its var line)")
          propMap.add (-1 - vi, "var")
  props.add infoProp("Line", $it.line, "Code", "Where it is in the file")
  propMap.add (-1000, "")
  if it.kind == ikEvent:
    props.add infoProp("Event", eventName(it.name) & ": code under it", "Code",
                       "Edit Code (Enter) opens your editor there")
    propMap.add (-1000, "")

proc valueFor(p: Param; pr: Prop): tuple[ok: bool; code: string] =
  ## The Nim text for what was typed or chosen in the property.
  if pr.kind == pkText:
    let t = pr.text
    if t.startsWith("= "): return (true, t[2 .. ^1])
    case p.kind
    of kStr: return (true, nimLit(t))
    of kStrs:
      var parts: seq[string]
      for x in t.split(','):
        if x.strip.len > 0: parts.add nimLit(x.strip)
      return (true, "[" & parts.join(", ") & "]")
    of kInts, kFloats: return (true, "[" & t & "]")
    of kSet: return (true, "{" & t & "}")
    of kVStr, kVInt, kVFloat, kVBool, kVStrs, kVInts:
      let nm = t.strip
      if nm.len == 0 or nm[0] notin {'a'..'z', 'A'..'Z', '_'} or
         not nm.allCharsInSet({'a'..'z', 'A'..'Z', '0'..'9', '_', '.', '[', ']'}):
        return (false, "")
      return (true, nm)
    of kColor, kRect, kEnum, kInt, kFloat, kBool: return (true, t)
    else: return (true, t)
  case pr.kind
  of pkBool: (true, $pr.on)
  of pkInt: (true, $pr.n)
  of pkNumber: (true, formatFloat(pr.num, ffDecimal, pr.decimals))
  of pkChoice: (true, pr.choices[clamp(pr.n, 0, pr.choices.high)])
  of pkColor: (true, "color(" & $pr.color.r & ", " & $pr.color.g & ", " & $pr.color.b & ")")
  else: (false, "")

proc ensureVar(name: string; p: Param): string =
  ## The text with `var name = ...` added when the file has no such name.
  if design.varOf(name) >= 0 or '.' in name or '[' in name: return src.text
  let init = case p.kind
             of kVStr: "\"\""
             of kVInt: "0"
             of kVFloat: "0.0"
             of kVBool: "false"
             of kVStrs: "newSeq[string]()"
             of kVInts: "newSeq[int]()"
             else: "0"
  src.insertLinesAt(declsAt(), "var " & name & " = " & init)

proc propChanged(k: int) =
  let it = propsFor
  if it == nil or k < 0 or k >= propMap.len: return
  let (pi, _) = propMap[k]
  if pi <= -1000: return
  if pi < 0:
    # a variable's starting value
    let vi = -1 - pi
    if vi >= design.vars.len: return
    let v = design.vars[vi]
    let init = v.node[^1]
    let t = props[k].text
    tryChange(proc (): string = apply(src.text, [(src.startOff(init), src.endOff(init), t)]), it.line)
    return
  let p = ovParams[pi]
  let (ok, code) = valueFor(p, props[k])
  if not ok:
    status = "Not a name: " & props[k].text
    return
  let line = it.line
  if p.kind in {kVStr, kVInt, kVFloat, kVBool, kVStrs, kVInts}:
    # (the variable named: made when the file has none)
    try:
      let t1 = src.setArg(it.call, pi, p.name, code, it.argNode(ovParams, pi))
      let s1 = parseSrc(t1)
      let d1 = readDesign(s1)
      if d1.varOf(code) < 0 and '.' notin code and '[' notin code:
        let oldSrc = src
        let oldDesign = design
        src = s1
        design = d1
        let t2 = ensureVar(code, p)
        src = oldSrc
        design = oldDesign
        change(t2, line + 1)
      else: change(t1, line)
    except DesignError as e: status = "Not done: " & e.msg
    return
  # (several of its kind chosen: set on all of them, in one change)
  if sel.len > 1:
    var edits: seq[Edit]
    var lines: seq[int]
    for x in sel:
      lines.add x.line
      if x.call == nil or x.name != it.name or x.kind notin {ikControl, ikEvent, ikValue}: continue
      try: edits.add src.argEdit(x.call, pi, p.name, code, x.argNode(ovParams, pi))
      except DesignError: discard
    if edits.len > 1:
      let n = edits.len
      afterLines = lines
      tryChange(proc (): string = apply(src.text, edits), line)
      status = p.name & " set on " & $n & " " & it.name & " controls"
      return
  # (back to the default: the argument taken out, when it is named or last)
  let a = it.argNode(ovParams, pi)
  if a != nil and p.default.len > 0 and code == p.default:
    let pos = it.call.positional
    if a.kind == nkExprEqExpr or (pos.len > 0 and pos[^1] == a and it.call.args[^1] == a):
      tryChange(proc (): string = src.removeArg(it.call, a), line)
      return
  tryChange(proc (): string = src.setArg(it.call, pi, p.name, code, a), line)

proc resetProp(k: int) =
  let it = propsFor
  if it == nil or k < 0 or k >= propMap.len: return
  let (pi, _) = propMap[k]
  if pi < 0: return
  let a = it.argNode(ovParams, pi)
  if a == nil:
    status = "It is not set"
    return
  let p = ovParams[pi]
  let pos = it.call.positional
  if p.default.len == 0:
    status = p.name & " has no default: it must be given"
    return
  if a.kind != nkExprEqExpr and not (pos.len > 0 and pos[^1] == a and it.call.args[^1] == a):
    tryChange(proc (): string = src.setArg(it.call, pi, p.name, p.default, a), it.line)
    return
  tryChange(proc (): string = src.removeArg(it.call, a), it.line)

proc buildVarProps() =
  varProps.setLen(0)
  varsText = src.text
  for v in design.vars:
    if v.init.len == 0: continue
    let kind = if v.isConst: "const" elif v.isLet: "let" else: "var"
    varProps.add textProp(v.name, v.init, kind,
                          kind & " " & v.name & (if v.typ.len > 0: ": " & v.typ else: "") &
                          " (line " & $v.line & ") -- the value it starts with")

# ---- the Object Tree ---------------------------------------------------------------------------

proc buildTree() =
  treeLines.setLen(0)
  treeItems.setLen(0)
  let pg = page()
  if pg == nil: return
  proc add(it: Item; depth: int) =
    if it.kind == ikCode: return
    let mark = case it.kind
               of ikEvent: "* "
               of ikBox: "~ "
               of ikArm: (if it.parent != nil and ev.armShown(it.parent) >= 0 and
                              it.parent.kids[ev.armShown(it.parent)] == it: "> " else: "  ")
               else: ""
    treeLines.add repeat("    ", depth) & mark & design.label(it)
    treeItems.add it
    if it.kind == ikBlock and it.bodies.len > 1:
      for k, b in it.bodies:
        treeLines.add repeat("    ", depth + 1) & (if k == 0: "(first side)" else: "(second side)")
        treeItems.add it
        for x in b: add(x, depth + 2)
    else:
      for x in it.kids: add(x, depth + 1)
  treeLines.add pg.title & "  (" & $pg.kind & ")"
  treeItems.add pg.root
  for x in pg.root.kids: add(x, 1)

# ---- drawing the surface ------------------------------------------------------------------------

proc applyLook(k: int; body: proc ()) =
  ## The page drawn in a look of its own (only the page).
  let theme = ui.theme
  let sizes = ui.sizes
  let rtl = ui.rtl
  case k
  of 1: ui.sizes = csTouch
  of 2:
    for t in builtinThemes:
      if t.name == "Dark": ui.theme = t.theme
  of 3: ui.rtl = true
  of 4: ui.theme = schemeOf(ownColors)
  else: discard
  try: body()
  finally:
    ui.theme = theme
    ui.sizes = sizes
    ui.rtl = rtl

proc frameAround(r: Rect; title: string) =
  ## A 3.1 window frame round the page, its title bar.
  let th = ui.theme
  let tb = rect(r.x, r.y - dp(20), r.w, dp(20))
  fill(rect(r.x - 4, tb.y - 4, r.w + 8, r.h + tb.h + 8), th.face)
  fill(rect(r.x - 5, tb.y - 5, r.w + 10, 1), th.frame)
  fill(rect(r.x - 5, r.y + r.h + 4, r.w + 10, 1), th.frame)
  fill(rect(r.x - 5, tb.y - 5, 1, r.h + tb.h + 10), th.frame)
  fill(rect(r.x + r.w + 4, tb.y - 5, 1, r.h + tb.h + 10), th.frame)
  fill(tb, th.select)
  let tw = textWidth(title)
  text(tb.x + (tb.w - tw) div 2, tb.y + (tb.h - FontH) div 2, title, th.selectText)
  # the size grip (drag it: the page's size)
  let g = rect(r.x + r.w - dp(10), r.y + r.h - dp(10), dp(10), dp(10))
  for k in 1 .. 3:
    let o = k * dp(3)
    line(g.x + g.w - o, g.y + g.h - 1, g.x + g.w - 1, g.y + g.h - o, th.shadow)

proc outlineRect(r: Rect; c: Color; t = 1) =
  fill(rect(r.x - t, r.y - t, r.w + 2 * t, t), c)
  fill(rect(r.x - t, r.y + r.h, r.w + 2 * t, t), c)
  fill(rect(r.x - t, r.y, t, r.h), c)
  fill(rect(r.x + r.w, r.y, t, r.h), c)

var sizing: tuple[on: bool; w0, h0, x0, y0: int]

proc writeSize(pg: Page; w, h: int) =
  if pg.sizeCall == nil: return
  let ints = block:
    var xs: seq[PNode]
    for a in pg.sizeCall.args:
      let x = if a.kind == nkExprEqExpr: a[1] else: a
      if x.kind in {nkIntLit .. nkUInt64Lit}: xs.add x
    xs
  if ints.len < 2: return
  let line = -1
  change(apply(src.text, [(src.startOff(ints[0]), src.endOff(ints[0]), $w),
                          (src.startOff(ints[1]), src.endOff(ints[1]), $h)]), line)

const Unnamed = {arButton, arToggleButton, arCheckBox, arRadioButton, arTextField, arTextArea,
                 arPasswordField, arComboBox, arList, arSlider, arSpinButton, arLink, arTable, arTree}
  ## (the roles a screen reader must be told the name of)

proc nodeRect(n: AccessNode): Rect =
  ## (a node's place on the designer's window: the reader's device pixels
  ## back to the designer's, a right-to-left look mirrored back)
  let z = max(1, zoom)
  result = rect(n.x div z, n.y div z, n.w div z, n.h div z)
  if look == 3: result.x = ui.w - result.x - result.w

proc nodeOf(it: Item): int =
  ## The page's node of control `it` (-1 none): the biggest one inside it
  ## that is a control, else the biggest one.
  result = -1
  if it == nil or not it.drawn or it.rect.w <= 0: return
  let outer = rect(it.rect.x - 2, it.rect.y - 2, it.rect.w + 4, it.rect.h + 4)
  var best = -1
  var bestControl = false
  for i, n in pageNodes:
    if n.role in {arWindow, arPane, arGroup}: continue
    let r = nodeRect(n)
    if r.w <= 0 or r.h <= 0 or not outer.contains(point(r.x, r.y)) or
       not outer.contains(point(r.x + r.w - 1, r.y + r.h - 1)): continue
    let control = n.role in Unnamed
    if best < 0 or (control and not bestControl) or
       (control == bestControl and r.w * r.h > nodeRect(pageNodes[best]).w * nodeRect(pageNodes[best]).h):
      best = i
      bestControl = control
  result = best

proc stopsOf(nodes: seq[AccessNode]): seq[uint32] =
  ## The stops of Tab of a page drawn without input (the designer's): its
  ## controls in the order they are drawn -- a list, a table, a tree one
  ## stop, not what is in them; a tool bar's run of buttons one, its lit
  ## button; not a menu's items, nor what is disabled.
  for i, n in nodes:
    if n.role notin Unnamed or asDisabled in n.states: continue
    var inside = false
    for j in countdown(i - 1, 0):
      let m = nodes[j]
      if (m.role in {arList, arTable, arTree, arMenu, arMenuBar, arTabList} or
          m.role == arToolBar and asFocusable notin n.states) and
         n.x >= m.x and n.y >= m.y and n.x + n.w <= m.x + m.w and n.y + n.h <= m.y + m.h:
        inside = true
        break
    if not inside: result.add n.id

proc controlItems(it: Item; into: var seq[Item]) =
  ## (the page's controls, every body's, in the order they are in the file)
  if it == nil: return
  if it.kind in {ikControl, ikEvent, ikValue} and it.drawn: into.add it
  for k in it.kids: controlItems(k, into)
  for b in it.bodies:
    for k in b: controlItems(k, into)

proc stopItems(): Table[uint32, Item] =
  ## (each stop of Tab's control in the file)
  let pg = page()
  if pg == nil: return
  var its: seq[Item]
  controlItems(pg.root, its)
  for it in its:
    let n = nodeOf(it)
    if n >= 0 and pageNodes[n].id notin result: result[pageNodes[n].id] = it

proc tabIndexBefore(it: Item): tuple[stmt: PNode; k: int] =
  ## (the `tabIndex k` written just before control `it`, if one is)
  let (list, _) = it.parentList
  if list == nil: return (nil, 0)
  let ss = list.stmts
  var at = ss.find(it.node) - 1
  while at >= 0:
    # (over the names written before it too: `accessName`)
    let p = ss[at]
    if not p.isCallNode: break
    if p.callee == "tabIndex":
      let ps = p.positional
      if ps.len > 0 and ps[0].kind in {nkIntLit .. nkUInt64Lit}: return (p, int(ps[0].intVal))
      return (p, 0)
    if p.callee notin ["accessName", "accessNameOr"]: break
    dec at
  (nil, 0)

proc orderedStops(natural: seq[uint32]): seq[uint32] =
  ## (the stops as Tab goes: the ones with a `tabIndex` first, by it, then
  ## the rest as drawn -- the kit's order, `tabIndex`)
  let items = stopItems()
  var keys: seq[(int, int)]
  for i, id in natural:
    let t = if id in items: tabIndexBefore(items[id]).k else: 0
    keys.add ((if t > 0: t else: high(int)), i)
  keys.sort()
  for (_, i) in keys: result.add natural[i]

proc writeTabOrder(order: seq[uint32]) =
  ## The page's Tab order made `order`: `tabIndex 1, 2...` written before
  ## as few controls as it takes (the first ones of the order whose place is
  ## not the one they are drawn in), the ones there were taken away.
  let natural = pageDrawn
  let items = stopItems()
  var k = 0
  while k <= order.len:
    var rest: seq[uint32]
    for id in natural:
      if id notin order[0 ..< k]: rest.add id
    if rest == order[k .. ^1]: break
    inc k
  var drop: seq[PNode]
  for id, it in items:
    let t = tabIndexBefore(it)
    if t.stmt != nil: drop.add t.stmt
  var add: seq[tuple[n: PNode; k: int]]
  for i in 0 ..< min(k, order.len):
    if order[i] notin items:
      status = "That stop's control is not one of the file's (drawn by a call of yours)"
      return
    add.add (items[order[i]].node, i + 1)
  if drop.len == 0 and add.len == 0: return
  tryChange((proc (): string = src.writeTabIndexes(drop, add)))
  status = (if add.len == 0: "Tab goes as the controls are drawn: the tabIndex lines taken away"
            else: "Tab's order written: tabIndex 1 to " & $add.len & " before those controls")

proc driverTest(): string =
  ## The window being designed as a test for the driver (`retrokit drive
  ## PORT - < file.drive`): every control there by its name and role, then
  ## Tab through its stops in their order, each one checked.
  let pg = page()
  if pg == nil: return ""
  let fname = if filePath.len > 0: filePath.extractFilename else: "the file"
  result = "# The window \"" & pg.title & "\" of " & fname & ", driven as a person would:\n" &
           "# every control there found by its name, then Tab through them in their\n" &
           "# order. (Retro Designer: File > Export Driver Test)\n#\n" &
           "#   RETRO_DRIVE=7000 ./" & fname.changeFileExt("") & " &\n" &
           "#   retrokit drive 7000 - < " & fname.changeFileExt("drive") & "\n"
  if pg.kind == pgProc: result.add "#\n# (a window drawn by a proc: open it in the app first)\n"
  result.add "\n"
  var first = true
  for n in pageNodes:
    if n.role notin Unnamed or n.w <= 0: continue
    if n.name.strip.len == 0:
      result.add "# a " & roleWord(n.role) & " with no name: not found (Properties > Name It)\n"
      continue
    let cmd = if first: "wait " & nimLit(n.name) & " --role " & roleWord(n.role) & " --timeout 10000"
              else: "find " & nimLit(n.name) & " --role " & roleWord(n.role)
    result.add cmd & "\n"
    first = false
  if pageStops.len >= 2:
    result.add "\n# Tab, in its order\n"
    var byId: Table[uint32, AccessNode]
    for n in pageNodes: byId[n.id] = n
    var started = false
    for id in pageStops:
      if id notin byId: continue
      let n = byId[id]
      let what = nimLit(n.name.strip) & " --role " & roleWord(n.role)
      if not started:
        if n.name.strip.len == 0: continue        # (a start the driver can find)
        result.add "focus " & what & "\n"
        started = true
      else:
        result.add "key Tab\nfocused " & what & "\n"

proc exportDriverTest() =
  ## File > Export Driver Test: the test beside the file (its name, .drive).
  let t = driverTest()
  if t.len == 0:
    status = "No window to make a test of"
    return
  if filePath.len == 0:
    putClipboardText(t)
    status = "The file is not saved yet: the test copied (paste it into a .drive file)"
    return
  let path = filePath.changeFileExt("drive")
  try:
    writeFile(path, t)
    status = "Written: " & path & " (retrokit drive PORT - < " & path.extractFilename & ")"
  except IOError, OSError:
    status = "Could not write " & path & ": " & getCurrentExceptionMsg()

proc unnamedCount(): int =
  for n in pageNodes:
    if n.role in Unnamed and n.name.strip.len == 0: inc result

proc readAs(n: AccessNode): string =
  ## (a node as a screen reader and the driver know it: its role, its name)
  roleWord(n.role) & (if n.name.len > 0: " \"" & n.name & "\"" else: " (no name)")

proc namesOverlay(): bool =
  ## The page's stops of Tab numbered in their order, and the controls a
  ## screen reader cannot name -- no label before them, no `accessName` --
  ## outlined in red. A number dragged onto another: that stop takes its
  ## place in the order (`writeTabOrder`). True while one is dragged (the
  ## mouse is its).
  let th = ui.theme
  let red = color(220, 30, 30)
  for n in pageNodes:
    if n.role in Unnamed and n.name.strip.len == 0:
      let r = nodeRect(n)
      dashed(rect(r.x - 1, r.y - 1, r.w + 2, r.h + 2), red)
      dashed(r, red)
  var badges: seq[Rect]
  for i, id in pageStops:
    var b = Rect()
    for n in pageNodes:
      if n.id != id: continue
      let r = nodeRect(n)
      let tag = $(i + 1)
      let bw = max(textWidth(tag, style(size = 0.85)) + dp(6), dp(14))
      b = rect(r.x - dp(2), r.y - dp(2), bw, FontH - dp(1))
      if not (stopDrag.on and stopDrag.at == i):
        fill(b, if n.name.strip.len == 0 and n.role in Unnamed: red else: th.select)
        text(b.x + dp(3), b.y, tag, th.selectText, style(size = 0.85))
      break
    badges.add b
  # a number dragged: the stop to another place in the order
  if not stopDrag.on and ui.pressed and not inEditor and not readOnly:
    for i, b in badges:
      if b.w > 0 and mouseIn(b):
        stopDrag = (true, i)
        ui.redraw = true
        return true
  if not stopDrag.on: return false
  var to = -1
  for i, b in badges:
    if b.w > 0 and mouseIn(inset(b, -dp(3))): to = i
  if to >= 0 and to != stopDrag.at: outlineRect(inset(badges[to], -1), th.text, 2)
  let tag = $(stopDrag.at + 1)
  let g = rect(ui.mx + dp(6), ui.my - dp(6), max(textWidth(tag, style(size = 0.85)) + dp(6), dp(14)),
               FontH - dp(1))
  fill(g, th.select)
  outlineRect(g, th.text)
  text(g.x + dp(3), g.y, tag, th.selectText, style(size = 0.85))
  status = if to >= 0 and to != stopDrag.at: "Let go: this control becomes number " & $(to + 1) &
                                             " in Tab's order"
           else: "Drag the number onto another: the control takes that place in Tab's order"
  ui.redraw = true
  if not ui.mouseDown:
    let at = stopDrag.at
    stopDrag.on = false
    if to >= 0 and to != at and at < pageStops.len:
      var order = pageStops
      let id = order[at]
      order.delete(at)
      order.insert(id, to)
      writeTabOrder(order)
  true

proc suggestedName(it: Item): string =
  ## (a name for a control from its variable: `userName` -> "User name")
  if it == nil or it.call == nil: return ""
  for a in it.call.args:
    if a.kind == nkIdent:
      let s = a.ident.s
      var words = ""
      for i, ch in s:
        if i > 0 and ch.isUpperAscii: words.add ' '
        words.add(if i == 0: ch.toUpperAscii else: ch.toLowerAscii)
      return words
  ""

proc nameIt(it: Item; name: string) =
  ## `accessName "..."` put before control `it`: what screen readers and
  ## drivers know it by.
  if it == nil or name.strip.len == 0: return
  let (list, owner) = it.parentList
  if list == nil: return
  let at = list.stmts.find(it.node)
  if at < 0: return
  let line = it.line
  tryChange((proc (): string = src.insertAt(list, owner, at, "accessName " & nimLit(name.strip))), line + 1)
  status = "Named \"" & name.strip & "\" (accessName, line " & $line & ")"

proc surface() =
  let pg = page()
  let th = ui.theme
  if pg == nil:
    label(if src != nil and not src.ok: "The file does not read: line " & $src.errors[0].line &
            " -- " & src.errors[0].msg else: "This file has no window to design: no `app` block, " &
            "no `while beginFrame()` window, no proc that draws controls.")
    return
  let w = dp(pg.w)
  let h = dp(pg.h)
  let margin = dp(28)
  let whole = place(w + 2 * margin, h + 2 * margin + dp(20), fill = false)
  fill(whole, mixColor(th.face, th.shadow, 0.35))
  pageRect = rect(whole.x + margin, whole.y + margin + dp(20), w, h)
  frameAround(pageRect, pg.title)
  ev.focus = if sel.len > 0: sel[0] else: nil
  let a0 = accessTree.len
  let s0 = tabStops().len           # (none while the page takes no input: then from its nodes)
  applyLook(look, proc () = ev.drawPage(pg, pageRect))
  # (what a screen reader and a driver know of it: its nodes, its stops of Tab)
  pageNodes = if accessTree.len > a0: accessTree[a0 ..< accessTree.len] else: @[]
  pageStops.setLen(0)
  let stops = tabStops()
  for i in s0 ..< stops.len: pageStops.add uint32(stops[i])
  if pageStops.len == 0: pageStops = stopsOf(pageNodes)
  pageDrawn = pageStops
  pageStops = orderedStops(pageDrawn)
  if namesOn and not inEditor and not readOnly:
    if namesOverlay(): return       # (a number of the Tab order dragged: the mouse is its)
  if inEditor or readOnly:
    # (greyed: the file is the editor's, or another designer's)
    for y in countup(pageRect.y, pageRect.y + pageRect.h, 3):
      fill(rect(pageRect.x, y, pageRect.w, 1), mixColor(th.window, th.shadow, 0.6))
    let msg = if inEditor: "In your editor -- close it there to design again"
              else: hold.by & " has this file"
    let mw = textWidth(msg) + dp(20)
    let mr = rect(pageRect.x + (pageRect.w - mw) div 2, pageRect.y + pageRect.h div 2 - dp(14), mw, dp(28))
    fill(mr, th.window)
    outlineRect(mr, th.frame)
    text(mr.x + dp(10), mr.y + (mr.h - FontH) div 2, msg, th.text)
    return
  # hover, selection (over a dialog or menu shown on the page: on its layer)
  let over = mouseIn(pageRect)
  hoverItem = if over: itemAt(ui.mx, ui.my) else: nil
  let lay = if ev.overlay == nil: -1
            elif ev.overlay.name == "menu": LayerPopup
            else: LayerDialog
  let clip = clipRect()
  if lay >= 0:
    pushLayer(lay)
    pushClip(clip)
  defer:
    if lay >= 0:
      popClip()
      popLayer()
  if hoverItem != nil and (sel.len == 0 or hoverItem notin sel):
    outlineRect(hoverItem.rect, mixColor(th.select, th.window, 0.4))
  for it in sel:
    if it.drawn and it.rect.w > 0:
      outlineRect(it.rect, th.select, 2)
      # (no tag in an open menu: it would cover the rows; the status bar says it)
      if ev.overlay != nil and ev.overlay.name == "menu" and it != ev.overlay: continue
      let tag = design.label(it).split("  ")[0] & "  line " & $it.line
      let tw = textWidth(tag) + dp(8)
      let tr = rect(it.rect.x, max(pageRect.y - dp(18), it.rect.y - FontH - dp(6)), tw, FontH + dp(4))
      fill(tr, th.select)
      text(tr.x + dp(4), tr.y + dp(2), tag, th.selectText)
  # the page's size grip
  let grip = rect(pageRect.x + pageRect.w - dp(12), pageRect.y + pageRect.h - dp(12), dp(14), dp(14))
  if ui.pressed and mouseIn(grip) and pg.sizeCall != nil:
    sizing = (true, pg.w, pg.h, ui.mx, ui.my)
  if sizing.on:
    if ui.mouseDown:
      pg.w = max(160, sizing.w0 + int(round(float(ui.mx - sizing.x0) / ui.k)))
      pg.h = max(100, sizing.h0 + int(round(float(ui.my - sizing.y0) / ui.k)))
      ui.redraw = true
    else:
      sizing.on = false
      writeSize(pg, pg.w, pg.h)
    return
  # a control from the Widget Box: dropped (dragged) or placed (chosen, then a click)
  let drop = dropTarget(pageRect, "retro-widget")
  if drop != dsNone:
    target = targetAt(ui.mx, ui.my)
    fill(target.bar, th.select)
    if drop == dsDropped and ui.drag.items.len > 0:
      let nm = ui.drag.items[0]
      for x in widgetBox:
        if x.name == nm:
          insertExample(x, target)
          break
    return
  if placing >= 0 and over:
    target = targetAt(ui.mx, ui.my)
    fill(target.bar, th.select)
    if ui.pressed:
      insertExample(widgetBox[placing], target)
      if CtrlPressed notin ui.mods: placing = -1
    return
  # press, drag to move, click to choose
  if ui.pressed: onSurface = over
  if ui.pressed and over:
    ui.focus = 0
    let it = hoverItem
    let adding = CtrlPressed in ui.mods or ShiftPressed in ui.mods
    drag = (dkPress, it, ui.mx, ui.my)
    # (a press on the window itself -- or, with Ctrl or Shift, on a row or a group -- dragged:
    # a box that chooses what it touches)
    band = (it == nil or it == pg.root or (adding and it.containerOf), adding, sel,
            if it != nil and it != pg.root and adding and it.containerOf: it else: pg.root)
    if it == nil:
      if not adding: sel = @[pg.root]
    elif adding and sel.len > 0 and sel[0] != pg.root:
      let picked = it
      if it in sel: sel.keepItIf(it != picked) else: sel.add it
      if sel.len == 0: sel = @[pg.root]
    elif it notin sel:
      sel = @[it]
    if ui.clicks >= 2 and it != nil: eventCode(it)
  if drag.kind == dkPress and ui.mouseDown and abs(ui.mx - drag.x) + abs(ui.my - drag.y) > dp(6):
    if band.ok:
      drag.kind = dkBand
      sel = band.before                  # (the press chose nothing yet: the box does)
    elif drag.item != nil: drag.kind = dkMove
  if drag.kind == dkBand:
    let r = rect(min(drag.x, ui.mx), min(drag.y, ui.my), abs(ui.mx - drag.x) + 1, abs(ui.my - drag.y) + 1)
    let got = bandPicks(r, band.within)
    for x in got: outlineRect(x.rect, th.select, 2)
    outlineRect(r, th.select)
    ui.redraw = true
    if not ui.mouseDown:
      drag.kind = dkNone
      var s2 = if band.add: band.before.filterIt(it != pg.root) else: @[]
      for x in got:
        if x notin s2: s2.add x
      sel = if s2.len > 0: s2 else: @[pg.root]
      status = if got.len == 0: "Nothing in the box"
               elif sel.len == 1: "Chose " & sel[0].name
               else: $sel.len & " chosen: Delete, Copy, Cut, Duplicate, Group (Ctrl+G), Row (Ctrl+R) and " &
                     "Alt+Up/Down take them together; a property set goes to all of its kind"
    return
  if drag.kind == dkMove:
    target = targetAt(ui.mx, ui.my, drag.item)
    fill(target.bar, th.select)
    ui.redraw = true
    if not ui.mouseDown:
      let it = drag.item
      drag.kind = dkNone
      let (fl, _) = it.parentList
      try:
        let oldLines = src.stmtLines(it.node)
        let t = src.moveStmt(it.node, fl, target.list, target.owner, target.index)
        # (where it went: where it was put, counted in the new text)
        let ss = target.list.stmts
        var at = if target.index < ss.len: src.stmtLines(ss[target.index]).first
                 elif ss.len > 0: src.stmtLines(ss[^1]).last + 1 else: oldLines.first
        if at > oldLines.last: at -= oldLines.last - oldLines.first + 1
        change(t, at + (it.line - oldLines.first))
        status = "Moved"
      except DesignError as e: status = "Not moved: " & e.msg
  elif not ui.mouseDown and drag.kind != dkNone:
    drag.kind = dkNone

# ---- the panes --------------------------------------------------------------------------------

proc widgetBoxPane() =
  label "Widget Box", bold = true
  edit boxSearch
  var parts: seq[string]
  for x in widgetBox:
    if x.part notin parts: parts.add x.part
  let q = boxSearch.strip.toLowerAscii
  tree(boxSel, max(4, (remainingH() - 4 * FontH - dp(16)) div ItemH)):
    for p in parts:
      var open = boxOpen.getOrDefault(p, q.len > 0)
      if q.len > 0: open = true
      var any = false
      for x in widgetBox:
        if x.part == p and (q.len == 0 or q in x.title.toLowerAscii or q in x.name.toLowerAscii):
          any = true
      if not any: continue
      branch p, open:
        for i, x in widgetBox:
          if x.part != p: continue
          if q.len > 0 and q notin x.title.toLowerAscii and q notin x.name.toLowerAscii: continue
          if leaf(x.title, id = x.name):
            placing = i
            status = "Click on the window where " & x.title & " goes (Esc: not now)"
          # (dragged out of the box: a drag onto the window)
          if ui.pressed and hover(ui.lastRect): boxPress = (x.name, x.title, ui.mx, ui.my)
      boxOpen[p] = open
  # (what the chosen one is)
  let chosen = boxSel.split('/')
  var about = "Choose a control, then click on the window where it goes -- or drag it there."
  for x in widgetBox:
    if chosen.len == 2 and x.title == chosen[1] and x.part == chosen[0]: about = x.about
  label about.replace("`", "")
  if boxPress.name.len > 0:
    if not ui.mouseDown: boxPress.name = ""
    elif not dragging() and abs(ui.mx - boxPress.x) + abs(ui.my - boxPress.y) > dp(8):
      startDrag("retro-widget", [boxPress.name], boxPress.title)
      boxPress.name = ""

proc treePane() =
  label "Object Tree", bold = true
  let pg = page()
  if pg == nil: return
  buildTree()
  var k = -1
  if sel.len > 0:
    k = treeItems.find(sel[0])
  let before = k
  if listbox(treeLines, k, rows = -1) or k != before:
    if k >= 0 and k < treeItems.len:
      let it = treeItems[k]
      if it.kind == ikArm and it.parent != nil:
        it.parent.shown = it.parent.kids.find(it)
        # (an arm `if x == N`: the variable set so the page shows it)
        let n = it.node
        if n.kind in {nkElifBranch, nkElifExpr} and n.len > 0 and n[0].kind == nkInfix and
           n[0].len == 3 and n[0][1].kind == nkIdent and n[0][2].kind in {nkIntLit .. nkUInt64Lit}:
          let c = ev.cellFor(n[0][1])
          c.i = int(n[0][2].intVal)
          c.kind = vkInt
      sel = @[it]

proc propertiesPane() =
  let it = if sel.len > 0: sel[0] else: nil
  if it == nil or it.call == nil:
    label "Choose a control on the window."
    return
  # (what screen readers and drivers know it by)
  let k0 = nodeOf(it)
  if k0 >= 0:
    let n = pageNodes[k0]
    row([-1, 0, 0]):
      label("Read as: " & readAs(n),
            color = if n.role in Unnamed and n.name.strip.len == 0: color(200, 30, 30) else: ui.theme.text)
      if n.role in Unnamed and n.name.strip.len == 0:
        if button("&Name It...", enabled = not readOnly and not inEditor):
          nameFor = it
          nameText = suggestedName(it)
          nameAsk = true
      elif n.name.len > 0:
        if button("Driver Command"):
          let cmd = "click " & nimLit(n.name) & " --role " & roleWord(n.role)
          putClipboardText(cmd)
          status = "Copied: retrokit drive PORT " & cmd
        tooltip "The command that clicks it, for `retrokit drive` (the app run with RETRO_DRIVE=PORT)"
  if sel.len > 1:
    var same = 0
    for x in sel:
      if x.name == it.name: inc same
    label($sel.len & " chosen" & (if same > 1: ": what you set goes to the " & $same & " " & it.name & " controls"
                                  else: ": these are the first one's"), color = ui.theme.gray)
  if it != propsFor or propsText != src.text: buildProps(it)
  if props.len == 0:
    label "It has nothing to set."
    return
  let k = propertyGrid(props, propSel, height = remainingH() - EditH - 3 * Gap, key = "designer-props")
  if k >= 0: propChanged(k)
  row:
    if button("&Reset", enabled = propSel >= 0 and propSel < propMap.len and propMap[propSel].param >= 0):
      resetProp(propSel)
    if button("Edit &Code", enabled = it.kind in {ikEvent, ikControl, ikValue, ikBlock}):
      editCode(it.line)

proc eventsPane() =
  let it = if sel.len > 0: sel[0] else: nil
  if it == nil or it.call == nil:
    label "Choose a control on the window."
    return
  label it.name, bold = true
  if it.kind == ikEvent:
    label eventName(it.name) & ": it runs the code under it."
    let body = it.body
    if body != nil:
      var n = 0
      for st in body.stmts:
        label "  " & src.lineText(src.lineOfNode(st)).strip
        inc n
        if n >= 6:
          label "  ..."
          break
    if button("Edit &Code", isDefault = true): eventCode(it)
  elif it.kind == ikControl and it.returnsBool:
    label "No code runs when it is " & eventName(it.name).toLowerAscii & "."
    if button("Add the " & eventName(it.name) & " &Event", isDefault = true): eventCode(it)
  else:
    label "This control has no event."

proc variablesPane() =
  if varsText != src.text: buildVarProps()
  if varProps.len == 0:
    label "The file has no variables yet."
    return
  let k = propertyGrid(varProps, varSel, height = remainingH() - EditH - 3 * Gap, key = "designer-vars")
  if k >= 0:
    var n = -1
    for v in design.vars:
      if v.init.len == 0: continue
      inc n
      if n == k:
        let init = v.node[^1]
        let t = varProps[k].text
        tryChange(proc (): string = apply(src.text, [(src.startOff(init), src.endOff(init), t)]))
        break
  row([-1, 0]):
    edit renameTo
    if button("Re&name", enabled = varSel >= 0 and varSel < varProps.len and renameTo.strip.len > 0):
      let old = varProps[varSel].name
      let nw = renameTo.strip
      let was = src.text
      tryChange(proc (): string = src.renameIdent(old, nw))
      if src.text != was: status = "Renamed " & old & " to " & nw
      renameTo = ""

# ---- the Motion pane (0.99.34) ----------------------------------------------------------------------

proc readTracks() =
  ## (the page's lines of keyframes: in its controls' arguments, in its `let`s and `var`s)
  tracks.setLen(0)
  tracksText = src.text
  tracksPage = pageIdx
  let pg = page()
  if pg == nil: return
  for it in pg.root.walk:
    if it.call != nil and it.kind in {ikControl, ikEvent, ikValue, ikBlock}:
      let params = it.chosenOverload
      for i, p in params:
        let a = it.argNode(params, i)
        if a != nil: src.tracksIn((if a.kind == nkExprEqExpr: a[1] else: a), it.name & "'s " & p.name, tracks)
    elif it.kind == ikCode and it.node != nil and it.node.kind in {nkLetSection, nkVarSection}:
      for d in it.node:
        if d.kind == nkIdentDefs and d.len >= 3: src.tracksIn(d[^1], src.textOf(d[0]), tracks)
  trackSel = clamp(trackSel, 0, max(0, tracks.high))
  if trackSel < tracks.len and keySel >= tracks[trackSel].keys.len: keySel = -1

proc writeKeys(t: Track; keys: seq[TimeKey]) =
  ## (the track's keys written into the file, one change)
  let e = src.keysEdit(t, keys)
  tryChange(proc (): string = apply(src.text, [e]), t.line)
  status = "Keys of " & t.what & ": " & keysText(keys)

proc animateParam(it: Item; pi: int) =
  ## (a number of the control's made a line of keyframes, from it back to it)
  let params = it.chosenOverload
  if pi < 0 or pi >= params.len: return
  let p = params[pi]
  let a = it.argNode(params, pi)
  let v = if a == nil: p.default
          elif a.kind == nkExprEqExpr: src.textOf(a[1])
          else: src.textOf(a)
  var n = 0.0
  try: n = parseFloat(v.strip)
  except ValueError:
    status = p.name & " is code, not a number: written as keyframes by hand"
    return
  discard n
  let code = animatedCode(v, p.kind == kInt)
  tryChange(proc (): string = src.setArg(it.call, pi, p.name, code, a), it.line)
  status = p.name & " of " & it.name & " animated: drag its keys on the timeline"

proc timelineStrip(t: Track; r: Rect) =
  ## (the track drawn: its time along, a diamond a key, the play head; keys chosen, dragged, added)
  let th = ui.theme
  fill(r, th.window)
  outlineRect(r, th.frame)
  let span = max(100, int(float(t.length) * 1.15))
  let x0 = r.x + dp(8)
  let w = r.w - dp(16)
  proc xOf(ms: float): int = x0 + int(ms / float(span) * float(w))
  proc msOf(x: int): int = int(round(float(x - x0) / float(w) * float(span) / 10)) * 10
  # (its ruler: a tick each 100 ms, a number each second or half)
  let step = if span > 4000: 1000 elif span > 1500: 500 else: 100
  var ms = 0
  while ms <= span:
    let x = xOf(float(ms))
    fill(rect(x, r.y + 1, 1, (if ms mod (step * 2) == 0: dp(8) else: dp(4))), th.shadow)
    if ms mod (step * 2) == 0: text(x + 2, r.y + 1, $ms, th.gray)
    ms += step
  # (its values, a line through the track, low at the foot)
  var lo = Inf
  var hi = -Inf
  for k in t.keys:
    lo = min(lo, k.value)
    hi = max(hi, k.value)
  if hi - lo < 1e-9: hi = lo + 1
  let gy = r.y + dp(18)
  let gh = r.h - dp(30)
  proc yOf(v: float): int = gy + gh - int((v - lo) / (hi - lo) * float(gh))
  var px, py = -1
  for i in 0 .. 60:
    let m = float(t.length) * float(i) / 60
    let x = xOf(m)
    let y = yOf(keyframeValue(t.keys, m, t.curve))
    if px >= 0:
      let (a, b) = (min(py, y), max(py, y))
      fill(rect(px, a, max(1, x - px), max(1, b - a + 1)), mixColor(th.window, th.select, 0.35))
    px = x
    py = y
  # (the keys)
  var hit = -1
  for i, k in t.keys:
    let c = rect(xOf(float(k.ms)) - dp(5), yOf(k.value) - dp(5), dp(11), dp(11))
    let on = i == keySel
    fill(c, if on: th.select else: th.text)
    if on: outlineRect(rect(c.x - 2, c.y - 2, c.w + 4, c.h + 4), th.select)
    if mouseIn(c): hit = i
  # (the play head)
  let head = xOf(clamp(timelineMs, 0, float(span)))
  fill(rect(head, r.y, 1, r.h), color(200, 40, 40))
  if readOnly or inEditor: return
  if ui.pressed and mouseIn(r):
    if hit >= 0:
      keySel = hit
      keyDrag = hit
      keyMs = $t.keys[hit].ms
      keyValue = valueText(t.keys[hit].value)
    elif ui.clicks >= 2:
      # (a key added where the double click is, its value the line's there)
      let at = max(0, msOf(ui.mx))
      let (keys, k) = withKey(t.keys, (at, keyframeValue(t.keys, float(at), t.curve)))
      keySel = k
      writeKeys(t, keys)
    else:
      # (the play head put there: the page drawn as it is then)
      playing = false
      timelineMs = float(max(0, msOf(ui.mx)))
  if keyDrag >= 0 and keyDrag < t.keys.len:
    if ui.mouseDown:
      let at = max(0, msOf(ui.mx))
      timelineMs = float(at)
      fill(rect(xOf(float(at)), r.y, 1, r.h), th.select)
    if ui.released:
      let at = max(0, msOf(ui.mx))
      if at != t.keys[keyDrag].ms:
        let (keys, k) = movedKey(t.keys, keyDrag, at)
        keySel = k
        writeKeys(t, keys)
      keyDrag = -1

proc colorsPane() =
  ## (0.99.34) A scheme of the app's own from three colours (`schemeEditor`): the page shown in it
  ## by Look: Own colors; Copy as code gives the line for the app's start.
  if schemeEditor(ownColors, "designer", preview = false): look = 4
  label("The page in them: Look: Own colors. Copy as code: the scheme as a line of Nim -- " &
        "`ui.theme = harmonyScheme(...)` at the app's start, or both in `schemePair`.",
        color = ui.theme.gray)

proc motionPane() =
  if tracksText != src.text or tracksPage != pageIdx: readTracks()
  let it = if sel.len > 0: sel[0] else: nil
  # (a number of the chosen control animated)
  if it != nil and it.call != nil and not readOnly and not inEditor:
    var names: seq[string]
    var idx: seq[int]
    for i, p in it.chosenOverload:
      if p.kind in {kInt, kFloat}:
        names.add p.name
        idx.add i
    if names.len > 0:
      row([-1, 0]):
        animPick = clamp(animPick, 0, names.high)
        combo(names, animPick)
        if button("&Animate"): animateParam(it, idx[animPick])
      tooltip "Its number made a line of keyframes (`keyframes` of retroui/motion) for the timeline to change"
  if tracks.len == 0:
    label "This page moves nothing yet: choose a control and Animate"
    label "one of its numbers, or write `keyframes([(0, 0.0), (300, 1.0)])`."
    return
  var names: seq[string]
  for t in tracks: names.add t.what & "  (line " & $t.line & ")"
  let before = trackSel
  combo(names, trackSel)
  if trackSel != before: keySel = -1
  let t = tracks[clamp(trackSel, 0, tracks.high)]
  # (played: the page drawn as the app draws it, again and again)
  if playing:
    timelineMs = float(ui.now - playStart)
    if not t.loop and timelineMs >= float(t.length):
      timelineMs = float(t.length)
      playing = false
    else:
      if t.loop and t.length > 0: timelineMs = timelineMs mod float(t.length)
      wakeIn(16)
  timelineStrip(t, place(available(), dp(110)))
  row:
    if button(if playing: "&Stop" else: "&Play"):
      playing = not playing
      if playing: playStart = ui.now - int(timelineMs)
    label "at " & $int(timelineMs) & " ms: " & valueText(t.valueAt(timelineMs))
  if readOnly or inEditor: return
  row([60, -1, 0]):
    label "C&urve:"
    var c = ord(t.curve)
    var curves: seq[string]
    for v in Curve: curves.add $v
    if combo(curves, c):
      let code = curves[c]
      tryChange(proc (): string = src.setArg(t.call, CurveArg, "curve", code), t.line)
    var lp = t.loop
    if checkbox("&Loop", lp):
      tryChange(proc (): string = src.setArg(t.call, LoopArg, "loop", $lp), t.line)
  if keySel >= 0 and keySel < t.keys.len:
    row([60, -1, 60, -1]):
      label "&Time:"
      edit keyMs
      label "&Value:"
      edit keyValue
    row:
      if button("Set &Key", isDefault = true):
        try:
          let ms = parseInt(keyMs.strip)
          let v = parseFloat(keyValue.strip)
          var (keys, k) = movedKey(t.keys, keySel, ms)
          keys[k].value = v
          keySel = k
          writeKeys(t, keys)
        except ValueError: status = "A key's time is whole milliseconds, its value a number"
      if button("&Delete Key", enabled = t.keys.len > 2):
        writeKeys(t, withoutKey(t.keys, keySel))
        keySel = -1
  else:
    label "Click a key to change it; double-click the track to add one.", color = ui.theme.gray

# ---- keys -------------------------------------------------------------------------------------

proc ctrl(k: KeyCode): bool = CtrlPressed in ui.mods and ui.key == k and not ui.keyUsed

proc keys() =
  # (commands of the whole window first; then, unless a box takes the typing,
  # the ones of the window being designed)
  if ctrl(KeyS):
    ui.keyUsed = true
    save()
    return
  elif ctrl(KeyO):
    ui.keyUsed = true
    whenSaved(proc () = (dlgPath = ""; openDlg = true))
    return
  elif ctrl(KeyN):
    ui.keyUsed = true
    whenSaved(newFile)
    return
  elif keyHit(KeyF5):
    previewOn = not previewOn
    return
  if previewOn:
    # (the preview's controls have the keys; Esc ends it)
    if keyHit(KeyEsc): previewOn = false
    return
  if ui.takesText and not onSurface: return
  if ctrl(KeyZ):
    ui.keyUsed = true
    if ShiftPressed in ui.mods: doRedo() else: doUndo()
  elif ctrl(KeyY):
    ui.keyUsed = true
    doRedo()
  elif ctrl(KeyC):
    ui.keyUsed = true
    let t = copySel()
    if t.len > 0: putClipboardText(t)
  elif ctrl(KeyX):
    ui.keyUsed = true
    let t = copySel()
    if t.len > 0:
      putClipboardText(t)
      deleteSel()
  elif ctrl(KeyV):
    ui.keyUsed = true
    pasteCode(getClipboardText())
  elif ctrl(KeyD):
    ui.keyUsed = true
    let t = copySel()
    if t.len > 0: pasteCode(t)
  elif ctrl(KeyA):
    ui.keyUsed = true
    let pg = page()
    if pg != nil:
      # (every control on the window: what a box round all of it would choose)
      let all = bandPicks(rect(-100000, -100000, 200000, 200000), pg.root)
      if all.len > 0:
        sel = all
        status = $all.len & " chosen"
  elif ctrl(KeyR):
    ui.keyUsed = true
    wrapSel("row:")
  elif ctrl(KeyG):
    ui.keyUsed = true
    wrapSel("group \"Group\":")
  elif AltPressed in ui.mods and ui.key == KeyUp:
    ui.keyUsed = true
    moveBy(-1)
  elif AltPressed in ui.mods and ui.key == KeyDown:
    ui.keyUsed = true
    moveBy(1)
  elif keyHit(KeyDelete):
    deleteSel()
  elif keyHit(KeyEsc):
    if previewOn: previewOn = false
    elif placing >= 0:
      placing = -1
      status = "Ready"
    elif sel.len > 0 and sel[0].parent != nil:
      var p = sel[0].parent
      while p != nil and p.kind == ikArm and p.parent != nil: p = p.parent
      sel = @[p]
  elif keyHit(KeyEnter):
    if sel.len > 0: eventCode(sel[0])

# ---- the window -------------------------------------------------------------------------------

type View = tuple[page: int; item: Item; name: string]

proc views(): seq[View] =
  ## What the Page list offers: the pages, and under each its dialogs (a
  ## dialog is designed shown over its page).
  if design == nil: return
  for i, p in design.pages:
    result.add (i, Item(nil), p.title & "  (" & $p.kind & ")")
    for x in p.root.walk:
      if x.kind == ikBlock and x.name in ["dialog", "wizard"]:
        let ps = x.call.positional
        let t = if ps.len > 1: ev.valueOf(ps[1]) else: Value()
        result.add (i, x, "      " & (if t.kind == vkStr: t.s.replace("&", "") else: x.name & " at line " & $x.line) &
                          "  (" & x.name & ")")

proc viewNow(vs: seq[View]): int =
  ## The view shown now: the dialog the chosen item is in, else the page.
  result = -1
  for i, v in vs:
    if v.page != pageIdx: continue
    if v.item == nil:
      if result < 0: result = i
    elif sel.len > 0 and sel[0].inside(v.item): result = i

proc chooseView(v: View) =
  if v.page != pageIdx: sel.setLen(0)
  pageIdx = v.page
  if v.item != nil: sel = @[v.item]
  elif sel.len > 0 and sel[0] != nil:
    # (back to the page: off the dialog)
    for x in design.pages[pageIdx].root.walk:
      if x.kind == ikBlock and x.name in ["dialog", "wizard"] and sel[0].inside(x):
        sel.setLen(0)
        break

proc main() =
  initRegistry()
  for p in packageControls: p()
  # (a web view in the design is drawn the kit's way: the system's engine
  #  would be a window of its own over the designer)
  webEngine = weKit
  settings = loadSettings(SettingsName)
  editorCmd = settings.getOrDefault("editor")
  namesOn = settings.getOrDefault("names") == "true"
  accessKeep = true                    # (the page's names and stops of Tab: `pageNodes`)
  # (the panes as they were left)
  try:
    leftW = parseInt(settings.getOrDefault("leftW", $leftW))
    midW = parseInt(settings.getOrDefault("midW", $midW))
    treeH = parseInt(settings.getOrDefault("treeH", $treeH))
  except ValueError: discard
  var args: seq[string]
  for a in commandLineParams():
    if not a.startsWith("-"): args.add a
  if args.len > 0:
    if not fileExists(args[0]):
      try: writeFile(args[0], NewFileText) except IOError: discard
    openFile(args[0])
  else: newFile()
  var recent: seq[string]
  app "Retro Designer", 1180, 760:
    watchEditor()
    if inEditor: wakeIn(400)
    if closeRequested():
      if dirty:
        cancelClose()
        afterSave = proc () = quitApp()
        askSave = true
    recent = settings.getOrDefault("recent").split('\t').filterIt(it.len > 0)
    menubar:
      menu "&File":
        if menuItem("&New", "Ctrl+N"): whenSaved(newFile)
        if menuItem("&Open...", "Ctrl+O"): whenSaved(proc () = (dlgPath = ""; openDlg = true))
        if menuItem("&Save", "Ctrl+S", enabled = not readOnly and not inEditor): save()
        if menuItem("Save &As...", enabled = not inEditor):
          dlgPath = filePath
          saveDlg = true
        if menuItem("&Reload", enabled = filePath.len > 0 and not inEditor):
          whenSaved(proc () = openFile(filePath))
        menuSeparator()
        if menuItem("Export &Driver Test", enabled = page() != nil): exportDriverTest()
        if recent.len > 0:
          menuSeparator()
          for i, r in recent:
            if menuItem("&" & $(i + 1) & " " & r.extractFilename):
              let p = r
              whenSaved(proc () = openFile(p))
        menuSeparator()
        if menuItem("E&xit"): requestClose()
      menu "&Edit":
        if menuItem("&Undo", "Ctrl+Z", enabled = undos.len > 0): doUndo()
        if menuItem("&Redo", "Ctrl+Y", enabled = redos.len > 0): doRedo()
        menuSeparator()
        if menuItem("Cu&t", "Ctrl+X", enabled = sel.len > 0):
          let t = copySel()
          if t.len > 0:
            putClipboardText(t)
            deleteSel()
        if menuItem("&Copy", "Ctrl+C", enabled = sel.len > 0):
          let t = copySel()
          if t.len > 0: putClipboardText(t)
        if menuItem("&Paste", "Ctrl+V"): pasteCode(getClipboardText())
        if menuItem("D&uplicate", "Ctrl+D", enabled = sel.len > 0):
          let t = copySel()
          if t.len > 0: pasteCode(t)
        if menuItem("&Delete", "Del", enabled = sel.len > 0): deleteSel()
        if menuItem("Select &All", "Ctrl+A"):
          let pg = page()
          if pg != nil:
            let all = bandPicks(rect(-100000, -100000, 200000, 200000), pg.root)
            if all.len > 0: sel = all
        menuSeparator()
        if menuItem("Edit &Code", "Enter", enabled = sel.len > 0): eventCode(sel[0])
        if menuItem("Se&ttings..."): settingsOpen = true
      menu "&Layout":
        if menuItem("Put in a &Row", "Ctrl+R", enabled = sel.len > 0): wrapSel("row:")
        if menuItem("Put in a &Column", enabled = sel.len > 0): wrapSel("col:")
        if menuItem("Put in a &Group", "Ctrl+G", enabled = sel.len > 0): wrapSel("group \"Group\":")
        if menuItem("Put in a &Panel", enabled = sel.len > 0): wrapSel("panel:")
        if menuItem("Put in a C&ard", enabled = sel.len > 0): wrapSel("card \"Card\":")
        if menuItem("Put in a &Form", enabled = sel.len > 0): wrapSel("form 0:")
        menuSeparator()
        if menuItem("&Take Out of Its Container", enabled = sel.len > 0): unwrapSel()
        menuSeparator()
        if menuItem("Move &Up", "Alt+Up", enabled = sel.len > 0): moveBy(-1)
        if menuItem("Move &Down", "Alt+Down", enabled = sel.len > 0): moveBy(1)
      menu "&View":
        for i, l in Looks:
          if menuItem("&" & l, checked = look == i): look = i
        menuSeparator()
        if menuItem("&Names and Tab Order", checked = namesOn):
          namesOn = not namesOn
          settings["names"] = $namesOn
          discard saveSettings(SettingsName, settings)
          if namesOn:
            let n = unnamedCount()
            status = (if n == 0: "Every control has a name" else: $n & " controls have no name (red)") &
                     "; " & $pageStops.len & " stops of Tab, numbered"
        if menuItem("&Preview", "F5", checked = previewOn): previewOn = not previewOn
        let vs = views()
        if vs.len > 1:
          menuSeparator()
          let now = viewNow(vs)
          for i, v in vs:
            if menuItem(v.name.strip, checked = now == i): chooseView(v)
      menu "&Help":
        if menuItem("&About Retro Designer..."): aboutOpen = true
    toolbar:
      if toolButton(pxNew, "New"): whenSaved(newFile)
      if toolButton(pxOpen, "Open"): whenSaved(proc () = (dlgPath = ""; openDlg = true))
      if toolButton(pxSave, "Save", enabled = not readOnly and not inEditor): save()
      toolSeparator()
      if toolButton(pxUndo, "Undo", enabled = undos.len > 0): doUndo()
      if toolButton(pxRedo, "Redo", enabled = redos.len > 0): doRedo()
      toolSeparator()
      if toolButton(pxCut, "Cut", enabled = sel.len > 0):
        let t = copySel()
        if t.len > 0:
          putClipboardText(t)
          deleteSel()
      if toolButton(pxCopy, "Copy", enabled = sel.len > 0):
        let t = copySel()
        if t.len > 0: putClipboardText(t)
      if toolButton(pxPaste, "Paste"): pasteCode(getClipboardText())
      if toolButton(pxDelete, "Delete", enabled = sel.len > 0): deleteSel()
      toolSeparator()
      if toolButton("Row", "Put in a row (Ctrl+R)", enabled = sel.len > 0): wrapSel("row:")
      if toolButton("Group", "Put in a group (Ctrl+G)", enabled = sel.len > 0): wrapSel("group \"Group\":")
      toolSeparator()
      if toolButton("Preview", "The window as it will be (F5)", down = previewOn): previewOn = not previewOn
      if toolButton("Edit Code", "Your editor at this control's code (Enter)", enabled = sel.len > 0):
        eventCode(sel[0])
    let sl = if sel.len > 0 and sel[0].line > 0: sel[0].name & "  line " & $sel[0].line else: ""
    statusbar(status, sl,
              (if filePath.len > 0: filePath.extractFilename else: "Untitled") & (if dirty: " *" else: ""))
    if previewOn:
      let pg = page()
      if pg != nil:
        row:
          label "Preview: " & pg.title & " -- its controls work, its code does not run"
          spring()
          label "Look:"
          combo(Looks, look, w = dp(160))
          if button("&Close Preview"): previewOn = false
        scrollPanel(-1):
          let margin = dp(28)
          let whole = place(dp(pg.w) + 2 * margin, dp(pg.h) + 2 * margin + dp(20), fill = false)
          fill(whole, mixColor(ui.theme.face, ui.theme.shadow, 0.35))
          let r = rect(whole.x + margin, whole.y + margin + dp(20), dp(pg.w), dp(pg.h))
          frameAround(r, pg.title)
          ev.focus = nil
          applyLook(look, proc () = ev.drawPage(pg, r, live = true))
    else:
      split(leftW, -1):
        widgetBoxPane()
      do:
        split(midW, -1):
          row([0, -1, 0, 0]):
            label "&Page:"
            if design.pages.len > 0:
              let vs = views()
              var k = viewNow(vs)
              let before = k
              combo(vs.mapIt(it.name), k)
              if k != before and k >= 0: chooseView(vs[k])
            else: label "(none)"
            label "Look:"
            combo(Looks, look, w = dp(130))
          scrollPanel(-1):
            surface()
        do:
          vsplit(treeH, -1):
            treePane()
          do:
            tabs(rightTab, ["Properties", "Events", "Variables", "Motion", "Colors"]):
              case rightTab
              of 0: propertiesPane()
              of 1: eventsPane()
              of 2: variablesPane()
              of 3: motionPane()
              else: colorsPane()
    # (the designer's keys: after the panes, which take theirs first)
    if not (openDlg or saveDlg or askSave or settingsOpen or aboutOpen or nameAsk): keys()
    # the dialogs
    if fileDialog(openDlg, dlgPath, fmOpen, ["Nim Files (*.nim)", "All Files (*.*)"], "Open"):
      openFile(dlgPath)
    if fileDialog(saveDlg, dlgPath, fmSave, ["Nim Files (*.nim)", "All Files (*.*)"], "Save As"):
      saveAs(dlgPath)
    dialog(askSave, "Retro Designer", 380):
      label "Save the changes to " & (if filePath.len > 0: filePath.extractFilename else: "Untitled") & "?"
      case buttonRow(["&Save", "Do&n't Save", "Cancel"])
      of 1:
        askSave = false
        let f = afterSave
        afterSave = nil
        save(f)
      of 2:
        askSave = false
        dirty = false
        let f = afterSave
        afterSave = nil
        if f != nil: f()
      of 3:
        askSave = false
        afterSave = nil
      else: discard
    dialog(nameAsk, "Name It", 420):
      label "The name screen readers and drivers know it by:"
      edit nameText
      label("Written before it as accessName \"...\" (a label just before it names it too).",
            color = ui.theme.gray)
      case buttonRow(["OK", "Cancel"])
      of 1:
        nameAsk = false
        nameIt(nameFor, nameText)
      of 2: nameAsk = false
      else: discard
    dialog(settingsOpen, "Settings", 480):
      label "Your &editor ({file} and {line} are put in; empty: found by itself):"
      edit editorCmd
      label "Now: " & (if editorCmd.len > 0: editorCmd else: defaultEditor())
      case buttonRow(["OK", "Cancel"])
      of 1:
        settings["editor"] = editorCmd
        discard saveSettings(SettingsName, settings)
        settingsOpen = false
      of 2:
        editorCmd = settings.getOrDefault("editor")
        settingsOpen = false
      else: discard
    aboutBox(aboutOpen, "Retro Designer", RetroVersion,
             ["The visual designer of Retro Nim UI: your .nim file drawn as its windows, " &
              "changed by dragging and setting properties, written back as Nim.",
              "Developed by Sultan Al Isaiee (@foxoman) -- www.foxoman.net",
              "MIT licence"], glyph = pxWindow)
  hold.release()
  settings["leftW"] = $leftW
  settings["midW"] = $midW
  settings["treeH"] = $treeH
  discard saveSettings(SettingsName, settings)

when isMainModule and not defined(retroDesignerTest):   # (tests/test_designer includes it)
  try: main()
  finally: hold.release()             # (even when something went wrong)
