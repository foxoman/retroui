## The everyday calls (docs/everyday.md): a program that uses every one of them as the page writes it.
## It does not build when one of them changes; `tools/docscheck.py` holds the page to it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
when not defined(windows): putEnv("RETRO_NOTIFY", "off")
import retroui, retroui/[jobs, picture, systemall]
import harness

type Person = object
  name: string
  age: int

var
  frames = 0
  page, view, kind, sel, cityAt, tab: int
  pos = 200
  count = 3
  volume = 40
  hour = 9
  minute = 30
  price = 12.5
  name, pin, notes, query, city, mail, problem, path, treeSel: string
  paid, sound, bold: bool
  loading = false
  checked = @[true, false]
  day = today()
  ink = color(10, 20, 30)
  people = @[Person(name: "Ada", age: 36)]
  person = Person(name: "Ada", age: 36)
  open: array[9, bool]
  kidsOpen = true
  arranged: TableView
  nav = initPages("list")
  work: Job[int]
  cols = @[column("Name", 120), column("Age", 60)]
  photo = newBitmap(4, 4)
const
  cities = ["Sohar", "Muscat"]
  words = {"Hello": "\u0645\u0631\u062D\u0628\u0627"}

proc desktopPage() =
  menubar:
    menu "&File":
      if menuItem("&Open...", "Ctrl+O"): open[0] = true
      submenu "&Recent":
        discard menuItem("a.txt")
      menuSeparator()
      if menuItem("E&xit"): quitApp()
  toolbar:
    if toolButton("Bold", checked = bold): bold = not bold
  if hotkeyPressed("Ctrl+S"): toast "Saved"
  tabs page, ["One", "Two"]:
    row([120, -1, -2]):
      label "Name:"
      edit name
      edit(pin, password = true)
    row([200, -1]):
      col: label "A column"
      col: label "Another"
    row:
      col(200): paragraph "Some long words that wrap when there is no room for them in one line."
      heading "Title"
      spring()
      space(12)
      if button("&Save"): discard
      if button("OK", isDefault = true): discard
    form 90:
      field "&City:": discard comboEdit(city, cities)
      field "Ci&ty:": discard autocomplete(city, cities)
      field "Co&unt:": discard intEdit(count)
      field "&Price:": discard numberEdit(price)
      field "Spi&n:": discard spin(count, 0, 99)
      field "&Volume:": discard slider(volume, 0, 100)
      field "&Day:": discard datePicker(day)
      field "T&ime:": discard timePicker(hour, minute)
      field "In&k:": discard colorPicker(ink)
    discard inputField("E-mail", mail, error = problem)
    discard searchBox(query)
    discard editArea(notes, lines = 6)
  adaptive(260):
    group "Group":
      checkbox("&Paid", paid)
      toggle("S&ound", sound)
      radio("&Cash", kind, 0)
      discard segmented(["Day", "Week"], view)
    card "Card":
      discard combo(cities, cityAt)
      discard listbox(cities, sel, rows = 3)
      discard checkList(cities, checked, rows = 3)
  split(pos, 160, 60, 80):
    panel(150):
      discard link("Open the page")
      badge(3)
      pill("Paid")
      statusPill("Ready", stGood)
      discard picture("no-such.jpg", w = 40)
      label keptText(count, $count & " files")
      for i in 0 .. 1:
        withId(i): discard button("Row")
      contextMenu: discard menuItem("&Copy")
  do:
    panel:
      discard gridOf(people, sel, height = 4)
      discard grid(cols, 2, proc (row, col: int): string = "x", sel, height = 3)
      if ui.rpressed: openPieMenu("tools")
      discard pieMenu("tools", ["Brush", "Fill"])
      discard tableView(arranged, cols, 2, proc (row, col: int): string = "x", sel, height = 3)
      tree treeSel, 4:
        branch "Folder", kidsOpen:
          discard leaf("File")
  discard formOf(person)
  discard chart("Sales", chBar, ["Jan", "Feb"], [series("2026", [1.0, 2.0])], height = 80)
  let r = canvas(dp(200), 80)
  fill(r, color(255, 255, 255))
  box(r, color(0, 0, 0))
  line(r.x, r.y, r.x + 9, r.y + 9, color(0, 0, 0))
  roundRect(rect(r.x + 20, r.y + 4, 30, 20), 6, color(0, 90, 200))
  disc(float(r.x + 70), float(r.y + 14), 8, color(0, 90, 200))
  text(r.x + 90, r.y + 4, "Hi", color(0, 0, 0))
  drawBitmap(rect(r.x + 120, r.y + 4, 16, 16), photo)
  progress(0.4)
  spinner()
  discard banner("You are offline", bkWarning)
  emptyState(nfInbox, "No mail", h = 60)
  statusbar("Ready", "3 files")

proc phonePage() =
  discard navBar("Title", back = "Back", action = "Edit")
  discard pullRefresh(loading)
  pageView(nav):
    case nav.page
    of "list":
      tableGroup "Account":
        if tableRow("Notes"): nav.push("note")
        discard tableSwitch("Sound", sound)
      discard swipeRow("Note", ["Delete"])
    else: label "A note"
  discard bottomNav([(nfHome, "Home"), (nfCog, "Settings")], tab)

proc boxes() =
  dialog(open[0], "Title", 320):
    discard appearanceSettings()
  discard msgBox(open[1], "Title", "Delete it?", ["&Delete", "Cancel"])
  discard inputBox(open[2], "Rename", "New name:", name)
  discard filePicker(open[3], path)
  discard progressBox(open[4], "Copying", "a.txt", 0.5)
  aboutBox(open[5], "Ledger", "2.0")
  bottomSheet(open[6], "Filter"): label "By name"
  discard actionSheet(open[7], "Photo", ["Take", "Choose"])
  discard alertBox(open[8], "Sure?")

putEnv("RETRO_TEST", "1")
fakeDriver()                            # (no window: the 32-bit run has no screen)
app "Everyday", 900, 900:
  if frames == 0:
    setTitle("Everyday calls")
    work = job(proc (): int = 42)
    let s = loadSettings("retro-everyday-test")
    doAssert s.len >= 0
  if frames mod 2 == 0: desktopPage()
  else: phonePage()
  # (each box alone, a few frames each)
  let b = frames div 4
  if frames mod 4 == 0:
    for o in open.mitems: o = false
    if b < open.len: open[b] = true
  boxes()
  discard isCompact()
  discard closeGuard(false, "a.txt")
  inc frames
  wakeIn(1)
  if frames > 44: quitApp()

doAssert frames > 40, $frames
doAssert work.done and work.value == 42
echo "everyday: every call on the page, on a desktop and a phone ok"

block others:
  # (called, or known by their shape: what would open a browser, or leave the program)
  doAssert compiles(openUrl("https://example.com")) and compiles(openFile("a.txt"))
  doAssert compiles(notify("a", "b")) and compiles(share(text = "a")) and compiles(haptic())
  doAssert compiles(systemHas(sfShare)) and compiles(systemAllowed(spCamera)) and compiles(askSystem(spCamera))
  doAssert compiles((var j = fetch("https://example.com"); j.done))
  doAssert compiles(setLook(lookGlass)) and compiles(saveSettings("x", loadSettings("x")))
  doAssert compiles(putClipboardText("a")) and compiles(getClipboardText())
  setUiLanguage("ar", @words)
  doAssert tr("Hello") == words[0][1]
  setUiLanguage("en")
echo "everyday: the system's, a language's ok"
