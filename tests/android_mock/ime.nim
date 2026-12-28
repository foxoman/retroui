## The keyboard the fake Android's service runs (mock_android.c, -DMOCK_IME): two keys and Enter. Built by
## run.sh.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

{.compile("mock_android.c", "-DMOCK_IME").}

import retroui, retroui/ime
import retroui/uirelays/drivers/android_driver

initAndroidDriver()

app "keys", 300, 200:
  doAssert isIme()
  if imeChanged():
    let f = imeField()
    echo "the text: field ", f.kind, " ", f.enter, " ", f.caps, (if f.lines: " lines" else: ""), (if f.name: " name" else: ""),
         (if f.dark: " dark" else: ""), " ", f.app, " ", f.hint
  for f in imeFingers(): echo "the text: finger ", f.kind, " ", f.id, " ", f.x, " ", f.y, " ", f.at
  if not imeUnlocked(): echo "the text: locked"
  if imeUnlockedNow(): echo "the text: unlocked now"
  if buttonAt("a", rect(10, 10, 60, 50), "a"): imeCommit("a")
  if buttonAt("b", rect(80, 10, 60, 50), "b"): imeCommit("b")
  if buttonAt("enter", rect(10, 80, 60, 50), "Enter"): imeEnter()
