## A Notepad in the manner of Windows 3.1: open and save files, cut, copy,
## paste, select all, the time and date (F5), find (Ctrl+F, F3), print to a
## PDF (Ctrl+P), a status bar and a "Save changes?" box on exit -- a flow
## (`retroui/flowkit`'s `keepChanges`): an untitled text goes to Save As, then
## the app goes on to what was asked.
## nim c -r examples/notepad.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
from retroui/system import sharedIn
import retroui
import retroui/[report, flowkit]

var
  text = "Welcome to Retro Notepad.\n\nOpen a text file with File > Open, or type here.\n"
  saved = text
  path = ""
  showAbout = false
  openDlg = false
  saveDlg = false
  pdfDlg = false
  picked = ""
  status = ""
  finder = FindState()

proc docName(): string = (if path.len > 0: path.extractFilename else: "(Untitled)")

var
  shown: tuple[path: string; lines, bytes: int] = ("\0", -1, -1)
  shownName, linesText, bytesText: string
    ## (what the title and the status bar say, made again only when it changes: a frame at rest
    ## makes no string)

var editorId: Id
  ## The text area's id (from the frame before): its caret and selection
  ## live in `state(editorId)`.

proc editor(): Id = editorId

proc selection(): (int, int) =
  let st = state(editor())
  (min(st.caret, st.anchor), max(st.caret, st.anchor))

proc select(a, b: int) =
  var st = state(editor())
  st.anchor = clamp(a, 0, text.len)
  st.caret = clamp(b, 0, text.len)
  state(editor()) = st
  ui.focus = editor()
  ui.redraw = true

proc replaceSelection(s: string) =
  let (a, b) = selection()
  text = text[0 ..< a] & s & text[b .. ^1]
  select(a + s.len, a + s.len)

proc saveTo(p: string): bool =
  try:
    writeWhole(p, text)
    path = p
    saved = text
    status = "Saved " & p.extractFilename
    true
  except IOError, OSError:
    status = "Could not save " & p
    false

proc save(): bool =
  if path.len == 0:
    saveDlg = true
    false
  else: saveTo(path)

template savedNow(): bool =
  ## (in a flow: saved to its file, or to one picked in Save As; false when none was)
  (block:
    var p = path
    if p.len == 0: p = pickFile(fmSave, ["*.txt"], "Save As")
    p.len > 0 and saveTo(p))

proc leave() =
  ## Exit, the close box: the changes saved or left first -- Cancel stays.
  if flowRunning("exit"): return
  discard flow("exit"):
    if text != saved and not keepChanges(docName(), savedNow()): return
    quitApp()

proc startNew() =
  ## File > New: the changes saved or left first.
  if flowRunning("new"): return
  discard flow("new"):
    if text != saved and not keepChanges(docName(), savedNow()): return
    text = ""
    saved = ""
    path = ""

proc printToPdf(p: string) =
  ## The text on A4 pages, in FreeMono, as a PDF.
  var dest = p
  if dest.splitFile.ext.toLowerAscii != ".pdf": dest &= ".pdf"
  try:
    var doc = newReport(docName(), page = A4)
    doc.footer("", "{page} / {pages}", "")
    for line in text.splitLines:
      if line.strip.len == 0: doc.space(6)
      else: doc.paragraph([span(line, mono = true)], size = 10)
    doc.savePdf(dest)
    status = "Printed to " & dest.extractFilename
  except CatchableError as e:
    status = "Could not print: " & e.msg

proc load(p: string) =
  try:
    text = readFile(p).replace("\r\n", "\n")
    saved = text
    path = p
    status = ""
    select(0, 0)
  except IOError, OSError:
    status = "Could not open " & p

proc findNext(backwards = false) =
  if finder.what.len == 0:
    finder.open = true
    return
  let (a, b) = selection()
  let at = findIn(text, finder.what, (if backwards: a else: b), finder.matchCase,
                  finder.wholeWord, backwards = backwards)
  if at < 0: status = "Cannot find \"" & finder.what & "\""
  else:
    status = ""
    select(at, at + finder.what.len)

