## The system's media controls: what the app plays shown where the system
## shows it -- the lock screen, the notification shade, the taskbar's
## media flyout, the menu bar's Now Playing, the desktop's media applet --
## and what the user presses there (and on a keyboard's or a headset's
## media keys) handed to the app.
##
## - Linux, BSD, Termux:X11: MPRIS over D-Bus (`retroui/uirelays/dbus`:
##   nothing linked); GNOME, KDE, playerctl and the media keys use it.
## - Windows 8 and later: the System Media Transport Controls, through
##   Windows' runtime (WinRT), for the app's window.
## - macOS and iOS: MPNowPlayingInfoCenter and MPRemoteCommandCenter.
## - Android: a MediaSession with its notification
##   (`tools/android/RetroSession.java`).
## - A web page: the browser's Media Session (a phone's lock screen, the
##   browser's media hub, a headset's keys).
##
## .. code-block:: nim
##   app "Player", 600, 400:
##     setNowPlaying(NowPlaying(title: song.title, artist: song.artist,
##                              playing: playing, positionMs: pos, durationMs: dur,
##                              canNext: true, canPrevious: true))
##     for k in mediaKeys():
##       case k.key
##       of mkPlayPause: playing = not playing
##       of mkNext: nextSong()
##       of mkSeekTo: seekTo(k.ms)
##       else: discard
##
## `setNowPlaying` may be called every frame: it tells the system only
## what changed. `endNowPlaying` lets the controls go (the app plays
## nothing any more).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/times
import uirelays/target
when not (androidApp or defined(windows) or defined(macosx)):
  import std/os
