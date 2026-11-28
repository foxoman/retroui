#> closeWindow()
#> shot("04-notepad--step3")
#> key(KeyEsc)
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
