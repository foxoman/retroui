# Lesson 18: A desktop app by the guidelines

**Level:** advanced · **Time:** 30 minutes · **You make:** the parts of a report editor that the [interface guidelines](../../docs/hig.md) ask of every desktop program -- menus that say what they do, a property sheet with OK, Cancel and Apply, a check box that can say "some", Undo, and "Save changes?" when the window closes

![The Edit menu open, its first item lit, its hint in the status bar](step1.png)

The guidelines say what a program on a desktop does so that people already know how to use it: [The Retro UI Interface Guidelines](../../docs/hig.md). Each rule there comes with the call that does it; this lesson writes the main ones. The whole app is [examples/higdesk.nim](../../examples/higdesk.nim) -- Retro Report --, with What's This? help, one copy running and a tip at the start too.

## Step 1: menus that say what they do

```nim
import retroui

var sections = @["Introduction", "Sales", "Outlook"]
var sel = 0
var status = ""

app "Report", 460, 260:
  menubar:
    menu "&Edit":
      if menuItem("&Add Section", "Ctrl+Enter", hint = "A new section after this one"):
        sections.insert("New Section", sel + 1)
      if menuItem("&Delete Section", enabled = sections.len > 1,
                  hint = "Takes this section out of the report"):
        sections.delete(sel)
        sel = min(sel, sections.high)
  toolbar:
    if toolButton(nfPlus, "Add Section (Ctrl+Enter)"): sections.insert("New Section", sel + 1)
  let hint = menuHint()                      # the lit menu item's hint, else ""
  statusbar(if hint.len > 0: hint else: "Ready", $sections.len & " sections")
  listbox(sections, sel, rows = -1)
```

![The Edit menu open: Add Section lit, "A new section after this one" in the status bar](step1.png)

- Every command is in the menu bar; the frequent ones also on the tool bar, each with its tooltip.
- `hint` is what an item does, in a few words: while the item is lit, `menuHint()` gives it, and the status bar shows it in place of its own words, as 3.1's programs did.
- An item that can't be used now is gray (`enabled = false`), never hidden: the menu keeps its shape.
- The shortcut beside an item (`"Ctrl+Enter"`) is its label; `hotkeyPressed` reads the keys (lesson 4).

## Step 2: a property sheet, and a check box that says "some"

```nim
import retroui

var inSummary = @[true, false, true]        # each section's first lines in the summary
var open = false
var page = 0
var changed = false
var all: CheckState                         # the sheet's copy: on, off or mixed

app "Report", 460, 280:
  if button("&Properties..."):
    all = mixedOf(inSummary)                # the copy made from the real thing
    changed = false
    open = true
  let answer = propertySheet(open, "Report Properties", page, ["Summary"], 320, changed):
    if checkbox("&All sections in the summary", all): changed = true
    helpText "On: every section's first lines; off: none; mixed: as each section says."
  if answer in {saOk, saApply} and all != csMixed:
    for v in inSummary.mitems: v = all == csOn   # OK and Apply put the copy in
```

![The Report Properties sheet: All sections in the summary half checked, OK, Cancel and a gray Apply](step2.png)

- `propertySheet` is a block that answers: its block draws the page of tabs shown; it returns `saOk`, `saApply` or `saCancel` once, when one of its buttons is pressed (`saNone` the other frames). Apply is gray until `changed`; closing it with changes not applied asks whether to apply them.
- Its controls are bound to copies: made when it opens, put in the real thing on OK and Apply. Cancel throws them away by doing nothing.
- `checkbox` with a `CheckState` has three states: `mixedOf` makes it from the values it stands for -- mixed (the gray box) when they differ, as here: two sections in the summary, one not. A click makes it on (then off); mixed means "leave each as it is".
- `helpText` after a control is its context help: F1 on it, or What's This? (Shift+F1) and a click.

## Step 3: Undo, and "Save changes?"

```nim
import retroui

var body = "Sales"
var history: UndoStack
var saved = body

proc save(): bool =
  saved = body                              # (write the file here)
  history.markClean()
  true

app "Report", 460, 260:
  menubar:
    menu "&Edit": undoMenuItems(history)    # "Undo Typing", grayed when nothing
  let before = body
  if edit(body):
    history.record("Typing", body, before, merge = "body")
  undoKeys(history)                         # Ctrl+Z, Ctrl+Y
  statusbar(if history.changed: "Modified" else: "Saved")
  closeGuard(history.changed, "Report") do () -> bool:
    save()
```

![Do you want to save the changes you made to Report? Save, Don't Save and Cancel](step3.png)

- `UndoStack` keeps every change: `record` it with what it was before; typing merges into one step (`merge`). `undoMenuItems` are Undo and Redo named by what they undo ("Undo Typing"), `undoKeys` Ctrl+Z and Ctrl+Y.
- `history.changed` says whether the report is as it was saved (`markClean` when it is saved): the title gets its "*", the status bar says Modified.
- `closeGuard` asks before work is lost: closed while changed, the window asks Save, Don't Save or Cancel, and Save calls the `do` block, which says whether it saved. The picture was taken after a click on the close box.

## What you learned

- `hint` and `menuHint`: menus that say what they do; gray, never hidden.
- `propertySheet`, a block that answers; copies put in on OK and Apply.
- `checkbox` with a `CheckState` and `mixedOf`.
- `UndoStack`, `undoMenuItems`, `undoKeys`; `closeGuard`.

## Try it

Put the three steps together, then add what Retro Report has besides: `singleInstance` (opening the app again brings its window forward), `helpText` on the list, and the tip at the start with "Don't show this again" (`msgBox(..., dontAsk)`). Read [the guidelines' checklist for a desktop app](../../docs/hig.md#checklists) and tick it off.
