## A table the user arranges (0.99.49): a `grid` over your rows, sorted by one column or several,
## grouped, filtered and searched, its columns moved and hidden -- the rows themselves left as they are,
## in the order you keep them. What an event says is of your rows and your columns.
##
## .. code-block:: nim
##   var v: TableView                          # how it is arranged: keep it
##   var cols = @[column("Order", 90), column("Store", 120), numberColumn("Amount"), checkColumn("Paid")]
##   let ev = tableView(v, cols, orders.len, proc (r, c: int): string = orders[r][c], sel, height = -1,
##                      total = proc (c: int; rows: seq[int]): string =
##                        (if c == 2: sum(rows) else: ""))
##   if ev.edited: orders[ev.row][ev.col] = ev.text
##   searchBox(v.find)                         # the rows that have these words
##
## A click on a header sorts by it, another turns the order round, a third takes it away; with Ctrl or
## Shift held it comes after the others. The three lines at a header's end open its own menu: the order,
## the groups, the values that are shown, each with how many rows have it. A right click on a header (a
## finger held on it) lists the columns, to hide one and show it again. A header is dragged to another
## place, and two clicks on its edge make it as wide as its words. A group's head has its rows' count and
## `total`'s; a click, Enter, Left and Right close and open it, and it stays at the top while its rows
## go by.
##
## How the user has it is kept as a line of text (0.99.51), read back at the next start:
##
## .. code-block:: nim
##   if ordersView.len > 0: discard v.fromText(ordersView, cols)     # as it was left
##   ...
##   ordersView = v.toText(cols)                                     # with the app's settings, as it closes
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[algorithm, sets, tables, strutils, math, parseutils]
import core, widgets, business, extras, mobile, textfold, uirelays/coords
from charts import csvLine

type
  TableSort* = tuple[col: int; descending: bool]
    ## A column the rows are in the order of.
  TableView* = object
    ## How a `tableView` is arranged. Its public fields may be set, and kept with the app's settings;
    ## a column is its number in your `cols`.
    sorts*: seq[TableSort]       ## the columns the rows are in the order of, the first counting most
    groups*: seq[int]            ## the columns they are grouped by, the outermost group first
    hidden*: seq[int]            ## the columns not shown
    order*: seq[int]             ## the columns from left to right (empty: as they are)
    find*: string                ## only the rows that have all these words (letters folded: `textfold`)
    startClosed*: bool           ## groups start closed
    without: Table[int, HashSet[string]]   # (the values left out, column by column)
    turned: HashSet[string]                # (the groups not as `startClosed` says, by their path)
    edits: int
    stamp: uint64                          # (what the view below was made from)
    made: bool
    view: seq[int32]                       # (a row of yours, or -1 - the number of a group's head)
    heads: seq[int32]                      # (the innermost open head over each)
    bands: seq[GridBand]
    paths: seq[string]
    count: int
    totals: seq[string]
    shown: seq[int]                        # (the columns in view: yours)
    cols: seq[Column]
    cur, lastSel: int                      # (the line of the view chosen; `sel` as it was left)
    menuOpen: bool
    menuCol, menuWay: int
    menuGroup: bool
    menuAt: Rect
    search: string
    values: seq[tuple[text: string; n: int]]
    ticked: seq[bool]
    pasted*: seq[tuple[row, col: int; text: string]]
      ## (back, `cellRange`) the cells Ctrl+V brought, each for a row and a column of yours

const MostValues = 2000
  ## (a column's menu lists that many values at most: the search box finds the others)

proc touch(v: var TableView) = inc v.edits

proc refresh*(v: var TableView) =
  ## The rows changed: sorted, grouped and filtered again with the next frame (their number changing is
  ## seen by itself; a cell edited stays where it is until this).
  v.touch()

proc leaveOut*(v: var TableView; col: int; value: string; on = true) =
  ## Leaves the rows whose column `col` says `value` out of the view (`on` false: back in).
  if on: v.without.mgetOrPut(col, initHashSet[string]()).incl value
  elif v.without.hasKey(col):
    v.without[col].excl value
    if v.without[col].len == 0: v.without.del col
  v.touch()