when not (androidApp or defined(windows) or defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
  import std/[uri, hashes]       # (an MPRIS player's file:// picture; its address's stamp)
when not defined(macosx):
  import std/strutils
when androidApp or defined(wasm):
  import uirelays/services
import core

type
  MediaKey* = enum
    ## What the system's controls asked.
    mkPlay, mkPause, mkPlayPause, mkStop, mkNext, mkPrevious,
    mkSeekTo      ## go to `ms`
    mkSeekBy      ## go on (or back: negative) by `ms`
    mkRaise       ## show the app (its entry in the desktop's applet)
  MediaKeyEvent* = object
    ## A press of the system's media controls.
    key*: MediaKey
    ms*: int                   ## mkSeekTo: where; mkSeekBy: by how much
  NowPlaying* = object
    ## What plays, as the system shows it.
    title*, artist*, album*: string
    artPath*: string           ## a picture of it (a PNG or JPEG file; "": none)
    playing*: bool             ## playing (else paused)
    positionMs*, durationMs*: int
    canNext*, canPrevious*, canSeek*: bool
    video*: bool               ## a video (else music)

var
  current: NowPlaying
  active = false               ## the system has been told
  posAt = 0.0                  ## when `current.positionMs` was true (epochTime)
  pending: seq[MediaKeyEvent]  ## pressed, not yet taken

proc same(a, b: NowPlaying): bool =
  a.title == b.title and a.artist == b.artist and a.album == b.album and
    a.artPath == b.artPath and a.playing == b.playing and a.durationMs == b.durationMs and
    a.canNext == b.canNext and a.canPrevious == b.canPrevious and a.canSeek == b.canSeek and
    a.video == b.video and abs(a.positionMs - b.positionMs) < 1500

proc positionNow(): int =
  ## Where it is now: as set, and on since then while it plays.
  result = current.positionMs
  if current.playing: result += int((epochTime() - posAt) * 1000)
  if current.durationMs > 0: result = min(result, current.durationMs)

proc press(k: MediaKey; ms = 0) =
  pending.add MediaKeyEvent(key: k, ms: ms)
  ui.redraw = true

# ---- Linux, BSD: MPRIS ------------------------------------------------------------------------------

when not (androidApp or defined(windows) or defined(macosx) or defined(ios) or
          defined(js) or defined(wasm)):
  import uirelays/dbus

  var
    bus: DBusConn
    busTried = false
    busName = ""

  const
    ObjPath = "/org/mpris/MediaPlayer2"
    RootIface = "org.mpris.MediaPlayer2"
    PlayerIface = "org.mpris.MediaPlayer2.Player"
    PropsIface = "org.freedesktop.DBus.Properties"
    Introspection = """<!DOCTYPE node PUBLIC "-//freedesktop//DTD D-BUS Object Introspection 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/introspect.dtd">
<node>
 <interface name="org.mpris.MediaPlayer2">
  <method name="Raise"/><method name="Quit"/>
  <property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
  <property name="HasTrackList" type="b" access="read"/><property name="Identity" type="s" access="read"/>
  <property name="SupportedUriSchemes" type="as" access="read"/>
  <property name="SupportedMimeTypes" type="as" access="read"/>
 </interface>
 <interface name="org.mpris.MediaPlayer2.Player">
  <method name="Next"/><method name="Previous"/><method name="Pause"/><method name="PlayPause"/>
  <method name="Stop"/><method name="Play"/>
  <method name="Seek"><arg name="Offset" type="x" direction="in"/></method>
  <method name="SetPosition"><arg name="TrackId" type="o" direction="in"/><arg name="Position" type="x" direction="in"/></method>
  <method name="OpenUri"><arg name="Uri" type="s" direction="in"/></method>
  <signal name="Seeked"><arg name="Position" type="x"/></signal>
  <property name="PlaybackStatus" type="s" access="read"/><property name="Rate" type="d" access="read"/>
  <property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="read"/>
  <property name="Position" type="x" access="read"/><property name="MinimumRate" type="d" access="read"/>
  <property name="MaximumRate" type="d" access="read"/><property name="CanGoNext" type="b" access="read"/>
  <property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
  <property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/>
  <property name="CanControl" type="b" access="read"/>
 </interface>
 <interface name="org.freedesktop.DBus.Properties">
  <method name="Get"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
  <method name="GetAll"><arg type="s" direction="in"/><arg type="a{sv}" direction="out"/></method>
  <method name="Set"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/></method>
  <signal name="PropertiesChanged"><arg type="s"/><arg type="a{sv}"/><arg type="as"/></signal>
 </interface>
 <interface name="org.freedesktop.DBus.Introspectable">
  <method name="Introspect"><arg type="s" direction="out"/></method>
 </interface>
</node>"""

  proc i64(w: var DBusWriter; v: int64) = w.u64(cast[uint64](v))

  proc strings(w: var DBusWriter; l: openArray[string]) =
    let a = w.beginArray(4)
    for s in l: w.str(s)
    w.endArray(a)

  proc fileUri(p: string): string =
    result = "file://"
    for c in p.absolutePath:
      if c in {'a'..'z', 'A'..'Z', '0'..'9', '/', '-', '_', '.', '~'}: result.add c
      else: result.add '%' & toHex(ord(c), 2)

  proc metadata(w: var DBusWriter) =
    ## The track as MPRIS describes it (a{sv}).
    let a = w.beginArray(8)
    template entry(k: string; body: untyped) =
      w.struct()
      w.str(k)
      body
    entry("mpris:trackid"):
      w.sig("o")
      w.str("/org/retro/track/1")
    if current.durationMs > 0:
      entry("mpris:length"):
        w.sig("x")
        w.i64(int64(current.durationMs) * 1000)
    if current.title.len > 0: entry("xesam:title"): w.variantStr(current.title)
    if current.artist.len > 0:
      entry("xesam:artist"):
        w.sig("as")
        w.strings([current.artist])
    if current.album.len > 0: entry("xesam:album"): w.variantStr(current.album)
    if current.artPath.len > 0 and fileExists(current.artPath):
      entry("mpris:artUrl"): w.variantStr(fileUri(current.artPath))
    w.endArray(a)

  proc status(): string =
    if not active: "Stopped" elif current.playing: "Playing" else: "Paused"

  proc property(w: var DBusWriter; iface, name: string): bool =
    ## The value of a property, as a variant; false when there is none.
    result = true
    if iface == RootIface or iface.len == 0 and name in ["Identity", "CanQuit", "CanRaise"]:
      case name
      of "CanQuit": w.variantBool(false)
      of "CanRaise": w.variantBool(true)
      of "HasTrackList": w.variantBool(false)
      of "Identity": w.variantStr(if ui.title.len > 0: ui.title else: appIdent)
      of "DesktopEntry": w.variantStr(appIdent)
      of "SupportedUriSchemes", "SupportedMimeTypes":
        w.sig("as")
        w.strings([])
      else: result = false
      return
    case name
    of "PlaybackStatus": w.variantStr(status())
    of "Rate", "MinimumRate", "MaximumRate", "Volume": w.variantF64(1.0)
    of "Metadata":
      w.sig("a{sv}")
      w.metadata()
    of "Position":
      w.sig("x")
      w.i64(int64(positionNow()) * 1000)
    of "CanGoNext": w.variantBool(current.canNext)
    of "CanGoPrevious": w.variantBool(current.canPrevious)
    of "CanPlay", "CanPause", "CanControl": w.variantBool(true)
    of "CanSeek": w.variantBool(current.canSeek and current.durationMs > 0)
    else: result = false

  const
    RootProps = ["CanQuit", "CanRaise", "HasTrackList", "Identity", "DesktopEntry",
                 "SupportedUriSchemes", "SupportedMimeTypes"]
    PlayerProps = ["PlaybackStatus", "Rate", "MinimumRate", "MaximumRate", "Volume",
                   "Metadata", "Position", "CanGoNext", "CanGoPrevious", "CanPlay",
                   "CanPause", "CanControl", "CanSeek"]

  proc allOf(w: var DBusWriter; iface: string) =
    let a = w.beginArray(8)
    for name in (if iface == RootIface: @RootProps else: @PlayerProps):
      w.struct()
      w.str(name)
      discard w.property(iface, name)
    w.endArray(a)

  proc changed() =
    ## PropertiesChanged: the player's state and track.
    if bus == nil: return
    var w: DBusWriter
    w.str(PlayerIface)
    let a = w.beginArray(8)
    for name in ["PlaybackStatus", "Metadata", "CanGoNext", "CanGoPrevious", "CanSeek"]:
      w.struct()
      w.str(name)
      discard w.property(PlayerIface, name)
    w.endArray(a)
    w.strings([])
    bus.signal(ObjPath, PropsIface, "PropertiesChanged", "sa{sv}as", w.buf)

  proc connect(): bool =
    if bus != nil: return bus.fd >= 0
    if busTried: return false
    busTried = true
    bus = sessionBus()
    if bus == nil: return false
    var id = ""
    for c in (if appIdent.len > 0: appIdent else: "retro"):
      if c in {'a'..'z', 'A'..'Z', '0'..'9', '_'}: id.add c
      else: id.add '_'
    if id.len == 0 or id[0] in {'0'..'9'}: id = "app_" & id
    busName = "org.mpris.MediaPlayer2." & id & ".instance" & $getCurrentProcessId()
    var w: DBusWriter
    w.str(busName)
    w.u32(4)                                    # DBUS_NAME_FLAG_DO_NOT_QUEUE
    let r = bus.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                         "RequestName", "su", w.buf)
    if r.kind != dkMethodReturn:
      bus.close()
      bus = nil
      return false
    true

  proc handle(m: DBusMsg) =
    if m.kind != dkMethodCall: return
    var r = m.reader()
    case m.member
    of "Get":
      let iface = r.str()
      let name = r.str()
      var w: DBusWriter
      if w.property(iface, name): bus.reply(m, "v", w.buf)
      else: bus.replyError(m, "org.freedesktop.DBus.Error.UnknownProperty", name)
    of "GetAll":
      var w: DBusWriter
      w.allOf(r.str())
      bus.reply(m, "a{sv}", w.buf)
    of "Set": bus.reply(m)
    of "Introspect":
      var w: DBusWriter
      w.str(Introspection)
      bus.reply(m, "s", w.buf)
    of "Ping", "GetMachineId": bus.reply(m)
    of "Play":
      press(mkPlay)
      bus.reply(m)
    of "Pause":
      press(mkPause)
      bus.reply(m)
    of "PlayPause":
      press(mkPlayPause)
      bus.reply(m)
    of "Stop":
      press(mkStop)
      bus.reply(m)
    of "Next":
      press(mkNext)
      bus.reply(m)
    of "Previous":
      press(mkPrevious)
      bus.reply(m)
    of "Seek":
      press(mkSeekBy, int(cast[int64](r.u64()) div 1000))
      bus.reply(m)
    of "SetPosition":
      discard r.str()                           # (the track: there is one)
      press(mkSeekTo, int(cast[int64](r.u64()) div 1000))
      bus.reply(m)
    of "Raise":
      press(mkRaise)
      bus.reply(m)
    of "Quit", "OpenUri": bus.reply(m)
    else: bus.replyError(m, "org.freedesktop.DBus.Error.UnknownMethod", m.member)

  proc pump() =
    if bus == nil or bus.fd < 0: return
    for m in bus.receive(): handle(m)

  proc tell(old: NowPlaying; first: bool) =
    if not connect(): return
    changed()
    if not first and abs(current.positionMs - old.positionMs) >= 1500:
      var w: DBusWriter
      w.i64(int64(current.positionMs) * 1000)
      bus.signal(ObjPath, PlayerIface, "Seeked", "x", w.buf)

  proc untell() =
    if bus == nil: return
    changed()

  proc mediaSessionBusName*(): string = busName
    ## The bus name the app's controls have on D-Bus ("" before
    ## `setNowPlaying`): `playerctl -p NAME`, tests.

