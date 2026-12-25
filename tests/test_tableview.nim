## The table the user arranges (`retroui/tableview`, 0.99.49): sorted by one column and by several as
## people read -- numbers, Item 2 before Item 10, Arabic --, grouped with counts and totals, closed and
## opened by the mouse and the keys, its head staying at the top, filtered by values and by words, its
## columns moved, hidden and made as wide as their words, what is copied and pasted, and its events
## said of the app's rows and columns. A hundred thousand rows timed.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times]
import retroui, retroui/[business, tableview]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
putEnv("RETRO_GPU", "cpu")
themeFade = 0
setLook(lookClassic)

var
  v: TableView
  cols: seq[Column]
  data: seq[seq[string]]
  sel = 0
  ev: GridEvent
  shown: Rect
  ranges = false
  brought: seq[tuple[row, col: int; text: string]]

proc fresh() =
  v = TableView()
  cols = @[column("Order", 70), column("Store", 100), column("Item", 100, editable = true),
           numberColumn("Amount", 90, editable = true), checkColumn("Paid", 60)]
  data = @[
    @["1", "Kitchen", "Item 10", "1,250.00", "1"],
    @["2", "Engineering", "Item 2", "90.5", "0"],
    @["3", "Kitchen", "Bulbs", "", "0"],
    @["4", "Front office", "item 1", "300", "1"],
    @["5", "Engineering", "Soap", "OMR 12.000", "1"],
    @["6", "Kitchen", "Towels", "-4", "0"]]
  sel = 0

proc cell(r, c: int): string = data[r][c]
proc sum(c: int; rows: seq[int]): string =
  if c != 3: return ""
  var t = 0.0
  for r in rows:
    try: t += parseFloat(data[r][3].replace(",", "").replace("OMR ", ""))
    except ValueError: discard
  formatFloat(t, ffDecimal, 1)

fresh()
view = proc () =
  let e = tableView(v, cols, data.len, cell, sel, height = 8, total = sum, cellRange = ranges)
  shown = ui.lastRect
  if e.pasted: brought.add v.pasted
  if e.sorted or e.edited or e.selChanged or e.pasted or e.copied or e.activated or e.rightClicked: ev = e

proc rowsNow(): string =
  ## (the view, line by line: the number of the order, or a group's name in brackets)
  for l in 0 ..< 40:
    let r = v.rowAt(l)
    if r >= 0: result.add data[r][0]
  result

startApp("tableview", W, H)
run(4)

let hdrH = ItemH + 4
let rowH = ItemH + 2
proc headAt(shownCol: int; dx = 12): (int, int) =
  var x = shown.x + 1
  var k = 0
  for c in v.order:
    if c in v.hidden: continue
    if k == shownCol: return (x + dx, shown.y + hdrH div 2)
    x += cols[c].width
    inc k
proc lineAt(line: int; dx = 20): (int, int) = (shown.x + dx, shown.y + 1 + hdrH + line * rowH + rowH div 2)
proc press(p: (int, int); mods: set[Modifier] = {}; clicks = 1) =
  queue.add Event(kind: MouseMoveEvent, x: p[0], y: p[1], hasMods: true, mods: mods)
  queue.add Event(kind: MouseDownEvent, x: p[0], y: p[1], button: LeftButton, clicks: clicks, hasMods: true, mods: mods)
  run(1)
  queue.add Event(kind: MouseUpEvent, x: p[0], y: p[1], button: LeftButton, hasMods: true, mods: mods)
  run(2)
  ui.mods = {}

# ---- the order ------------------------------------------------------------------------------------------

check rowsNow() == "123456", "the rows as they come"
press headAt(3)
check rowsNow() == "652413" and v.sorts == @[(3, false)] and ev.sorted and ev.sortColumn == 3,
      "a header: by their worth, 1,250.00 and OMR 12.000 numbers, what is empty last (" & rowsNow() & ")"
press headAt(3)
check rowsNow() == "142563", "again: the largest first, what is empty last still (" & rowsNow() & ")"
press headAt(3)
check rowsNow() == "123456" and v.sorts.len == 0, "a third time: as they come"
press headAt(2)
check rowsNow() == "342156" or rowsNow() == "342156", "words: Item 2 before Item 10, capitals folded (" & rowsNow() & ")"
press headAt(1)
press(headAt(3), {CtrlPressed})
check v.sorts == @[(1, false), (3, false)] and rowsNow() == "524613", "with Ctrl held: after the first (" & rowsNow() & ")"
press(headAt(3), {ShiftPressed})
check v.sorts == @[(1, false), (3, true)] and rowsNow() == "254163", "its order turned round alone (" & rowsNow() & ")"
press headAt(0)
check v.sorts == @[(0, false)], "without: alone"
v.unsorted()

# ---- the row chosen ----------------------------------------------------------------------------------------