proc showAll*(v: var TableView; col = -1) =
  ## Every value of `col` shown again (-1: of every column).
  if col < 0: v.without.clear() else: v.without.del col
  v.touch()

proc filtered*(v: TableView; col = -1): bool =
  ## Some values of `col` are left out (-1: of any column).
  if col < 0: v.without.len > 0 else: v.without.hasKey(col)

proc rowCount*(v: TableView): int = v.count
  ## How many of your rows the view shows (a closed group's too): "120 of 3,400".

proc rowAt*(v: TableView; line: int): int =
  ## Your row at line `line` of the view (`GridEvent.cells`' lines), -1 for a group's head.
  if line in 0 ..< v.view.len and v.view[line] >= 0: int(v.view[line]) else: -1

proc lineOf*(v: TableView; row: int): int =
  ## The view's line your row `row` is at, -1 when it is left out or in a closed group.
  for i, x in v.view:
    if x == int32(row): return i
  -1

proc closeGroups*(v: var TableView; closed = true) =
  ## Closes every group (or opens them).
  v.startClosed = closed
  v.turned.clear()
  v.touch()

# ---- kept as text (0.99.51) -------------------------------------------------------------------------------
#
# "order=Store,Order,Amount;width=120,90,80;sort=-Amount,Store;group=Store;left=Paid:no": a column by its title --
# columns added, moved or taken away in a later version of the app find their own --, by its number ("#3")
# where the title is empty or another's too.

proc put(s: var string; w: string) =
  ## (`w` with what parts the line, and what is no letter, as "%2C")
  for c in w:
    if c in {'%', ',', ';', ':', '=', '#', '-'} or c < ' ' or c == '\x7F': s.add "%" & toHex(ord(c), 2)
    else: s.add c

proc got(w: string): string =
  var i = 0
  while i < w.len:
    var v = 0
    if w[i] == '%' and i + 2 < w.len and parseHex(w, v, i + 1, 2) == 2:
      result.add char(v)
      i += 3
    else:
      result.add w[i]
      inc i

proc nameOf(cols: openArray[Column]; c: int): string =
  let t = cols[c].title
  var same = 0
  for x in cols:
    if x.title == t: inc same
  if t.len == 0 or same > 1: "#" & $c
  else:
    result.put t
    result

proc columnOf(cols: openArray[Column]; name: string): int =
  ## (-1: there is none now)
  if name.len > 1 and name[0] == '#':
    var n = -1
    return (if parseInt(name, n, 1) == name.len - 1 and n in 0 ..< cols.len: n else: -1)
  let t = got(name)
  for i, c in cols:
    if c.title == t: return i
  -1

proc toText*(v: TableView; cols: openArray[Column]): string =
  ## (0.99.51) How the user has the table, as one line of text to keep with the app's settings: the columns'
  ## places, widths and which are hidden, the order of the rows, the groups and which are closed, the values
  ## left out -- not what is searched for. `fromText` puts it back.
  template list(name: string; n: int; one: untyped) =
    if n > 0:
      if result.len > 0: result.add ';'
      result.add name & "="
      for i {.inject.} in 0 ..< n:
        if i > 0: result.add ','
        one
  var order: seq[int]
  for c in v.order:
    if c in 0 ..< cols.len and c notin order: order.add c
  for c in 0 ..< cols.len:
    if c notin order: order.add c
  list("order", order.len): result.add nameOf(cols, order[i])
  list("width", order.len): result.add $cols[order[i]].width
  var hidden: seq[int]
  for c in v.hidden:
    if c in 0 ..< cols.len: hidden.add c
  list("hidden", hidden.len): result.add nameOf(cols, hidden[i])
  var sorts: seq[TableSort]
  for s in v.sorts:
    if s.col in 0 ..< cols.len: sorts.add s
  list("sort", sorts.len): result.add (if sorts[i].descending: "-" else: "") & nameOf(cols, sorts[i].col)
  var groups: seq[int]
  for c in v.groups:
    if c in 0 ..< cols.len: groups.add c
  list("group", groups.len): result.add nameOf(cols, groups[i])
  if v.startClosed: result.add ";closed=1"
  if groups.len > 0 and v.turned.len in 1 .. 500:
    var paths: seq[string]
    for p in v.turned: paths.add p
    paths.sort()
    list("turned", paths.len): result.put paths[i]
  var left: seq[string]
  for c, values in v.without:
    if c notin 0 ..< cols.len: continue
    for x in values:
      var one = nameOf(cols, c) & ":"
      one.put x
      left.add one
  left.sort()
  list("left", min(left.len, 5000)): result.add left[i]

