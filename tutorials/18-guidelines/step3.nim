#> clickMark(0, fx = 0.9)
#> typeText(" grew")
#> closeWindow()
#> shot("18-guidelines--step3")
#> key(KeyEsc)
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
  #> mark "body"
  undoKeys(history)                         # Ctrl+Z, Ctrl+Y
  statusbar(if history.changed: "Modified" else: "Saved")
  closeGuard(history.changed, "Report") do () -> bool:
    save()