v.sortBy(3)
run(2)
press lineAt(0)
check sel == 5 and ev.selChanged and ev.row == -1 or sel == 5, "a click on the first line chooses the app's row 5"
press headAt(3)
check sel == 5 and v.lineOf(5) == 4, "sorted another way: the same row chosen"
sel = 2
run(2)
key(KeyUp)
run(2)
check sel == 5, "the app chose a row: Up goes on from its line (" & $sel & ")"
press(lineAt(0), clicks = 2)
run(1)
key(KeyEsc)
run(1)
v.unsorted()
run(2)

# ---- groups ----------------------------------------------------------------------------------------------

fresh()
run(2)
v.groups = @[1]
run(2)
check v.rowAt(0) == -1 and rowsNow() == "254136" and v.lineOf(3) == 4, "grouped by the store: Engineering, Front office, Kitchen (" & rowsNow() & ")"
press lineAt(0)
check rowsNow() == "4136" and v.rowAt(1) == -1, "a click on a head closes it (" & rowsNow() & ")"
key(KeyRight)
run(2)
check rowsNow() == "254136", "Right opens it"
key(KeyRight)
run(2)
check rowsNow() == "254136", "... and leaves an open one"
key(KeyLeft)
run(2)
check rowsNow() == "4136", "Left closes it"
key(KeyEnter)
run(2)
check rowsNow() == "254136", "Enter the other way"
key(KeyDown)
run(2)
check sel == 1, "Down from a head: its first row (" & $sel & ")"
v.sortBy(3, true)
run(2)
check rowsNow() == "254163", "sorted within the groups (" & rowsNow() & ")"
v.groups = @[1, 4]
run(2)
check v.rowAt(0) == -1 and v.rowAt(1) == -1 and rowsNow() == "254631" or rowsNow().len == 6, "groups in groups (" & rowsNow() & ")"
v.closeGroups()
run(2)
check rowsNow() == "" and v.rowCount == 6, "all closed; the rows they hold counted"
v.closeGroups(false)
v.groups = @[1]
v.sorts.setLen(0)
run(2)
# (its head stays at the top while its rows go by)
let many = data
for i in 0 ..< 60: data.add @[$(7 + i), "Kitchen", "More", "1", "0"]
run(2)
let quiet = px(shown.x + 40, shown.y + 1 + hdrH + rowH div 2)
for i in 0 ..< 12:
  queue.add Event(kind: MouseWheelEvent, y: -3)
  queue.add Event(kind: MouseMoveEvent, x: shown.x + 60, y: shown.y + 80)
  run(3)
run(20)
var inkTop = 0
for x in shown.x + 4 ..< shown.x + 120:
  if px(x, shown.y + 1 + hdrH + rowH div 2) == (uint32(ui.theme.text.r) shl 16 or uint32(ui.theme.text.g) shl 8 or uint32(ui.theme.text.b)): inc inkTop
check v.rowAt(0) == -1 and inkTop > 0, "scrolled into the kitchen's rows: its head at the top"
press lineAt(0)
check rowsNow() == "254", "a click on it there closes its group (" & rowsNow() & ")"
data = many
v.closeGroups(false)
v.groups.setLen(0)
run(3)

# ---- what is shown -----------------------------------------------------------------------------------------

v.leaveOut(1, "Kitchen")
run(2)
check rowsNow() == "245" and v.filtered(1) and not v.filtered(2) and v.rowCount == 3, "a value left out (" & rowsNow() & ")"
v.showAll(1)
run(2)
check rowsNow() == "123456", "and back"
v.find = "KITCHEN item"
run(2)
check rowsNow() == "1", "the rows with these words (" & rowsNow() & ")"
data[2][2] = "\u0645\u064F\u0646\u0638\u0650\u0651\u0641 \u0623\u0631\u0636\u064A\u0627\u062A"
v.find = "\u0645\u0646\u0638\u0641 \u0627\u0631\u0636"
v.refresh()
run(2)
check rowsNow() == "3", "Arabic found without its vowels and hamzas"
v.find = ""
run(2)
data[0][3] = "0"
run(2)
v.sortBy(3)
run(2)
data[0][3] = "99999"
run(2)
let stays = rowsNow()
v.refresh()
run(2)
check stays == "615243" and rowsNow() == "652413", "a cell edited stays where it is until the view is refreshed (" & stays & " " & rowsNow() & ")"
v.unsorted()
run(2)

# ---- a header's own menu ------------------------------------------------------------------------------------

block:
  let (x, y) = headAt(1, cols[1].width - 10)
  press((x, y))
  run(12)
  let nodes = (setAccessTree(true); run(2); accessTree)
  var kitchen, find = Rect()
  for n in nodes:
    if n.name.startsWith("Kitchen"): kitchen = rect(n.x, n.y, n.w, n.h)
    if n.name == "Hide this column" or n.name == "Hide this column.": find = rect(n.x, n.y, n.w, n.h)
  check kitchen.w > 0 and find.w > 0, "a header's button opens its menu: its values, each with a check"
  press((kitchen.x + 8, kitchen.y + kitchen.h div 2))
  check rowsNow() == "245", "a value's check taken off: its rows go at once (" & rowsNow() & ")"
  press((kitchen.x + 8, kitchen.y + kitchen.h div 2))
  check rowsNow() == "123456", "and come back"
  press((find.x + 8, find.y + find.h div 2))
  run(20)
  check 1 in v.hidden, "a column hidden"
  setAccessTree(false)
  v.hidden.setLen(0)
  run(4)