proc fromText*(v: var TableView; text: string; cols: var seq[Column]): bool =
  ## (0.99.51) Puts back what `toText` gave: the view, and the widths in `cols`. A column that is no longer
  ## there is left out, a new one comes last. False, and nothing changed, for a text that is none of
  ## `toText`'s (an empty one).
  var n = v
  n.sorts.setLen(0)
  n.groups.setLen(0)
  n.hidden.setLen(0)
  n.order.setLen(0)
  n.without.clear()
  n.turned.clear()
  n.startClosed = false
  var places: seq[int]                      # (the columns as the text has them, -1 one that is gone)
  var widths = newSeq[int](cols.len)
  for part in text.split(';'):
    let e = part.find('=')
    if e < 1: return false
    let items = part[e + 1 .. ^1].split(',')
    case part[0 ..< e]
    of "order":
      for x in items:
        let c = columnOf(cols, x)
        places.add c
        if c >= 0 and c notin n.order: n.order.add c
      result = true
    of "width":
      for i, x in items:
        var w = 0
        if i < places.len and places[i] >= 0 and parseInt(x, w) == x.len and w in 1 .. 100_000: widths[places[i]] = w
    of "hidden":
      for x in items:
        let c = columnOf(cols, x)
        if c >= 0 and c notin n.hidden: n.hidden.add c
    of "sort":
      for x in items:
        let down = x.len > 0 and x[0] == '-'
        let c = columnOf(cols, if down: x[1 .. ^1] else: x)
        if c >= 0: n.sorts.add (c, down)
    of "group":
      for x in items:
        let c = columnOf(cols, x)
        if c >= 0 and c notin n.groups: n.groups.add c
    of "closed": n.startClosed = items[0] == "1"
    of "turned":
      for x in items: n.turned.incl got(x)
    of "left":
      for x in items:
        let k = x.find(':')
        let c = if k > 0: columnOf(cols, x[0 ..< k]) else: -1
        if c >= 0: n.without.mgetOrPut(c, initHashSet[string]()).incl got(x[k + 1 .. ^1])
    else: discard                           # (a later version's)
  if not result: return
  v = n
  for i, w in widths:
    if w > 0: cols[i].width = w
  v.touch()

proc numberIn(s: string; x: var float): bool =
  ## (a number as cells show one: 1,234.50, -3, 12%, $ 40, 1.250 OMR; the Arabic digits)
  var t = newStringOfCap(s.len)
  var i = 0
  var seen = false
  while i < s.len:
    let c = s[i]
    case c
    of '0' .. '9':
      t.add c
      seen = true
    of '.': t.add c
    of '-':
      if seen: return false              # (2026-12-24: a date, not a number)
      t.add c
    of ',', ' ', '%', '$', '+': discard
    of '\xD9':
      if i + 1 < s.len and s[i + 1] in {'\xA0' .. '\xA9'}:
        t.add char(ord('0') + ord(s[i + 1]) - 0xA0)
        seen = true
        inc i
      elif i + 1 < s.len and s[i + 1] == '\xAB':
        t.add '.'
        inc i
      else: return false
    of 'A' .. 'Z':
      # (a currency's three letters, before or after)
      if i + 2 < s.len and s[i + 1] in {'A' .. 'Z'} and s[i + 2] in {'A' .. 'Z'} and
         (i + 3 == s.len or s[i + 3] == ' ') and (i == 0 or s[i - 1] == ' '): i += 2
      else: return false
    else: return false
    inc i
  seen and parseFloat(t, x) == t.len

