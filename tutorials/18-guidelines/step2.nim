#> clickMark(0)
#> shot("18-guidelines--step2")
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
  #> mark "properties"
  let answer = propertySheet(open, "Report Properties", page, ["Summary"], 320, changed):
    if checkbox("&All sections in the summary", all): changed = true
    #> mark "all"
    helpText "On: every section's first lines; off: none; mixed: as each section says."
  if answer in {saOk, saApply} and all != csMixed:
    for v in inSummary.mitems: v = all == csOn   # OK and Apply put the copy in