# ---- Android: a MediaSession (tools/android/RetroSession.java) ------------------------------------

elif androidApp:
  import offframe

  proc tell(old: NowPlaying; first: bool) =
    discard systemCall("session.set", [current.title, current.artist, current.album,
      current.artPath, (if current.playing: "1" else: "0"), $current.positionMs,
      $current.durationMs, (if current.canNext: "1" else: "0"),
      (if current.canPrevious: "1" else: "0"), (if current.canSeek: "1" else: "0")].join("\t"))

  proc untell() = discard systemCall("session.end", "")

  proc askKeys(): string {.nimcall, gcsafe.} =
    let s = systemCall("session.keys", "")
    if s == "\0": "" else: s

  proc pump() =
    # (0.99.16: Java asked only when it said a key came -- not every frame. 0.99.35: asked off the
    # frame, the keys kept till the frame takes them -- the ask was 1 to 13 ms of a player's frame)
    var asked {.global.}: JavaAsked
    var kept {.global.}: KeptAsk
    var s {.global.}: string
    kept.append = true
    if not keptAsk(addr kept, 60_000, askKeys, s, due = askJava(asked, 60_000), name = "system: media keys"):
      return
    if s.len == 0: return
    for line in s.split('\n'):
      let p = line.split('\t')
      if p.len == 0 or p[0].len == 0: continue
      let ms = if p.len > 1: (try: parseInt(p[1]) except ValueError: 0) else: 0
      case p[0]
      of "play": press(mkPlay)
      of "pause": press(mkPause)
      of "toggle": press(mkPlayPause)
      of "stop": press(mkStop)
      of "next": press(mkNext)
      of "previous": press(mkPrevious)
      of "seek": press(mkSeekTo, ms)
      else: discard

