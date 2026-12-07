## A notification's buttons on Linux (0.99.8): `notify` with `actions` sends Notify on the app's own
## D-Bus connection -- its buttons, their keys, the hints --, and the button the service says was
## pressed comes back from `notificationActions` with the notification's tag; the app's wait is
## woken for it (an idle poller, there only while such a notification is shown). A private session
## bus (dbus-daemon) and a stand-in for the desktop's notification service, made of the kit's own
## D-Bus client. Skipped where there is no dbus-daemon, and off Linux and the BSDs.

import std/[os, osproc, streams, strutils, times]
import retroui/notify

when defined(windows) or defined(macosx) or defined(android) or defined(wasm):
  echo "test_notifyactions: skipped (Linux and the BSDs')"
  quit 0
else:
  import retroui/uirelays/dbus
  from retroui/core import idlePollers

  if findExe("dbus-daemon").len == 0:
    echo "test_notifyactions: skipped (no dbus-daemon)"
    quit 0

  var passed = 0
  template check(cond: bool; what: string) =
    doAssert cond, what
    inc passed
    echo "  ok   ", what

  let daemon = startProcess(findExe("dbus-daemon"), args = ["--session", "--nofork", "--print-address=1"],
                            options = {})
  let address = daemon.outputStream.readLine().strip
  putEnv("DBUS_SESSION_BUS_ADDRESS", address)

  # (the stand-in service: the name the desktop's has, Notify answered with a number of its own)
  let service = connectBus(address)
  doAssert service != nil, "no private bus"
  block:
    var w: DBusWriter
    w.str("org.freedesktop.Notifications")
    w.u32(4)
    doAssert service.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                              "RequestName", "su", w.buf).kind == dkMethodReturn

  type Shown = object
    app, title, body: string
    replaces: uint32
    actions: seq[string]
    hints: seq[string]
  var shown: seq[Shown]
  var nextId = 40'u32

  proc serve() =
    for m in service.receive():
      if m.kind != dkMethodCall: continue
      var r = m.reader()
      case m.member
      of "Notify":
        var s = Shown(app: r.str())
        s.replaces = r.u32()
        discard r.str()
        s.title = r.str()
        s.body = r.str()
        let n = int(r.u32())
        let stop = r.pos + n
        while r.pos < stop and not r.bad: s.actions.add r.str()
        let hn = int(r.u32())
        r.align(8)
        let hstop = r.pos + hn
        while r.pos < hstop and not r.bad:
          r.align(8)
          s.hints.add r.str()
          discard r.variant()
        shown.add s
        var w: DBusWriter
        w.u32(if s.replaces > 0: s.replaces else: (inc nextId; nextId))
        service.reply(m, "u", w.buf)
      of "CloseNotification":
        let id = r.u32()
        service.reply(m)
        var w: DBusWriter
        w.u32(id)
        w.u32(3)
        service.signal("/org/freedesktop/Notifications", "org.freedesktop.Notifications",
                       "NotificationClosed", "uu", w.buf)
      else: service.reply(m)

  proc pumpFor(ms: int; until: proc (): bool = nil): seq[tuple[tag, action: string]] =
    ## (the service and the app's side taken turns with, `ms` at most)
    let t0 = epochTime()
    while (epochTime() - t0) * 1000 < float(ms):
      serve()
      for p in idlePollers: discard p()
      result.add notificationActions()
      if until != nil and until(): break
      sleep(10)

  check notify("New mail", "Khalid: the drill plan", app = "Retro Mail", tag = "inbox",
               actions = ["Mark as read", "Archive"]), "a notification with buttons, shown"
  discard pumpFor(2000, proc (): bool = shown.len > 0)
  check shown.len == 1 and shown[0].title == "New mail" and shown[0].app == "Retro Mail",
        "...by the app's own connection: Notify (" & $shown.len & ")"
  check shown.len == 1 and shown[0].actions == @["Mark as read", "Mark as read", "Archive", "Archive"],
        "its buttons, each one's key its text: " & $(if shown.len > 0: shown[0].actions else: @[])
  check idlePollers.len > 0, "the app's wait listens while it is shown"

  # (the service says a button was pressed: a signal to everyone, its number and the key)
  var w: DBusWriter
  w.u32(nextId)
  w.str("Archive")
  service.signal("/org/freedesktop/Notifications", "org.freedesktop.Notifications", "ActionInvoked",
                 "us", w.buf)
  let got = pumpFor(2000, proc (): bool = false)
  check got == @[(tag: "inbox", action: "Archive")], "the button pressed, with its tag: " & $got

  # (the same tag again: it replaces the one shown -- the service's number given back)
  check notify("New mail", "Two now", tag = "inbox", actions = ["Mark as read"], progress = 0.5),
        "the same tag again"
  discard pumpFor(2000, proc (): bool = shown.len > 1)
  check shown.len == 2 and shown[1].replaces == nextId and "value" in shown[1].hints,
        "...replaces it, its progress a hint (" & $(if shown.len > 1: shown[1].hints else: @[]) & ")"

  clearNotification("inbox")
  discard pumpFor(1500, proc (): bool = idlePollers.len == 0)
  check idlePollers.len == 0, "taken away: the app's wait no longer listens"

  service.close()
  daemon.terminate()
  discard daemon.waitForExit()
  daemon.close()
  echo "test_notifyactions: ", passed, " checks passed"
