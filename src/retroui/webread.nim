## A page read with no window (0.99.43): a site whose rates, prices or schedule only its scripts
## put on it, read by the app while it is closed -- in a background check (`retroui/bgcheck`) --
## or on a worker while it is open, without a `webView` on the screen.
##
## .. code-block:: nim
##   import retroui/[bgcheck, webread, notify]
##   proc check() {.nimcall, gcsafe.} =
##     {.cast(gcsafe).}:
##       let r = webRead("https://example.org/rates", "document.querySelector('.rate').textContent",
##                       ready = "document.querySelector('.rate') != null")
##       if r.ok: discard notify("Rate", r.text)
##   onBackgroundCheck(check)
##
## - **Android:** a web view of the system's made with the app's Context on the main thread -- no
##   activity, no window --, the page loaded, `ready` asked every half second until it is true,
##   `script` run, the view destroyed. The thread that asks waits: a background check's, a job's
##   (`retroui/jobs`), never the frames' own while the window is open (it would stand still).
## - **Linux and BSD** (0.99.44): WebKitGTK, in an off-screen window on its own thread -- an X
##   server is all it needs; a run with none (a script's, a test's, a timer's with no desktop)
##   starts an Xvfb of its own where one is installed. The same call, the same answers: a closed
##   app's reading tested on the desktop.
## - **Elsewhere** it is not there yet (`error` says so): a desktop app reads such a page with a
##   `webView` of its window (`webRun`), or with `httpRequest` where the page needs no scripts.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/json
import uirelays/target   # (androidApp: an APK, not a program in Termux)
when androidApp:
  import std/strutils
  import uirelays/services
else: import webnative

type WebRead* = object
  ## What `webRead` brought back.
  ok*: bool          ## the script ran and gave a value
  value*: string     ## its value as JSON ("\"28.000\"", "42", "{...}")
  error*: string     ## why not ("" when it did): the page's error, "not ready in time", the script's

proc text*(r: WebRead): string =
  ## The value as text: a string's own letters, a number's or anything else's JSON.
  if not r.ok: return ""
  try:
    let n = parseJson(r.value)
    result = if n.kind == JString: n.getStr else: r.value
  except CatchableError: result = r.value

proc webRead*(url: string; script = "document.documentElement.outerHTML"; ready = "";
              timeoutSec = 30; desktop = false; agent = ""): WebRead {.gcsafe.} =
  ## The page at `url` loaded with no window, then `script` (JavaScript, an expression: its value)
  ## run in it once `ready` (an expression; "" none) is true, within `timeoutSec`; `desktop`: a
  ## computer's layout of it, its whole page -- a computer's width, and on Android a computer's system in the
  ## engine's name, which stays the web view's (`webView`'s `webDesktopMode`, a page a person looks at, has a
  ## browser's "Desktop site" name). `agent` (0.99.61): what the reader calls itself to the site ("" the
  ## engine's own name) -- your app's name and an address where its maker is found is what a site's owner
  ## likes to see of one that reads by itself. Android (an APK), Linux and BSD (WebKitGTK); it waits
  ## for the answer.
  proc answerOf(text: string): WebRead =
    # (the script's answer: {"ok": value} or {"error": "..."}, as JSON text -- itself, from
    # Android, as a JSON string)
    try:
      var inner = parseJson(text)
      if inner.kind == JString: inner = parseJson(inner.getStr)
      if inner.hasKey("error"): return WebRead(error: inner["error"].getStr)
      let v = inner{"ok"}
      result = WebRead(ok: true, value: if v == nil: "null" else: $v)
    except CatchableError as e:
      result = WebRead(error: "its answer could not be read: " & e.msg)
  when androidApp:
    let a = url & "\t" & script.replace("\t", " ") & "\t" & ready.replace("\t", " ") & "\t" &
            $(max(1, timeoutSec) * 1000) & "\t" & (if desktop: "1" else: "0") & "\t" & agent.multiReplace(("\t", " "), ("\n", " "))
    var r: string
    {.cast(gcsafe).}:
      r = systemCall("webRead.read", a)
    if r.len == 0: return WebRead(error: "the system's web view is not there")
    if r[0] == 'e': return WebRead(error: r[1 .. ^1])
    answerOf(r[1 .. ^1])
  else:
    discard desktop                       # (a desktop's engine asks as a computer already)
    let (answer, error) = webNativeRead(url, script, ready, max(1, timeoutSec) * 1000, agent)
    if error.len > 0: WebRead(error: error) else: answerOf(answer)