# ---- Windows: the System Media Transport Controls ---------------------------------------------------

elif defined(windows):
  include mediasession_win

# ---- macOS, iOS: MPNowPlayingInfoCenter, MPRemoteCommandCenter --------------------------------------

elif defined(macosx) or defined(ios):
  include mediasession_apple

# ---- a web page: the browser's Media Session (a phone's lock screen, a
# desktop browser's media hub, a headset's keys) -------------------------------------------------

elif defined(wasm):
  proc webJson(s: string): string =
    result = "\""
    for c in s:
      case c
      of '"': result.add "\\\""
      of '\\': result.add "\\\\"
      of '\0' .. '\x1f': discard
      else: result.add c
    result.add '"'

  proc tell(old: NowPlaying; first: bool) =
    discard systemCall("media.set", "{\"title\":" & webJson(current.title) &
      ",\"artist\":" & webJson(current.artist) & ",\"album\":" & webJson(current.album) &
      ",\"art\":" & webJson(if current.artPath.len > 0: absolutePath(current.artPath) else: "") &
      ",\"playing\":" & $current.playing & ",\"position\":" & $(current.positionMs / 1000) &
      ",\"duration\":" & $(current.durationMs / 1000) & ",\"next\":" & $current.canNext &
      ",\"previous\":" & $current.canPrevious & ",\"seek\":" & $current.canSeek & "}")

  proc untell() = discard systemCall("media.clear", "")

  proc pump() =
    if not active: return
    while true:
      let s = systemCall("media.pressed", "")
      if s.len == 0 or s == "\0": return
      let p = s.split('\t')
      let ms = if p.len > 1: (try: parseInt(p[1]) except ValueError: 0) else: 0
      case p[0]
      of "play": press(mkPlay)
      of "pause": press(mkPause)
      of "stop": press(mkStop)
      of "nexttrack": press(mkNext)
      of "previoustrack": press(mkPrevious)
      of "seekto": press(mkSeekTo, ms)
      of "seekbackward": press(mkSeekBy, -10000)
      of "seekforward": press(mkSeekBy, 10000)
      else: discard