proc cmpWords(a, b: string): int =
  ## (as people read them: Item 2 before Item 10)
  var i, j = 0
  while i < a.len and j < b.len:
    if a[i] in {'0' .. '9'} and b[j] in {'0' .. '9'}:
      var x, y = i
      while x < a.len and a[x] == '0': inc x
      y = j
      while y < b.len and b[y] == '0': inc y
      var p = x
      while p < a.len and a[p] in {'0' .. '9'}: inc p
      var q = y
      while q < b.len and b[q] in {'0' .. '9'}: inc q
      if p - x != q - y: return cmp(p - x, q - y)
      for k in 0 ..< p - x:
        if a[x + k] != b[y + k]: return cmp(a[x + k], b[y + k])
      i = p
      j = q
    else:
      if a[i] != b[j]: return cmp(a[i], b[j])
      inc i
      inc j
  cmp(a.len - i, b.len - j)

type Key = object
  descending, isNum: bool
  nums: seq[float]
  words: seq[string]

proc keyOf(rows: seq[int32]; col: int; descending: bool; cell: proc (row, col: int): string;
           value: proc (row, col: int): float): Key =
  ## (a column's cells read once, as numbers when every one that says something is one)
  result = Key(descending: descending, isNum: true)
  result.nums = newSeq[float](rows.len)
  if value != nil:
    var none = true
    for i, r in rows:
      let x = value(int(r), col)
      result.nums[i] = x
      if not x.isNaN: none = false
    if not none: return
  for i, r in rows:
    let s = cell(int(r), col)
    var x = 0.0
    if s.len == 0: result.nums[i] = NaN
    elif numberIn(s, x): result.nums[i] = x
    else:
      result.isNum = false
      break
  if not result.isNum:
    result.nums = @[]
    result.words = newSeq[string](rows.len)
    for i, r in rows: result.words[i] = foldedText(cell(int(r), col))

proc order(k: Key; a, b: int32): int =
  ## (what says nothing last, whichever way the order goes)
  if k.isNum:
    let x = k.nums[a]
    let y = k.nums[b]
    if x.isNaN or y.isNaN: return ord(x.isNaN) - ord(y.isNaN)
    result = cmp(x, y)
  else:
    if k.words[a].len == 0 or k.words[b].len == 0: return ord(k.words[a].len == 0) - ord(k.words[b].len == 0)
    result = cmpWords(k.words[a], k.words[b])
  if k.descending: result = -result

proc has(v: TableView; words: seq[string]; cols: seq[Column]; row: int; cell: proc (row, col: int): string): bool =
  for w in words:
    var here = false
    for c in 0 ..< cols.len:
      if c notin v.hidden and foldedHas(cell(row, c), w):
        here = true
        break
    if not here: return false
  true

proc isShown(v: TableView; row: int; cell: proc (row, col: int): string; but = -1): bool =
  ## (none of its values left out -- of the columns but `but`)
  for col, gone in v.without:
    if col != but and cell(row, col) in gone: return false
  true

