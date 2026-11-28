#> phone(320, 300)
#> clickMark(0)
#> frames(30)
#> clickMark(1)
#> typeText("Coffee")
#> shot("f-modal")
import retroui

var items = @["Milk", "Bread"]
var adding = false
var name = ""

app "Groceries", 320, 300:
  tableGroup "":
    for it in items: discard tableRow(it)
  if button("&Add Item..."):
    name = ""
    adding = true
  mark "add"
  if beginModalSheet(adding, "New Item", done = "Add", doneEnabled = name.len > 0):
    edit(name, hint = "Name")               # the sheet's controls, between begin and end
    mark "name"
    if endModalSheet(adding) == shDone:     # Add tapped (or Enter): what it holds, once
      items.add name
