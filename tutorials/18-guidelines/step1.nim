#> key(KeyE, {AltPressed})
#> shot("18-guidelines--step1")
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