proc arrange(v: var TableView; cols: seq[Column]; rows: int; cell: proc (row, col: int): string;
             value: proc (row, col: int): float; total: proc (col: int; rows: seq[int]): string) =
  ## The view made again: filtered, sorted, its groups' heads put in.
  let was = v.rowAt(v.cur)
  var words: seq[string]
  for w in splitWhitespace(foldedText(v.find)): words.add w
  var kept: seq[int32]
  for r in 0 ..< rows:
    if (v.without.len == 0 or v.isShown(r, cell)) and (words.len == 0 or v.has(words, cols, r, cell)):
      kept.add int32(r)
  v.count = kept.len
  var keys: seq[Key]
  var groups: seq[int]
  for g in v.groups:
    if g in 0 ..< cols.len and g notin groups: groups.add g
  for g in groups:
    var down = false
    for s in v.sorts:
      if s.col == g: down = s.descending
    keys.add keyOf(kept, g, down, cell, value)
  for s in v.sorts:
    if s.col in 0 ..< cols.len and s.col notin groups: keys.add keyOf(kept, s.col, s.descending, cell, value)
  var at = newSeq[int32](kept.len)
  for i in 0 ..< at.len: at[i] = int32(i)
  if keys.len > 0:
    # (rows equal in every column keep the order they have in yours)
    at.sort(proc (a, b: int32): int =
      for k in keys:
        let c = order(k, a, b)
        if c != 0: return c
      cmp(a, b))
  v.view.setLen(0)
  v.heads.setLen(0)
  v.bands.setLen(0)
  v.paths.setLen(0)
  proc sumsOf(a, b: int): seq[string] =
    if total == nil: return
    var l = newSeq[int](b - a)
    for i in a ..< b: l[i - a] = int(kept[at[i]])
    result.setLen(cols.len)
    for c in 0 ..< cols.len: result[c] = total(c, l)
  v.totals = sumsOf(0, at.len)
  if groups.len == 0:
    v.view.setLen(at.len)
    for i, a in at: v.view[i] = kept[a]
  else:
    proc put(v: var TableView; a, b, level: int; path: string; over: int32) =
      var i = a
      while i < b:
        let said = cell(int(kept[at[i]]), groups[level])
        var j = i + 1
        while j < b and cell(int(kept[at[j]]), groups[level]) == said: inc j
        let here = path & "\x1F" & said
        let shut = v.startClosed != (here in v.turned)
        let c = cols[groups[level]]
        v.bands.add GridBand(title: (if c.kind == ckCheck: tr(c.title) & ": " & tr(if isChecked(said): "Yes" else: "No") else: said),
                             level: level, count: j - i, closed: shut, totals: sumsOf(i, j))
        v.paths.add here
        let line = int32(v.view.len)
        v.view.add int32(-v.bands.len)
        v.heads.add over
        if not shut:
          if level < groups.high: put(v, i, j, level + 1, here, line)
          else:
            for k in i ..< j:
              v.view.add kept[at[k]]
              v.heads.add line
        i = j
    put(v, 0, at.len, 0, "", -1)
  if was >= 0:
    let l = v.lineOf(was)
    if l >= 0: v.cur = l
  v.cur = min(v.cur, v.view.len - 1)

proc stampOf(v: TableView; cols: seq[Column]; rows: int): uint64 =
  ## (what the view is made from, but for the cells)
  var h = 0xcbf29ce484222325'u64
  template mix(x: uint64) = h = (h xor x) * 0x100000001B3'u64
  mix uint64(rows)
  mix uint64(cols.len)
  mix uint64(v.edits)
  mix uint64(ord(v.startClosed))
  for s in v.sorts: mix uint64(s.col * 2 + ord(s.descending) + 1)
  mix 0xFFFF'u64
  for g in v.groups: mix uint64(g + 1)
  mix 0xFFFF'u64
  for g in v.hidden: mix uint64(g + 1)
  for c in v.find: mix uint64(ord(c))
  h

proc sortBy*(v: var TableView; col: int; descending = false; also = false) =
  ## The rows in the order of column `col`; `also`: after the columns they are sorted by already.
  if not also: v.sorts.setLen(0)
  for s in v.sorts.mitems:
    if s.col == col:
      s.descending = descending
      return
  v.sorts.add (col, descending)

proc unsorted*(v: var TableView; col = -1) =
  ## No longer in the order of `col` (-1: of any column: the rows as you keep them).
  if col < 0: v.sorts.setLen(0)
  else:
    for i in countdown(v.sorts.high, 0):
      if v.sorts[i].col == col: v.sorts.delete(i)

proc headClick(v: var TableView; col: int; also: bool) =
  ## (up, down, none; alone, or after the others)
  var way = 0
  for s in v.sorts:
    if s.col == col: way = (if s.descending: 2 else: 1)
  if not also and v.sorts.len > 1: way = 0
  case way
  of 0: v.sortBy(col, false, also)
  of 1: v.sortBy(col, true, also)
  else: v.unsorted(col)

proc toggle(v: var TableView; band, how: int) =
  let shut = v.bands[band].closed
  if how == 1 and not shut or how == 2 and shut: return
  if v.paths[band] in v.turned: v.turned.excl v.paths[band] else: v.turned.incl v.paths[band]
  v.touch()

