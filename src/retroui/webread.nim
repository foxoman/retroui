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
## - **Elsewhere** it is not there yet (`error` says so): a desktop app reads such a page with a
##   `webView` of its window (`webRun`), or with `httpRequest` where the page needs no scripts.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[json, strutils]
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import uirelays/services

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
              timeoutSec = 30; desktop = false): WebRead {.gcsafe.} =
  ## The page at `url` loaded with no window, then `script` (JavaScript, an expression: its value)
  ## run in it once `ready` (an expression; "" none) is true, within `timeoutSec`; `desktop`: as a
  ## computer asks for it (its whole page). Android (an APK) only for now; it waits for the answer.
  when androidApp:
    let a = url & "\t" & script.replace("\t", " ") & "\t" & ready.replace("\t", " ") & "\t" &
            $(max(1, timeoutSec) * 1000) & "\t" & (if desktop: "1" else: "0")
    var r: string
    {.cast(gcsafe).}:
      r = systemCall("webRead.read", a)
    if r.len == 0: return WebRead(error: "the system's web view is not there")
    if r[0] == 'e': return WebRead(error: r[1 .. ^1])
    # (the script's answer: {"ok": value} or {"error": "..."}, as JSON text -- itself as a JSON string)
    try:
      var inner = parseJson(r[1 .. ^1])
      if inner.kind == JString: inner = parseJson(inner.getStr)
      if inner.hasKey("error"): return WebRead(error: inner["error"].getStr)
      result = WebRead(ok: true, value: $inner{"ok"})
    except CatchableError as e:
      result = WebRead(error: "its answer could not be read: " & e.msg)
  else:
    discard (url, script, ready, timeoutSec, desktop)
    WebRead(error: "a page read with no window is Android's for now: a webView in the window " &
                   "(webRun), or httpRequest where the page needs no scripts")