app "Notepad", 620, 420:
  # (a text or a file shared from another app -- Android's share sheet: a
  # file opened; a text a document of its own, or put at the caret when
  # this one has changes)
  let came = sharedIn()
  if came.files.len > 0: load(came.files[0])
  elif came.text.len > 0:
    if text == saved:
      text = came.text
      saved = ""
      path = ""
      select(0, 0)
    else: replaceSelection(came.text)
  if shown.path != path:
    shown.path = path
    shownName = docName()
    setTitle("Notepad - " & shownName)
  if closeRequested() and text != saved:
    cancelClose()
    leave()

  menubar:
    menu "&File":
      if menuItem("&New"): startNew()
      if menuItem("&Open...", "Ctrl+O"): openDlg = true
      if menuItem("&Save", "Ctrl+S"): discard save()
      if menuItem("Save &As..."): saveDlg = true
      menuSeparator()
      if menuItem("&Print to PDF...", "Ctrl+P"):
        picked = (if path.len > 0: path.changeFileExt(".pdf") else: "Untitled.pdf")
        pdfDlg = true
      menuSeparator()
      if menuItem("E&xit"): leave()
    menu "&Edit":
      let (a, b) = selection()
      if menuItem("Cu&t", "Ctrl+X", enabled = b > a):
        putClipboardText(text[a ..< b])
        replaceSelection("")
      if menuItem("&Copy", "Ctrl+C", enabled = b > a): putClipboardText(text[a ..< b])
      if menuItem("&Paste", "Ctrl+V"): replaceSelection(getClipboardText())
      if menuItem("De&lete", "Del", enabled = b > a): replaceSelection("")
      menuSeparator()
      if menuItem("Select &All"): select(0, text.len)
      if menuItem("Time/&Date", "F5"): replaceSelection(now().format("HH:mm dd/MM/yyyy"))
    menu "&Search":
      if menuItem("&Find...", "Ctrl+F"): finder.open = true
      if menuItem("Find &Next", "F3"): findNext()
    menu "&Help":
      if menuItem("&About Notepad..."): showAbout = true

  # the keys of the menus that the text area does not handle itself
  if canInput() and not ui.keyUsed:
    let ctrl = CtrlPressed in ui.mods
    if ctrl and ui.key == KeyS:
      ui.keyUsed = true
      discard save()
    elif ctrl and ui.key == KeyO:
      ui.keyUsed = true
      openDlg = true
    elif ctrl and ui.key == KeyF:
      ui.keyUsed = true
      finder.open = true
    elif ui.key == KeyF3:
      ui.keyUsed = true
      findNext(ShiftPressed in ui.mods)
    elif ui.key == KeyF5:
      ui.keyUsed = true
      replaceSelection(now().format("HH:mm dd/MM/yyyy"))

  let lines = text.countLines
  if lines != shown.lines or text.len != shown.bytes:
    (shown.lines, shown.bytes) = (lines, text.len)
    linesText = $lines & " lines"
    bytesText = $text.len & " bytes"
  statusbar(if status.len > 0: status elif text == saved: "Saved" else: "Modified", linesText, bytesText)
  let fe = findBar(finder)
  if fe.next: findNext()
  if fe.prev: findNext(backwards = true)
  accessName(shownName)        # (what a screen reader calls the text: its file)
  editArea text, lines = -1
  editorId = ui.lastId

  if hotkeyPressed("Ctrl+O"): openDlg = true
  if hotkeyPressed("Ctrl+S"): discard save()
  if hotkeyPressed("Ctrl+P"):
    picked = (if path.len > 0: path.changeFileExt(".pdf") else: "Untitled.pdf")
    pdfDlg = true
  if filePicker(openDlg, picked, fmOpen, ["*.txt", "*.md", "*.nim", "*.ini", "*.csv", "*"],
                "Open"):
    load(picked)
  if filePicker(saveDlg, picked, fmSave, ["*.txt"], "Save As"):
    discard saveTo(picked)
  if filePicker(pdfDlg, picked, fmSave, ["*.pdf"], "Print to PDF"):
    printToPdf(picked)

  aboutBox(showAbout, "Notepad", RetroVersion,
           ["A small text editor made with Retro Nim UI."],
           tagline = "A small text editor", glyph = pxText)
