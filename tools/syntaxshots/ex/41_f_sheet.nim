#> clickMark(0)
#> clickMark(1, fx = 0.97)
#> typeText(" 2026")
#> shot("f-sheet")
import retroui

var title = "Annual Report"
var open = false
var page = 0
var draft = ""                              # the copy the sheet changes
var changed = false

app "Report", 400, 240:
  label "Title: " & title
  if button("&Properties..."):
    draft = title
    changed = false
    open = true
  mark "properties"
  let answer = propertySheet(open, "Report Properties", page, ["General", "Summary"], 320,
                             changed):
    case page                               # the block draws the page shown
    of 0:
      form 50:
        field "&Title:":
          if edit(draft): changed = true
          mark "title"
    else: label "Its first lines, and each section's."
  if answer in {saOk, saApply}: title = draft   # what its buttons answered, once