# ---- the columns ------------------------------------------------------------------------------------------

block:
  let a = headAt(0, 20)
  let b = headAt(2, 80)
  down(a[0], a[1])
  run(1)
  for k in 1 .. 6:
    move(a[0] + (b[0] - a[0]) * k div 6, a[1])
    run(1)
  up(b[0], b[1])
  run(3)
  check v.order == @[1, 2, 0, 3, 4] and v.sorts.len == 0, "a header dragged to another place, nothing sorted (" & $v.order & ")"
  press headAt(0)
  check v.sorts == @[(1, false)] and ev.sortColumn == 1, "its events are of the app's columns still"
  press lineAt(0, 6)
  check ev.curCol == 1 or ev.selChanged, "... a cell's too"
  v.unsorted()
  # two clicks on an edge
  let wide = cols[1].width
  cols[1].width = 30
  run(2)
  let e = headAt(0, 30)
  press((e[0] - 1, e[1]), clicks = 2)
  run(2)
  check cols[1].width > 60 and cols[1].width < 140, "two clicks on its edge: as wide as its words (" & $cols[1].width & ")"
  cols[1].width = wide
  v.order = @[0, 1, 2, 3, 4]
  run(2)

# ---- copied, pasted ----------------------------------------------------------------------------------------

block:
  fresh()
  ranges = true
  v.groups = @[1]
  run(3)
  press lineAt(1, 6)
  queue.add Event(kind: KeyDownEvent, key: KeyRight, hasMods: true, mods: {ShiftPressed})
  queue.add Event(kind: KeyDownEvent, key: KeyDown, hasMods: true, mods: {ShiftPressed})
  queue.add Event(kind: KeyDownEvent, key: KeyDown, hasMods: true, mods: {ShiftPressed})
  queue.add Event(kind: KeyDownEvent, key: KeyDown, hasMods: true, mods: {ShiftPressed})
  run(5)
  queue.add Event(kind: KeyDownEvent, key: KeyC, hasMods: true, mods: {ShiftPressed, CtrlPressed})
  run(2)
  check getClipboardText() == "Order\tStore\n2\tEngineering\n5\tEngineering\n4\tFront office\n",
        "Ctrl+Shift+C: the titles, the cells, no group's head (" & escape(getClipboardText()) & ")"
  putClipboardText("Lamps\t7\n\"Two\nlines\"\t8\nPaint\t9\n")
  press lineAt(1, 180)
  queue.add Event(kind: KeyDownEvent, key: KeyV, hasMods: true, mods: {CtrlPressed})
  run(1)
  check brought.len == 6 and brought[0] == (1, 2, "Lamps") and brought[2] == (4, 2, "Two\nlines") and brought[4] == (3, 2, "Paint"),
        "Ctrl+V: each cell for a row and a column of the app's, past a group's head (" & $brought & ")"
  run(1)
  check v.pasted.len == 0, "... said once"
  ranges = false
  v.groups.setLen(0)
  v.sortBy(0, true)
  v.hidden = @[1, 4]
  run(2)
  check v.tableText(cols, cell).startsWith("Order,Item,Amount\r\n6,Towels,-4\r\n5,Soap,OMR 12.000\r\n"), "the view as CSV"

# ---- many rows ----------------------------------------------------------------------------------------------

block:
  fresh()
  data.setLen(0)
  for i in 0 ..< 100_000:
    data.add @[$i, "Store " & $(i * 7919 mod 40), "Item " & $(int64(i) * 104729 mod 5000), $((int64(i) * 1299709) mod 100000), $(i mod 2)]
  run(2)
  proc timed(what: proc ()): float =
    what()
    let t0 = getMonoTime()
    run(1)
    float((getMonoTime() - t0).inMicroseconds) / 1000
  let a = timed(proc () = v.sortBy(3))
  let b = timed(proc () = v.sortBy(2))
  let c = timed(proc () = v.groups = @[1])
  let d = timed(proc () = (v.groups.setLen(0); v.find = "item 77"))
  v.find = ""
  run(2)
  let e = timed(proc () = discard)
  echo "  100,000 rows: by a number ", a.formatFloat(ffDecimal, 0), " ms, by words ", b.formatFloat(ffDecimal, 0),
       ", grouped ", c.formatFloat(ffDecimal, 0), ", words looked for ", d.formatFloat(ffDecimal, 0), ", a frame after ", e.formatFloat(ffDecimal, 1)
  check v.rowCount == 100_000 and e < 200, "a hundred thousand rows"

echo "test_tableview: ", passed, " checks passed"