else:
  proc tell(old: NowPlaying; first: bool) = discard
  proc untell() = discard
  proc pump() = discard

# ---- for every system -------------------------------------------------------------------------------

when not declared(mediaSessionBusName):
  proc mediaSessionBusName*(): string = ""
    ## The bus name the app's controls have on D-Bus: "" here (D-Bus is
    ## Linux's and the BSDs'). (Retro Designer lists it on every system.)

var hooked = false

proc sessionFrame() {.nimcall.} = pump()

proc hook() =
  if not hooked:
    hooked = true
    beginFrameHooks.add sessionFrame
    nameFrameHook(sessionFrame, "the media session")   # (0.99.36: the frame report names it)

proc setNowPlaying*(np: NowPlaying) =
  ## What the app plays, for the system's media controls; the controls'
  ## presses come in `mediaKeys`. Call it when it changes, or every frame:
  ## the system is told only what changed (a position that keeps time with
  ## the playing is not news).
  hook()
  if active and same(np, current) and np.positionMs != current.positionMs:
    # (only the position: kept for the next look, not sent)
    if abs(np.positionMs - positionNow()) < 1500:
      return
  if active and same(np, current) and np.positionMs == current.positionMs: return
  let old = current
  let first = not active
  current = np
  posAt = epochTime()
  active = true
  tell(old, first)

proc endNowPlaying*() =
  ## The app plays nothing now: the system's controls let it go.
  if not active: return
  active = false
  current.playing = false
  untell()

proc mediaKeys*(): seq[MediaKeyEvent] =
  ## What the system's media controls asked since the last frame (the lock
  ## screen, the media keys of a keyboard or a headset, the desktop's media
  ## applet). Empty (and nothing made) when nothing was pressed.
  hook()
  pump()
  if pending.len > 0: swap(result, pending)

# ---- what the OTHER apps play --------------------------------------------------------------------

type
  MediaSession* = object
    ## Another app's media session: what plays in it, how far, and the buttons it takes
    ## (`mediaSessions`).
    id*: string                ## the app's: its package (Android), its MPRIS name (Linux), its
                               ## AppUserModelId (Windows)
    app*: string               ## the app's name
    title*, artist*, album*: string
    durationMs*, positionMs*: int  ## its length and where it is (when it was read)
    playing*: bool
    canPlay*, canPause*, canNext*, canPrevious*, canSeek*: bool
    actions*: seq[tuple[id, label: string]]  ## its own buttons (Android: a like, a shuffle;
                                             ## their icons: `sessionActionIcon`) -- 0.99.15:
                                             ## its notification's buttons too, ids "n:0"...
    artUrl*: string            ## where its picture is (Linux: often a file:// or http:// address)
    speed*: float              ## how fast it plays (1 normal; 0 paused) -- 0.87
    readAt*: float             ## when `positionMs` was true (epochTime): `sessionPositionNow`
    volume*, volumeMax*: int   ## its own volume, of so many steps (Android; 0, 0 not told)
    canSetVolume*: bool        ## ... and it can be set (`setSessionVolume`)
    artStamp*: int64           ## (0.99.29) moves when its picture does: `sessionArt` asked again
                               ## then, not polled (Android: its size and some of its pixels;
                               ## Linux: its address; 0 not told -- Windows: ask when the title moves)

when not defined(macosx):
  proc windowsAppName(id: string): string =
    ## (Windows: an app's AppUserModelId -- "Spotify.exe", "308046B0AF4A39CB",
    ## "Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic" -- as its name)
    result = id[id.rfind('!') + 1 .. ^1]
    if result.toLowerAscii.endsWith(".exe"): result.setLen(result.len - 4)
    elif '!' in id: result = result[result.rfind('.') + 1 .. ^1]

when defined(windows):
  include othersessions_win

