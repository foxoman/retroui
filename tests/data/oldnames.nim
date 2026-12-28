# (the names before 0.99.55: tests/test_v09955.nim reads what the compiler and `retrokit check` say of each)
import retroui, retroui/[system, glue, media]
var open = true
app "Old", 300, 200:
  if toolButton(caption = "A"): dismissToast()
  field(caption = "B"): link(caption = "C")
  if msgBox(open, "D", msg = uiLanguageCode()) == 1: openApp(InstalledApp())
  videoView("e.mp4", under = true)
  glueView("f", rect(0, 0, 1, 1), under = true)
