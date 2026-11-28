#> clickMark(0)
#> typeText(" and more")
#> askOnClose = true
#> queue.add Event(kind: WindowCloseEvent)
#> run(3)
#> shot("f-guard")
#> key(KeyEsc)
import retroui

var text = "Notes"
var saved = text

proc save(): bool =
  saved = text
  true                                      # saved: the window may close

app "Notes", 360, 200:
  editArea(text, lines = 3)
  mark "text"
  closeGuard(text != saved, "Notes") do () -> bool:   # closed while not saved: it asks
    save()
