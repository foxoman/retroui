#> shot("f-three")
import retroui

var sections = [true, false, true]          # each section in the summary, or not
var names = ["Introduction", "Sales", "Outlook"]

app "Summary", 300, 150:
  var all = mixedOf(sections)               # on, off or mixed: as they are
  if checkbox("&All sections", all):        # a click: all on (or all off)
    for s in sections.mitems: s = all == csOn
  for i, n in names:
    withId(i):
      checkbox(n, sections[i])
