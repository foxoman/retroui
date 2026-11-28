# Lesson 4: Notepad: menus, files and "Save changes?"

**Level:** easy · **Time:** 30 minutes · **You make:** a text editor with menus, open and save, and a question before closing

![Notepad with its File menu open: New, Open, Save, Exit](step2.png)

## Step 1: a text area

```nim
import retroui

var text = "Shopping:\n- dates\n- coffee\n"

app "Notepad", 360, 200:
  editArea text, lines = -1          # -1: all the room left
```

![A window filled with a text area holding a shopping list](step1.png)

`editArea text, lines = -1` is a box of many lines bound to `text`, filling the room left. It brings selection, the clipboard, its own undo and a scroll bar.

## Step 2: a menu, open and save

```nim
import std/os
import retroui

var text = ""
var path = ""
var opening, saving = false

app "Notepad", 380, 220:
  menubar:
    menu "&File":
      if menuItem("&New", "Ctrl+N"): (text = ""; path = "")
      if menuItem("&Open...", "Ctrl+O"): opening = true
      if menuItem("&Save", "Ctrl+S"): saving = true
      menuSeparator()
      if menuItem("E&xit"): quitApp()
  if hotkeyPressed("Ctrl+O"): opening = true        # a menu's shortcut is only its label:
  if hotkeyPressed("Ctrl+S"): saving = true         # the keys are read here
  editArea text, lines = -1
  if filePicker(opening, path, patterns = ["*.txt"]):
    text = readFile(path)
  if filePicker(saving, path, mode = fmSave, patterns = ["*.txt"]):
    writeFile(path, text)
  setTitle(if path.len > 0: path.extractFilename & " - Notepad" else: "Notepad")
```

![The File menu open over the text area](step2.png)

- `menubar:` / `menu "&File":` / `menuItem` -- true when chosen. The shortcut written beside an item (`"Ctrl+S"`) is only its label: `hotkeyPressed("Ctrl+S")` reads the keys.
- `filePicker(opening, path, ...)` is the Open dialog while `opening` is true, and returns `true` once, with `path` set, when a file is picked; `mode = fmSave` is Save As. On a phone it fills the screen; in a web page it is the browser's own chooser.
- `setTitle` names the window after the file.

## Step 3: "Save changes?"

```nim
import retroui

var text = "A letter I have not saved"
var saved = ""                       # the text as it was last saved

proc save(): bool =
  saved = text                       # (write the file here)
  true                               # saved: the window may close

app "Notepad", 380, 200:
  editArea text, lines = -1
  closeGuard(text != saved, "Notepad") do () -> bool:   # not saved: it asks before closing
    save()
```

![Do you want to save the changes to Notepad? with Yes, No and Cancel](step3.png)

`closeGuard` goes after the window's content. While its first argument is true -- the text is not as it was saved --, the close box, Alt+F4, Exit and a phone's Back ask Yes (save), No (close without saving) or Cancel (stay), as every desktop program asks. Yes calls the `do` block: it saves and says whether it did (`true`, the window closes; `false` -- the file not named yet, the disk full --, it stays). The picture was taken after a click on the close box.

Underneath it is three calls you can make yourself, for a question of your own: `closeRequested()` (the window is being closed), `cancelClose()` (it stays) and a message box (`saveChangesBox`, or `msgBox` with your own buttons), which returns the button chosen on the frame it is pressed.

## Step 4: a status bar

```nim
import std/strutils
import retroui

var text = "One line\nTwo lines\nThree lines, and more words"

app "Notepad", 380, 200:
  statusbar("Ready", $text.countLines & " lines", $text.splitWhitespace.len & " words")
  editArea text, lines = -1
```

![The text area with a status bar under it: Ready, 3 lines, 7 words](step4.png)

`statusbar` takes its parts as texts and keeps its place at the bottom of the window, whatever is drawn after it.

## What you learned

- Menus and their shortcuts; `filePicker` to open and save.
- `closeGuard` for "Save changes?" before closing (`closeRequested`, `cancelClose` and a message box underneath).
- `statusbar`.

## Try it

Put the four steps together into one Notepad, and add Edit > Select All (`hotkeyPressed("Ctrl+A")`). The kit's own [examples/notepad.nim](../../examples/notepad.nim) has find, print to PDF and more.
