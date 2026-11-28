#> clickMark(0)
#> clickMark(0)
#> clickMark(1)
#> shot("f-versions")
import retroui

const more = ["Eggs", "Tea", "Rice"]
var versions = @[toPVec(["Milk", "Bread"])]   # every list there was, the newest last
var shown = 0

app "Versions", 340, 200:
  let list = versions[shown]
  row:
    if button("&Add", enabled = list.len < 5):
      versions.setLen(shown + 1)              # (added after Back: the newer ones go)
      versions.add list.add(more[list.len - 2])   # a new list; `list` stays as it was
      shown = versions.high
    mark "add"
    if button("&Back", enabled = shown > 0): dec shown
    mark "back"
    if button("&Forward", enabled = shown < versions.high): inc shown
  label "Version " & $(shown + 1) & " of " & $versions.len
  for i, item in list: label $(i + 1) & ". " & item