proc listValues(v: var TableView; cols: seq[Column]; rows: int; cell: proc (row, col: int): string) =
  ## (what the rows the other columns leave in say in `menuCol`, and how many each)
  var n: OrderedTable[string, int]
  for r in 0 ..< rows:
    if v.without.len > 0 and not v.isShown(r, cell, but = v.menuCol): continue
    inc n.mgetOrPut(cell(r, v.menuCol), 0)
  let q = foldedText(withWord(v.search))
  v.values.setLen(0)
  for s, k in n:
    if q.len == 0 or foldedHas(s, q): v.values.add (s, k)
  var isNum = true
  var x = 0.0
  for s in v.values:
    if s.text.len > 0 and not numberIn(s.text, x): isNum = false
  v.values.sort(proc (a, b: tuple[text: string; n: int]): int =
    if a.text.len == 0 or b.text.len == 0: return ord(a.text.len == 0) - ord(b.text.len == 0)
    if isNum:
      var p, q = 0.0
      discard numberIn(a.text, p)
      discard numberIn(b.text, q)
      cmp(p, q)
    else: cmpWords(foldedText(a.text), foldedText(b.text)))
  if v.values.len > MostValues: v.values.setLen(MostValues)

proc columnMenu(v: var TableView; cols: seq[Column]; rows: int; cell: proc (row, col: int): string;
                groups, filters: bool) =
  ## (a header's own menu)
  let c = v.menuCol
  if c notin 0 ..< cols.len:
    v.menuOpen = false
    return
  popover(v.menuOpen, v.menuAt, 290):
    label(cols[c].title, bold = true)
    v.menuWay = 0
    for s in v.sorts:
      if s.col == c: v.menuWay = (if s.descending: 2 else: 1)
    let number = cols[c].kind in {ckNumber, ckProgress}
    if segmented([tr("No order"), tr(if number: "1 to 9" else: "A to Z"), tr(if number: "9 to 1" else: "Z to A")], v.menuWay, w = available()):
      if v.menuWay == 0: v.unsorted(c)
      else: v.sortBy(c, v.menuWay == 2, also = v.sorts.len > 1)
    if groups:
      v.menuGroup = c in v.groups
      if checkbox("Group by this column", v.menuGroup):
        if v.menuGroup: v.groups.add c
        else: v.groups.delete(v.groups.find(c))
    if filters:
      if searchBox(v.search, "Find a value") or v.values.len == 0 and v.search.len == 0:
        v.listValues(cols, rows, cell)
      let gone = v.without.getOrDefault(c)
      v.ticked.setLen(v.values.len)
      var names = newSeq[string](v.values.len)
      for i, s in v.values:
        v.ticked[i] = s.text notin gone
        names[i] = (if s.text.len > 0: (if cols[c].kind == ckCheck: tr(if isChecked(s.text): "Yes" else: "No") else: s.text)
                    else: tr("(empty)")) & "  " & $s.n
      if checkList(names, v.ticked, rows = clamp(v.values.len, 3, 8)):
        for i, s in v.values:
          if v.ticked[i] != (s.text notin gone): v.leaveOut(c, s.text, not v.ticked[i])
      row([-1, -1]):
        if button("All"):
          if withWord(v.search).len == 0: v.showAll(c)
          else:
            for s in v.values: v.leaveOut(c, s.text, false)
        if button("None"):
          for s in v.values: v.leaveOut(c, s.text)
    if v.shown.len > 1 and button("Hide this column", w = available()):
      v.hidden.add c
      v.menuOpen = false

var
  tvNow: ptr TableView            # (the one being drawn: its procs capture nothing a frame)
  tvCell: proc (row, col: int): string
  tvStyle: proc (row, col: int): CellStyle
  tvIcon: proc (row: int): Icon
  tvEdit: proc (row, col: int): string

proc viewCell(line, col: int): string =
  let r = tvNow.view[line]
  if r >= 0: tvCell(int(r), tvNow.shown[col]) else: ""
proc viewStyle(line, col: int): CellStyle =
  let r = tvNow.view[line]
  if r >= 0: tvStyle(int(r), tvNow.shown[col]) else: CellStyle()
proc viewIcon(line: int): Icon =
  let r = tvNow.view[line]
  if r >= 0: tvIcon(int(r)) else: Icon()
