## A page read with no window on Linux (0.99.44, Rate Monitor's 28): `webRead` over WebKitGTK in an
## off-screen window -- the run's own Xvfb when it has no X server --, the same call and answers as
## Android's: a value its script gives once `ready` is true, its error, "not ready in time", a page
## that did not come. Skipped where WebKitGTK or an X server is not there.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui/webread

var passed = 0
proc check(ok: bool; what: string) =
  doAssert ok, what
  inc passed
  echo "  ok   ", what

when defined(linux) or defined(freebsd) or defined(openbsd) or defined(netbsd):
  let page = getTempDir() / "retro-webread.html"
  writeFile(page, "<html><body><div id=r></div><script>setTimeout(function(){" &
                  "document.getElementById('r').textContent='28.000'}, 600)</script></body></html>")
  let url = "file://" & page
  let first = webRead(url, "document.getElementById('r').textContent",
                      ready = "document.getElementById('r').textContent.length > 0", timeoutSec = 30)
  if not first.ok and ("not there" in first.error or "X server" in first.error):
    echo "webreadgtk: skipped (", first.error, ")"
    quit 0
  check first.ok and first.text == "28.000", "a rate its script puts on the page, read once ready (" &
        first.text & first.error & ")"
  let obj = webRead(url, "({rate: 28, hotel: 'Mercure'})")
  check obj.ok and obj.value == """{"rate":28,"hotel":"Mercure"}""", "an object's value as JSON (" & obj.value & ")"
  let bad = webRead(url, "nosuch.thing")
  check not bad.ok and "nosuch" in bad.error, "the script's error, said (" & bad.error & ")"
  let late = webRead(url, "1", ready = "false", timeoutSec = 2)
  check not late.ok and late.error == "not ready in time", "never ready: said so (" & late.error & ")"
  let gone = webRead("file:///nonexistent/none.html", "1", timeoutSec = 10)
  check not gone.ok and gone.error.len > 0, "a page that did not come: why (" & gone.error & ")"
  let throwing = webRead(url, "2", ready = "document.querySelector('#none').textContent.length > 0",
                         timeoutSec = 2)
  check not throwing.ok and throwing.error == "not ready in time", "a `ready` that throws: not ready"
  # (on a thread of its own, as a background check or a job asks: it waits, GTK's thread works)
  var worker: Thread[string]
  var fromThread {.global.}: string
  proc readOn(u: string) {.thread.} =
    {.cast(gcsafe).}:
      let r = webRead(u, "document.getElementById('r').textContent",
                      ready = "document.getElementById('r').textContent.length > 0", timeoutSec = 30)
      fromThread = r.text & r.error
  createThread(worker, readOn, url)
  joinThread(worker)
  check fromThread == "28.000", "read from a thread of the app's own (" & fromThread & ")"
  removeFile(page)
echo "webreadgtk: ", passed, " checks passed"
