## retro_shizuku: shell commands with the shell's rights through Shizuku, for a Retro Nim UI app on an
## Android phone that is not rooted (0.99.34) -- a second way to privileged calls beside the kit's
## `runAsRoot`. Shizuku (an app of its own the user starts once, by wireless debugging or root) runs
## a service as the shell (uid 2000): enough to read what Android hides from apps -- /proc/swaps,
## zram, the memory's pressure, every process with its memory --, not enough for `swapon`. With this
## package imported, `retroui/sysmon` reads those fields through it where there is no root
## (`privilegedShell`).
##
## .. code-block:: nim
##   import retroui, retro_shizuku
##   app "Memory", 400, 600:
##     if not canRunAsShell(): label "Start Shizuku to see every app's memory"
##     else:
##       let r = runAsShell("swaps", "cat /proc/swaps")
##       if r.state == adDone: label r.output
##
## Elsewhere -- computers, iOS, the web -- `canRunAsShell` is false and `runAsShell` answers `adNone`.
## Its Java goes in the APK by itself (retroapk compiles it); Shizuku's API with
## `--maven:dev.rikka.shizuku:api:13.1.5 --maven:dev.rikka.shizuku:provider:13.1.5` (README).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[strutils, tables]
import retroui, retroui/[glue, admin, sysmon]
from retroui/uirelays/input import interruptWaitEvent

export AdminRun, AdminState

retroGlue(android = "android")

const shClass = "org.retro.shizuku.RetroShizuku"

proc answerOf*(text: string): AdminRun =
  ## (the Java side's answer -- its exit code, a tab, what it wrote -- as `runAsRoot`'s)
  let tab = text.find('\t')
  if tab < 0: return AdminRun(state: adFailed, output: "Shizuku did not answer")
  let code = (try: parseInt(text[0 ..< tab]) except ValueError: -1)
  let output = text[tab + 1 .. ^1].strip
  if code < 0: AdminRun(state: (if "not allowed" in output: adRefused else: adFailed), output: output)
  else: AdminRun(state: adDone, code: code, output: output)

proc canRunAsShell*(): bool =
  ## Shizuku runs and lets this app in (asked once with `runAsShell`). Android; false elsewhere.
  when defined(android):
    glueCall(shClass, "granted") == "1"
  else: false

proc shellNow*(command: string): AdminRun =
  ## `command` run as the shell here, waited for: for a thread with no frame (`sysmon`'s reads,
  ## `onServiceTick`). Never in a frame.
  when defined(android):
    answerOf(glueCall(shClass, "run", command))
  else:
    discard command
    AdminRun(state: adNone, output: "There is no Shizuku here.")

when defined(android):
  import std/typedthreads
  var
    asks: Channel[(string, string)]
    done: Channel[(string, AdminRun)]
    worker: Thread[void]
    opened = false
    waiting: Table[string, bool]
    came: Table[string, AdminRun]

  proc work() {.thread.} =
    while true:
      let (key, cmd) = asks.recv()
      if key.len == 0: break
      var r: AdminRun
      {.cast(gcsafe).}: r = shellNow(cmd)
      done.send((key, r))
      interruptWaitEvent()            # (its answer brings the next frame)

proc runAsShell*(key, command: string; why = ""): AdminRun =
  ## Runs the shell `command` with the shell's rights, off the frame, answering as `runAsRoot` does:
  ## `adWaiting` until it ran (its answer brings the next frame), then `adDone` with its `code` and
  ## `output`, `adRefused` (the user said no in Shizuku), `adNone` where there is no Shizuku. The
  ## first call asks Shizuku to let the app in (`why` for the app's own words: Shizuku shows its own).
  when defined(android):
    discard why
    if glueCall(shClass, "available") != "1":
      return AdminRun(state: adNone, output: "Shizuku is not running.")
    if glueCall(shClass, "granted") != "1":
      discard glueCall(shClass, "ask")
      return AdminRun(state: adWaiting)
    if not opened:
      asks.open()
      done.open()
      opened = true
      createThread(worker, work)
    while true:
      let (got, d) = done.tryRecv()
      if not got: break
      came[d[0]] = d[1]
    if key in came:
      result = came[key]
      came.del key
      waiting.del key
      return
    if key notin waiting:
      waiting[key] = true
      asks.send((key, command))
    AdminRun(state: adWaiting)
  else:
    discard (key, command, why)
    AdminRun(state: adNone, output: "There is no Shizuku here.")

# (sysmon's reads of what Android hides, through the shell where there is no root)
when defined(android):
  privilegedShell = proc (command: string): tuple[ok: bool; output: string] {.nimcall, gcsafe.} =
    let r = shellNow(command)
    (r.state == adDone, r.output)
  privilegedHere = proc (): bool {.nimcall, gcsafe.} = canRunAsShell()