proc canSeeSessions*(): bool =
  ## The other apps' media sessions can be read: on Android the user allowed the app
  ## "Notification access" (`askToSeeSessions`; an APK made with `retroapk --media-sessions`);
  ## on Linux and BSD a session bus (MPRIS); Windows 10 (1809) and later (0.99.11); elsewhere not
  ## (macOS, iOS, the web).
  when androidApp: systemCall("sessions.allowed", "") == "1"
  elif defined(windows): manager() != nil
  elif not (defined(windows) or defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
    getEnv("DBUS_SESSION_BUS_ADDRESS").len > 0 or getEnv("XDG_RUNTIME_DIR").len > 0
  else: false

var notifiedNow: seq[string]   # (the last answer: given each frame, not copied)

proc notifiedPackages*(): lent seq[string] =
  ## (0.99.40, Android) The packages with a notification now -- not a group's summary, not one
  ## whose channel keeps it off the icons --: a launcher's dots on its apps. It needs the same
  ## "Notification access" as the sessions (`canSeeSessions`, `askToSeeSessions`); none without
  ## it, and elsewhere. Cheap: ask it each frame (Android tells the app when they change; nothing
  ## is copied).
  when androidApp:
    var asked {.global.}: JavaAsked
    if askJava(asked, 60_000):
      let r = systemCall("sessions.notified", "")
      notifiedNow = if r.len == 0 or r == "\0": @[] else: r.split('\x01')
  notifiedNow

proc askToSeeSessions*() =
  ## Android: opens the system's page where the user gives the app "Notification access" (it
  ## reads no notification: the system gives the media sessions only to such an app).
  when androidApp: discard systemCall("sessions.ask", "")

when not (androidApp or defined(windows) or defined(macosx) or defined(ios) or
          defined(js) or defined(wasm)):
  var others: DBusConn             # (its own connection: the app's own player's stays apart)

  proc otherBus(): DBusConn =
    if others == nil or others.fd < 0: others = sessionBus()
    others

  proc readMeta(r: var DBusReader; s: var MediaSession) =
    ## (an MPRIS Metadata a{sv}: the parts that are read)
    let n = int(r.u32())
    r.align(8)
    let stop = r.pos + n
    while r.pos < stop and not r.bad:
      r.align(8)
      let key = r.str()
      let sig = r.sig()
      case sig
      of "s", "o":
        let v = r.str()
        case key
        of "xesam:title": s.title = v
        of "xesam:album": s.album = v
        of "mpris:artUrl": s.artUrl = v
        else: discard
      of "as":
        let m = int(r.u32())
        let e = r.pos + m
        var names: seq[string]
        while r.pos < e and not r.bad: names.add r.str()
        if key == "xesam:artist": s.artist = names.join(", ")
      of "x", "t":
        let v = int(cast[int64](r.u64()))
        if key == "mpris:length": s.durationMs = v div 1000
      of "i", "u":
        let v = int(r.i32())
        if key == "mpris:length": s.durationMs = v div 1000
      else: r.skip(sig)

  proc mprisSessions(): seq[MediaSession] =
    let c = otherBus()
    if c == nil or c.fd < 0: return
    let names = c.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                           "ListNames", timeoutMs = 400)
    if names.kind != dkMethodReturn: return
    var r = names.reader
    let n = int(r.u32())
    let stop = r.pos + n
    var players: seq[string]
    while r.pos < stop and not r.bad:
      let name = r.str()
      if name.startsWith("org.mpris.MediaPlayer2.") and name != busName: players.add name
    for name in players:
      var s = MediaSession(id: name, app: name["org.mpris.MediaPlayer2.".len .. ^1])
      var w: DBusWriter
      w.str(PlayerIface)
      let m = c.callWait(name, ObjPath, PropsIface, "GetAll", "s", w.buf, timeoutMs = 300)
      if m.kind != dkMethodReturn: continue
      var q = m.reader
      let k = int(q.u32())
      q.align(8)
      let e = q.pos + k
      while q.pos < e and not q.bad:
        q.align(8)
        let key = q.str()
        let sig = q.sig()
        if sig == "a{sv}" and key == "Metadata": readMeta(q, s)
        elif sig == "s" and key == "PlaybackStatus": s.playing = q.str() == "Playing"
        elif sig == "x" and key == "Position": s.positionMs = int(cast[int64](q.u64()) div 1000)
        elif sig == "d" and key == "Rate": s.speed = cast[float64](q.u64())
        elif sig == "d" and key == "Volume":
          s.volume = int(cast[float64](q.u64()) * 100 + 0.5)
          s.volumeMax = 100
        elif sig == "b":
          let v = q.boolean()
          case key
          of "CanPlay": s.canPlay = v
          of "CanPause": s.canPause = v
          of "CanGoNext": s.canNext = v
          of "CanGoPrevious": s.canPrevious = v
          of "CanSeek": s.canSeek = v
          else: discard
        else: q.skip(sig)
      var w2: DBusWriter
      w2.str(RootIface)
      w2.str("Identity")
      let idm = c.callWait(name, ObjPath, PropsIface, "Get", "ss", w2.buf, timeoutMs = 200)
      if idm.kind == dkMethodReturn:
        var t = idm.reader
        let v = t.variant()
        if v.ok and v.text.len > 0: s.app = v.text
      if not s.playing: s.speed = 0
      elif s.speed <= 0: s.speed = 1
      s.readAt = epochTime()
      if s.artUrl.len > 0: s.artStamp = int64(hash(s.artUrl)) or 1   # (0.99.29: its address)
      result.add s