proc viewEdit(line, col: int): string =
  let r = tvNow.view[line]
  if r >= 0: tvEdit(int(r), tvNow.shown[col]) else: ""
proc viewTotal(col: int): string =
  let c = tvNow.shown[col]
  if c < tvNow.totals.len: tvNow.totals[c] else: ""
proc viewBand(line: int): ptr GridBand =
  let r = tvNow.view[line]
  if r < 0: addr tvNow.bands[-1 - r] else: nil
proc viewHead(line: int): int =
  if tvNow.view[line] < 0: line else: int(tvNow.heads[line])
proc viewSort(col: int): int =
  for i, s in tvNow.sorts:
    if s.col == tvNow.shown[col]: return (if s.descending: -1 - i else: i + 1)
proc viewMark(col: int): bool = tvNow[].filtered(tvNow.shown[col])

proc tableView*(v: var TableView; cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
                sel: var int; height = 10; w = 0; enabled = true;
                total: proc (col: int; rows: seq[int]): string = nil;
                value: proc (row, col: int): float = nil; style: proc (row, col: int): CellStyle = nil;
                icon: proc (row: int): Icon = nil; editText: proc (row, col: int): string = nil;
                typeToEdit = true; tapActivates = false; rowHeaders = false; frozen = 0; cellRange = false;
                menus = true; groups = true; filters = true; moves = true): GridEvent {.discardable.} =
  ## A table of your `rows` the user sorts, groups, filters and searches: `cell(row, col)` gives a
  ## cell's text, `sel` is the row of yours that is chosen, and the event's `row` and `col` are yours
  ## too (`ev.row` -1 on a group's head), however the view is arranged (`v`). `cells` and `rightClicked`'s
  ## place are the view's: `v.rowAt(line)`.
  ##
  ## Sorted as people read: numbers by their worth -- 1,250.00, 12%, OMR 40, Arabic digits --, words with
  ## capitals and Arabic's vowels folded, Item 2 before Item 10, empty cells last. `value(row, col)`
  ## gives what to sort by when the text does not say it (a date written out; `NaN`: the text).
  ## `total(col, rows)`: a total for some of your rows, under all of them and beside each group's name.
  ## `menus`: a button at each header's end, with what `groups` and `filters` allow; `moves`: headers are
  ## dragged to other places. The rest as `grid`'s. (0.99.49)
  let n = cols.len
  let stamp = v.stampOf(cols, rows)
  if not v.made or stamp != v.stamp:
    v.arrange(cols, rows, cell, value, total)
    v.made = true
    v.stamp = stamp
  # the columns, in their places
  if v.order.len != n:
    var o: seq[int]
    for c in v.order:
      if c in 0 ..< n and c notin o: o.add c
    for c in 0 ..< n:
      if c notin o: o.add c
    v.order = o
  v.shown.setLen(0)
  for c in v.order:
    if c notin v.hidden: v.shown.add c
  if v.shown.len == 0 and n > 0:
    v.hidden.setLen(0)
    v.shown = v.order
  v.cols.setLen(v.shown.len)
  for i, c in v.shown: v.cols[i] = cols[c]
  # the row chosen: the app's, or a group's head the user is on
  if sel != v.lastSel or v.cur notin 0 ..< v.view.len:
    let l = v.lineOf(sel)
    if l >= 0: v.cur = l
    elif sel != v.lastSel: v.cur = -1
    v.lastSel = sel
  let before = (tvNow, tvCell, tvStyle, tvIcon, tvEdit)
  tvNow = addr v
  tvCell = cell
  tvStyle = style
  tvIcon = icon
  tvEdit = editText
  defer: (tvNow, tvCell, tvStyle, tvIcon, tvEdit) = before
  var extra = GridExtra(sortOf: viewSort, markOf: viewMark, menus: menus and (groups or filters))
  if v.bands.len > 0:
    extra.bandOf = viewBand
    extra.headOf = viewHead
  let line = v.cur
  result = gridWith(extra, v.cols, v.view.len, viewCell, v.cur, height, w, enabled,
                    (if icon != nil: viewIcon else: nil), typeToEdit, tapActivates,
                    (if style != nil: viewStyle else: nil), rowHeaders,
                    (if total != nil: viewTotal else: nil), (if editText != nil: viewEdit else: nil),
                    min(frozen, v.cols.len), cellRange)
  let whole = ui.lastRect
  let gridId = ui.lastId
  for i, c in v.shown: cols[c].width = v.cols[i].width
  # (what it says, of your rows and columns)
  v.pasted.setLen(0)
  if result.pasted:
    let cells = pastedCells(result.text)
    var at = result.row
    for r in cells:
      while at < v.view.len and v.view[at] < 0: inc at
      if at >= v.view.len: break
      for k, s in r:
        let c = result.col + k
        if c < v.shown.len and v.cols[c].editable: v.pasted.add (int(v.view[at]), v.shown[c], s)
      inc at
  if v.cur != line and v.cur in 0 ..< v.view.len and v.view[v.cur] >= 0:
    sel = int(v.view[v.cur])
    v.lastSel = sel
  elif v.cur != line: result.selChanged = false
  if result.row >= 0: result.row = v.rowAt(result.row)
  if result.hot >= 0: result.hot = v.rowAt(result.hot)
  if result.col in 0 ..< v.shown.len: result.col = v.shown[result.col]
  if result.curCol in 0 ..< v.shown.len: result.curCol = v.shown[result.curCol]
  if result.row < 0:
    result.activated = false
    result.edited = false
  if result.sorted:
    v.headClick(v.shown[result.sortColumn], extra.also)
    result.sortColumn = v.shown[result.sortColumn]
  if extra.movedFrom >= 0 and moves:
    let c = v.shown[extra.movedFrom]
    let there = v.shown[extra.movedTo]
    let a = v.order.find(c)
    v.order.delete(a)
    let b = v.order.find(there)
    v.order.insert(c, if extra.movedTo > extra.movedFrom: b + 1 else: b)
  if extra.bandHit in 0 ..< v.view.len and v.view[extra.bandHit] < 0:
    v.toggle(-1 - v.view[extra.bandHit], extra.bandSet)
  if v.edits != 0 and stamp != v.stampOf(cols, rows): ui.redraw = true
  if extra.menu >= 0:
    v.menuCol = v.shown[extra.menu]
    v.menuAt = extra.headRect
    v.menuOpen = true
    v.search.setLen(0)
    v.listValues(cols, rows, cell)
  if v.menuOpen: v.columnMenu(cols, rows, cell, groups, filters)
  # the columns' list: a right click on a header
  template key: untyped =
    keptText(gridId):
      "tableview-columns:" & $gridId
  if extra.headMenu >= 0: openPopupMenu(key, ui.mx, ui.my)
  popupMenu(key):
    for c in v.order:
      let on = c notin v.hidden
      if menuItem(tr(cols[c].title), checked = on, enabled = not on or v.shown.len > 1):
        if on: v.hidden.add c else: v.hidden.delete(v.hidden.find(c))
    if v.bands.len > 0:
      menuSeparator()
      if menuItem("Open every group"): v.closeGroups(false)
      if menuItem("Close every group"): v.closeGroups()
    if v.without.len > 0 or v.sorts.len > 0 or v.groups.len > 0:
      menuSeparator()
      if menuItem("Show every row", enabled = v.without.len > 0): v.showAll()
      if menuItem("As the rows come", enabled = v.sorts.len > 0 or v.groups.len > 0):
        v.sorts.setLen(0)
        v.groups.setLen(0)
  ui.lastRect = whole
  ui.lastId = gridId

proc tableText*(v: TableView; cols: openArray[Column]; cell: proc (row, col: int): string;
                sep = ','; header = true): string =
  ## What the view shows as CSV text (`sep` a tab: for a spreadsheet's clipboard): its columns in their
  ## places, its rows in their order, those of closed groups left out with the groups' heads.
  var line: seq[string]
  if header:
    for c in v.shown: line.add cols[c].title
    result = csvLine(line, sep) & "\r\n"
  for x in v.view:
    if x < 0: continue
    line.setLen(0)
    for c in v.shown: line.add cell(int(x), c)
    result.add csvLine(line, sep) & "\r\n"