proc mediaSessions*(): seq[MediaSession] =
  ## The media sessions of the other apps now -- a music app, a podcast, a video in a browser --
  ## each with what plays, where it is and the buttons it takes: Android (its listener, the user
  ## allowed: `canSeeSessions`), Linux and BSD (MPRIS players on the session bus) and Windows 10
  ## and later (0.99.11: the system's media sessions -- no app's own buttons, no volume); empty
  ## elsewhere. It asks the system each time: once a second is often enough (a position goes on
  ## by itself while it plays). The app's own session is not among them (Windows: it is).
  when androidApp:
    let raw = systemCall("sessions.list", "")
    if raw.len == 0: return
    for rec in raw.split('\x02'):
      let f = rec.split('\x01')
      if f.len < 12: continue
      var s = MediaSession(id: f[0], app: f[1], title: f[2], artist: f[3], album: f[4])
      s.durationMs = (try: parseInt(f[5]) except ValueError: 0)
      let pos = (try: parseBiggestInt(f[6]) except ValueError: 0)
      let state = (try: parseInt(f[8]) except ValueError: 0)
      let acts = (try: parseBiggestInt(f[9]) except ValueError: 0)
      s.playing = state == 3
      s.positionMs = int(pos)               # (where it is as it was read)
      s.canPlay = (acts and 4) != 0 or (acts and 512) != 0
      s.canPause = (acts and 2) != 0 or (acts and 512) != 0
      s.canNext = (acts and 32) != 0
      s.canPrevious = (acts and 16) != 0
      s.canSeek = (acts and 256) != 0
      if f[10].len > 0:
        for a in f[10].split('\x03'):
          let eq = a.find('=')
          if eq > 0: s.actions.add (a[0 ..< eq], a[eq + 1 .. ^1])
      s.speed = if s.playing: (try: parseFloat(f[7]) except ValueError: 1.0) else: 0.0
      s.readAt = epochTime()
      if f.len > 12:
        let v = f[12].splitWhitespace
        if v.len >= 3:
          s.volume = (try: parseInt(v[0]) except ValueError: 0)
          s.volumeMax = (try: parseInt(v[1]) except ValueError: 0)
          s.canSetVolume = v[2] == "1"
      if f.len > 13: s.artStamp = (try: parseBiggestInt(f[13]) except ValueError: 0'i64)
      result.add s
  elif defined(windows): winSessions()
  elif not (defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
    mprisSessions()
  else:
    @[]

proc sessionArt*(s: MediaSession; most = 1024): string =
  ## The session's picture, its file's bytes (a PNG or a JPEG: `pictureFromBytes` of
  ## retroui/imaging, 0.99.17); "" when it has none or it is on the web (Linux: `artUrl`, for
  ## the app to fetch). Windows: read from the system each time (keep it while the title is the
  ## same). `most` (0.99.51): on Android made no larger than so many pixels a side (512 before) --
  ## as large as it is shown is enough. Android itself keeps a picture an app hands it at 320 dp
  ## a side; one it names by its address comes as large as it is.
  when androidApp:
    systemCall("sessions.art", s.id & "\t" & $clamp(most, 16, 4096))
  elif defined(windows): winArt(s.id)
  elif not (defined(windows) or defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
    if s.artUrl.startsWith("file://"):
      try: readFile(decodeUrl(s.artUrl[7 .. ^1])) except IOError, OSError: ""
    else: ""
  else: ""

proc pressSession*(s: MediaSession; key: MediaKey; ms = 0) =
  ## Presses one of the session's buttons: play, pause, play or pause, stop, next, previous;
  ## `mkSeekTo` goes to `ms`, `mkSeekBy` on (or back) by `ms`.
  when androidApp:
    let what = case key
      of mkPlay: "play"
      of mkPause: "pause"
      of mkPlayPause: "toggle"
      of mkStop: "stop"
      of mkNext: "next"
      of mkPrevious: "previous"
      of mkSeekTo: "seek"
      of mkSeekBy: "seek"
      of mkRaise: ""
    if what.len == 0: return
    let to = if key == mkSeekBy: max(0, s.positionMs + ms) else: ms
    discard systemCall("sessions.press", s.id & "\t" & what & "\t" & $to)
  elif defined(windows): winPress(s.id, key, ms, s.positionMs)
  elif not (defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
    let c = otherBus()
    if c == nil or c.fd < 0: return
    case key
    of mkPlay, mkPause, mkPlayPause, mkStop, mkNext, mkPrevious:
      let member = case key
        of mkPlay: "Play"
        of mkPause: "Pause"
        of mkPlayPause: "PlayPause"
        of mkStop: "Stop"
        of mkNext: "Next"
        else: "Previous"
      c.call(s.id, ObjPath, PlayerIface, member, noReply = true)
    of mkSeekTo, mkSeekBy:
      let by = if key == mkSeekBy: ms else: ms - s.positionMs
      var w: DBusWriter
      w.pad(8)
      for k in 0 .. 7: w.buf.add char((int64(by) * 1000 shr (8 * k)) and 0xFF)
      c.call(s.id, ObjPath, PlayerIface, "Seek", "x", w.buf, noReply = true)
    of mkRaise:
      c.call(s.id, ObjPath, RootIface, "Raise", noReply = true)
  else:
    discard

proc sessionPositionNow*(s: MediaSession): int =
  ## Where the session is now: as it was read, on since then at its speed while it plays -- for
  ## a bar that moves between reads (0.87).
  if s.speed <= 0 or s.readAt <= 0: return s.positionMs
  let p = s.positionMs + int((epochTime() - s.readAt) * 1000 * s.speed)
  if s.durationMs > 0: min(p, s.durationMs) else: p

proc sessionAppIcon*(s: MediaSession): string =
  ## The playing app's icon, PNG bytes (`pictureFromBytes`, retroui/imaging); "" none (Android; 0.87).
  when androidApp:
    let r = systemCall("sessions.appIcon", s.id)
    if r == "\0": "" else: r
  else: ""

proc sessionActionIcon*(s: MediaSession; action: string): string =
  ## The icon of one of the session's own buttons (`MediaSession.actions`: its `id`), PNG bytes,
  ## from the app's own pictures; "" none (Android; 0.87).
  when androidApp:
    let r = systemCall("sessions.actionIcon", s.id & "\t" & action)
    if r == "\0": "" else: r
  else: ""

proc openSessionApp*(s: MediaSession): bool {.discardable.} =
  ## Brings up the playing app -- its own page for what plays (Android), its window (Linux:
  ## MPRIS's Raise). 0.87.
  when androidApp:
    systemCall("sessions.open", s.id) == "1"
  elif not (defined(windows) or defined(macosx) or defined(ios) or defined(js) or defined(wasm)):
    pressSession(s, mkRaise)
    true
  else: false

proc setSessionVolume*(s: MediaSession; v: int): bool {.discardable.} =
  ## The session's own volume, 0 .. `volumeMax` (when `canSetVolume`). Android; 0.87.
  when androidApp:
    s.canSetVolume and systemCall("sessions.volume", s.id & "\t" & $clamp(v, 0, s.volumeMax)) == "1"
  else: false

proc pressSessionAction*(s: MediaSession; action: string) =
  ## Presses one of the session's own buttons (`MediaSession.actions`: its `id`). Android.
  ## (0.99.15) An id "n:<i>" is a button of the playing app's notification: its own intent sent.
  ##
  ## Another app's player, all from here (0.99.15: what Now Playing kept Java of its own for): its
  ## volume (`setSessionVolume`, `volume`, `volumeMax`), its app's icon (`sessionAppIcon`), its own
  ## buttons and its notification's (`actions`, `pressSessionAction`, `sessionActionIcon`), its
  ## picture -- a bitmap, or a content:// or web address of one (`sessionArt`) --, the app opened
  ## (`openSessionApp`).
  when androidApp:
    discard systemCall("sessions.press", s.id & "\t" & "custom" & "\t" & action)
