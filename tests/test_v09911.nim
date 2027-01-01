## 0.99.11: less memory, the GPU faster, the same features on more systems -- what can run
## without a window: the app at rest letting go of what is not on the screen (`restTrimMs`), the
## drawing's budgets by the device's memory, a picture the GPU holds kept once (`releasePixels`);
## by the CPU, then by the GPU (EGL off the screen, or the backend RETRO_TEST_GPU_API names).

import std/[os, strutils, monotimes, times, math]
import retroui/uirelays/[coords, eglload, screen]
import retroui
import retroui/[picture, jpeg, memwatch, frameprof, imaging]
import retroui/widgets {.all.}
import retroui/wallpaper {.all.}
when not defined(macosx): import retroui/mediasession {.all.}
import retroui/timezones {.all.}
import retroui/wintoast
import retroui/notifyat {.all.}
import retroui/[videotexture, mediaplayer, media]
import retroui/bgcheck {.all.}
import retroui/desktop {.all.}
when defined(linux):
  import std/[osproc, streams]
  import retroui/uirelays/dbus
import harness

const MB = 1024'i64 * 1024

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc hex(p: uint32): string = toHex(p and 0xFFFFFF, 6)

# (the desktops' wallpaper: GNOME's setting, KDE's file)
check fileOfUri("'file:///home/me/Pictures/a%20b.jpg'\n") == "/home/me/Pictures/a b.jpg" and
      fileOfUri("''") == "" and fileOfUri("/tmp/x+y.png") == "/tmp/x+y.png",
      "a desktop's wallpaper setting read as its file's path"
check plasmaWallpaper("[Containments][1]\nplugin=org.kde.plasma.folder\n" &
                      "[Containments][1][Wallpaper][org.kde.image][General]\nImage=file:///usr/share/wallpapers/Next/\n" &
                      "[Containments][2][Wallpaper][org.kde.image][General]\nImage=/b.png\n") ==
        "/usr/share/wallpapers/Next/" and plasmaWallpaper("[General]\nImage=/no.png\n") == "",
      "KDE Plasma's wallpaper read from its desktop's file (the first desktop's; none elsewhere)"
when not defined(macosx):
  check windowsAppName("Spotify.exe") == "Spotify" and windowsAppName("msedge.EXE") == "msedge" and
        windowsAppName("Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic") == "ZuneMusic" and
        windowsAppName("308046B0AF4A39CB") == "308046B0AF4A39CB",
        "Windows: a media session's app named from its AppUserModelId"
check toastXml("Tea & cake", "<ready>", ["Eat", "Later\x01"], 7) ==
        "<toast launch=\"7:-1\"><visual><binding template=\"ToastGeneric\"><text>Tea &amp; cake</text>" &
        "<text>&lt;ready&gt;</text></binding></visual><actions>" &
        "<action content=\"Eat\" arguments=\"7:0::456174\" activationType=\"foreground\"/>" &
        "<action content=\"Later\" arguments=\"7:1::4C6174657201\" activationType=\"foreground\"/></actions></toast>" and
      scheduleId("alarm-1", 3).len == 12 and scheduleId("alarm-1", 3).startsWith(scheduleId("alarm-1")[0 .. 9]),
      "Windows: a toast's XML (its text escaped, its buttons each named by the toast and its place -- 0.99.12: " &
        "their tag and text too)"

# (a notification at a time, in the system's schedule: systemd's calendar, launchd's job)
block:
  let at = dateTime(2027, mMar, 9, 6, 30, 0, zone = local()).toTime.toUnix
  let weekdays = 1 or 2 or 4 or 8 or 16                       # (Monday .. Friday)
  check calendarSpec(at, 0) == "2027-03-09 06:30:00" and
        calendarSpec(at, weekdays or 64) == "Mon,Tue,Wed,Thu,Fri,Sun *-*-* 06:30:00" and
        jobName("a/b c").endsWith("-a_2Fb_20c") and jobName("x").startsWith("retro-notify-"),
        "Linux: a systemd timer's calendar, once or each week on its days, and its plain name"
  let once = launchdPlist("retro-notify-x", "/p.plist", ("x", at, 0, "Tea & <cake>", "now", false))
  let weekly = launchdPlist("retro-notify-x", "/p.plist", ("x", at, 64 or 1, "T", "B", false))
  check "<string>Tea &amp; &lt;cake&gt;</string>" in once and "<key>Month</key><integer>3</integer>" in once and
        "<key>Day</key><integer>9</integer>" in once and "launchctl remove" in once and
        "<key>Weekday</key><integer>1</integer>" in weekly and "<key>Weekday</key><integer>0</integer>" in weekly and
        "launchctl remove" notin weekly and "<key>Hour</key><integer>6</integer>" in weekly,
        "macOS: a launchd job that shows it once (then goes), or each week on its days"

# (a background check on a desktop: the system starts the program for it)
block:
  let (service, timer) = systemdUnits("/opt/my app/mail", 30)
  let job = launchdCheck("retro-check-mail", "/Applications/Mail & Co.app/Contents/MacOS/mail", 15)
  check "ExecStart=\"/opt/my app/mail\" --retro-background-check" in service and
        "OnUnitActiveSec=30min" in timer and "WantedBy=timers.target" in timer and
        "<string>/Applications/Mail &amp; Co.app/Contents/MacOS/mail</string><string>--retro-background-check</string>" in job and
        "<key>StartInterval</key><integer>900</integer>" in job and checkName() == "retro-check-" & getAppFilename().splitFile.name,
        "a desktop's background check: a systemd timer's units, a launchd job, the program started with its flag"

# (Windows' time zones, from ICU: here this system's ICU, beside its zone files)
if icuZone("Asia/Muscat") == nil:
  echo "  --   no ICU here: the zones from ICU not tried"
else:
  var same = true
  for name in ["America/New_York", "Europe/London", "Australia/Lord_Howe", "Asia/Kathmandu",
               "America/Sao_Paulo", "Asia/Muscat"]:
    let z = icuZone(name)
    for t in [dateTime(2026, mJan, 15, 12, 0, 0, zone = utc()), dateTime(2026, mJul, 15, 12, 0, 0, zone = utc()),
              dateTime(1999, mMar, 28, 1, 30, 0, zone = utc()), dateTime(2040, mOct, 1, 0, 0, 0, zone = utc())]:
      let a = infoAt(z, t.toTime.toUnix)
      if z == nil or a.off != utcOffsetAt(name, t.toTime) or a.dst != summerTimeAt(name, t.toTime):
        same = false
        echo "  ", name, " ", t, ": ICU ", a, ", the file ", utcOffsetAt(name, t.toTime)
  check same and icuZone("Mars/Olympus") == nil and "Asia/Muscat" in icuNames(),
        "a zone from ICU (Windows' way) as from its file: offsets and summer times, 1999 to 2040"

# (the drawing's budgets follow the device's memory)
check gpuTextureBudget == int(cacheBudget(0.015, 32 * MB, 160 * MB)) and
      smallCopyBudget == cacheBudget(0.005, 8 * MB, 32 * MB) and
      glyphCacheBudget == int(cacheBudget(0.0015, 4 * MB, 8 * MB)),
      "the GPU's textures, the small copies, the glyphs: budgets by the device's memory (" &
      $(gpuTextureBudget div MB) & ", " & $(smallCopyBudget div MB) & ", " & $(glyphCacheBudget div MB) & " MB)"

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)

let dir = getTempDir() / "retro-v09911"
removeDir(dir)
createDir(dir)
proc photo(seed: int): Bitmap =
  result = newBitmap(320, 240)
  for i in 0 ..< result.px.len:
    result.px[i] = 0xFF000000'u32 or uint32((i * 7 + seed * 50) and 255) shl 16 or uint32(seed * 90 and 255)
  changed(result)
writeFile(dir / "a.jpg", encodeJpeg(photo(1), 90))

var page = 0
var hotHits = 0
var paneH = 120
var turn = 0.0
let picA = photo(2)
let smooth = newBitmap(280, 200)          # (drawn at its size: the CPU's pixels and the GPU's the same)
for y in 0 ..< 200:
  for x in 0 ..< 280: smooth.px[y * 280 + x] = 0xFF000000'u32 or uint32(x * 255 div 280) shl 16 or uint32(y) shl 8 or 160
changed(smooth)
let picB = photo(3)
fakeDriver()
view = proc () =
  fill(rect(0, 0, W, H), color(30, 30, 34))
  case page
  of 0: drawBitmap(rect(10, 10, 320, 240), picA)
  of 1: drawBitmap(rect(10, 10, 320, 240), picB)
  of 2: glassMaterial(rect(20, 20, 300, paneH), show = gsSolid)
  of 4:
    # (shapes that change each frame: their corners, their blur, a hand turning, a dial's value)
    let k = turn
    roundRect(rect(20, 20, 200, 120), 10 + 20 * k, color(40, 120, 220))
    roundFrame(rect(240, 20, 180, 120), 30 * k + 4, 3 + 3 * k, color(240, 240, 240), smooth = true)
    softRoundRect(rect(450, 30, 160, 100), 16, 8 + 20 * k, color(0, 0, 0, 160))
    roundRectShaded(rect(20, 160, 200, 100), 24, color(250, 200, 60), color(200, 60, 40))
    thickLine(330, 260, 330 + 110 * cos(k * 6), 260 + 110 * sin(k * 6), 6, color(230, 80, 80))
    arc(530, 260, 80, -PI / 2, -PI / 2 + 2 * PI * (0.1 + 0.8 * k), 14, color(80, 220, 120))
    arc(530, 260, 50, PI / 4, PI * (0.5 + k), 10, color(220, 220, 80), round = false)
  of 5:
    # (the glass material: a squircle's pane with an accent's glow, a light one, one see-through)
    fill(rect(0, 0, W, H), color(40, 44, 52))
    glassMaterial(rect(20, 20, 300, paneH), accent = color(46, 209, 106), show = gsSolid)
    glassMaterial(rect(340, 20, 260, 160), radius = 24, show = gsClear)
    let keep = glassRecipeDark
    glassRecipeDark = glassRecipeLight
    glassMaterial(rect(60, 220, 520, 200), accent = color(240, 120, 40), show = gsSolid)
    glassRecipeDark = keep
  of 6:
    # (pictures in rounded and squircle corners, a card's content masked: by the shader on the GPU)
    fill(rect(0, 0, W, H), color(250, 250, 252))
    drawBitmap(rect(20, 20, 280, 200), smooth, 36)
    drawBitmap(rect(320, 20, 280, 200), smooth, 60, squircle = true)
    beginMask(rect(40, 250, 280, 180), 28)            # (a card: a photo at its top, its ground below)
    drawBitmap(rect(40, 250, 280, 90), smooth)
    fill(rect(40, 340, 280, 90), color(30, 90, 200))
    endMask()
    beginMask(rect(340, 250, 280, 180), 28)           # (a photo over its ground: two in its corners --
    fill(rect(340, 250, 280, 180), color(30, 90, 200))  # its mask's copies)
    drawBitmap(rect(340, 250, 280, 90), smooth)
    endMask()
  of 7: discard drawVideoTexture("clip", "tests/data/media/clip.avi", rect(20, 20, 200, 150))
  of 8:
    if globalHotkey("Ctrl+Alt+N"): inc hotHits
  else: pictureAt(rect(10, 10, 320, 240), dir / "a.jpg", fit = pfCover)
startApp("v0.99.11", W, H)
setGpuMode(gmCpu)

proc rest() =
  ## (time passes with nothing new shown: the rest's frame trims)
  harness.ticks += restTrimMs + 100
  invalidate()
  run(1)
  harness.ticks += restTrimMs + 100
  run(1)

# (the glass material's pictures of other sizes, let go of at rest; the one shown kept)
page = 2
for h in [100, 110, 120, 130]:
  paneH = h
  run(2)
check materialPics.len >= 4, "a pane resized: a picture of the material for each size (" & $materialPics.len & ")"
rest()
check materialPics.len == 1, "at rest: only the one shown kept (" & $materialPics.len & ")"

# (the glass material: the CPU's picture of it, kept to compare with the GPU's shader)
page = 5
paneH = 140
invalidate()
run(2)
var cpuGlass = newSeq[uint32](W * H)
for y in 0 ..< H:
  for x in 0 ..< W: cpuGlass[y * W + x] = px(x, y)

# (pictures in rounded corners: the CPU's mask, kept to compare with the GPU's shader)
page = 6
invalidate()
run(2)
var cpuRounded = newSeq[uint32](W * H)
for y in 0 ..< H:
  for x in 0 ..< W: cpuRounded[y * W + x] = px(x, y)
check (cpuRounded[21 * W + 21] and 0xFFFFFF) == 0xFAFAFC'u32 and (cpuRounded[251 * W + 41] and 0xFFFFFF) == 0xFAFAFC'u32,
      "the CPU: the pictures' and the card's corners cut round"

# (shapes drawn exactly: the CPU's pixels, kept to compare with the GPU's)
page = 4
var cpuShapes: seq[seq[uint32]]
for k in [0.2, 0.55, 0.9]:
  turn = k
  invalidate()
  run(2)
  var shot = newSeq[uint32](W * H)
  for y in 0 ..< H:
    for x in 0 ..< W: shot[y * W + x] = px(x, y)
  cpuShapes.add shot
var arcPx, linePx = 0
for p in cpuShapes[1]:
  if p == 0x50DC78'u32: inc arcPx
  if p == 0xE65050'u32: inc linePx
check arcPx > 2000 and linePx > 400, "the CPU draws a growing arc and a turning line exactly (" & $arcPx & ", " &
      $linePx & " pixels)"

# (Wayland's desktop shortcuts: the portal asked -- a stand-in for it on a bus of the test's own)
when defined(linux):
  if findExe("dbus-daemon").len == 0:
    echo "  --   no dbus-daemon: the shortcuts portal not tried"
  else:
    let daemon = startProcess(findExe("dbus-daemon"), args = ["--session", "--nofork", "--print-address=1"],
                              options = {})
    putEnv("DBUS_SESSION_BUS_ADDRESS", daemon.outputStream.readLine().strip)
    putEnv("WAYLAND_DISPLAY", "wayland-test")
    let fake = connectBus(getEnv("DBUS_SESSION_BUS_ADDRESS"))
    block:
      var w: DBusWriter
      w.str("org.freedesktop.portal.Desktop")
      w.u32(4)
      doAssert fake.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                             "RequestName", "su", w.buf).kind == dkMethodReturn
    var bound: seq[string]
    var session = ""
    var serving = true
    proc respond(sender, token: string; results: openArray[(string, string)]) =
      var w: DBusWriter
      w.u32(0)
      let a = w.beginArray(8)
      for (k, v) in results:
        w.struct()
        w.str(k)
        w.sig("o")
        w.str(v)
      w.endArray(a)
      fake.signal("/org/freedesktop/portal/desktop/request/" & sender[1 .. ^1].replace('.', '_') & "/" & token,
                  "org.freedesktop.portal.Request", "Response", "ua{sv}", w.buf)
    proc serve() =
      for m in fake.receive():
        if m.kind != dkMethodCall: continue
        var r = m.reader()
        var w: DBusWriter
        w.str("/org/freedesktop/portal/desktop/request/x")
        fake.reply(m, "o", w.buf)
        case m.member
        of "CreateSession":
          session = "/org/freedesktop/portal/desktop/session/1/retro"
          respond(m.sender, "retrosession", [("session_handle", session)])
        of "BindShortcuts":
          discard r.str()
          let n = int(r.u32())
          r.align(8)
          let stop = r.pos + n
          while r.pos < stop and not r.bad:
            r.align(8)
            bound.add r.str()
            let dn = int(r.u32())
            r.align(8)
            r.pos += dn
        else: discard
    var server = proc () {.closure.} = (if serving: serve())
    page = 8
    var guard = 0
    while bound.len == 0 and guard < 200:
      server()
      invalidate()
      run(1)
      sleep(5)
      inc guard
    check bound.len == 1 and bound[0].startsWith("retro-") and portalTrigger("Ctrl+Alt+N") == "CTRL+ALT+n" and
          portalTrigger("Super+Shift+F5") == "LOGO+SHIFT+F5",
          "Wayland: a desktop shortcut asked of the portal -- its session made, the shortcut bound (" & $bound & ")"
    block:
      var w: DBusWriter
      w.str(session)
      w.str(bound[0])
      w.u64(12345)
      let a = w.beginArray(8)
      w.endArray(a)
      fake.signal(session, "org.freedesktop.portal.GlobalShortcuts", "Activated", "osta{sv}", w.buf)
    guard = 0
    while hotHits == 0 and guard < 200:
      invalidate()
      run(1)
      sleep(5)
      inc guard
    check hotHits == 1, "...and pressed: globalHotkey true in that frame"
    serving = false
    daemon.terminate()
    daemon.close()
    page = 0

# (a video drawn as the kit's own picture off Android: the system's player -- GStreamer, which plays
# the test's AVI; Linux only, as test_media)
if not (defined(linux) and playerAvailable() and videoPlaysInWindow()):
  echo "  --   no GStreamer here: drawVideoTexture off Android not tried"
else:
  gstAudioSink = "fakesink"
  page = 7
  proc pictured(): bool =
    for y in 30 ..< 160:
      for x in 30 ..< 210:
        if (px(x, y) and 0xFFFFFF) != 0x1E1E22'u32: return true
  var guard = 0
  while (not pictured() or videoTextureState("clip").durationMs == 0) and guard < 300:
    invalidate()
    run(1)
    sleep(10)
    inc guard
  let st = videoTextureState("clip")
  check pictured() and st.durationMs in 900 .. 1100 and st.error == "",
        "drawVideoTexture off Android: the system's player's pictures drawn as the kit's (" & $st & ")"
  block:
    # (0.99.62: the picture it shows, as pixels of the caller's own)
    let whole = videoPicture("clip")
    let small = videoPicture("clip", w = 40, h = 40)
    check whole != nil and whole.w > 40 and whole.px.len == whole.w * whole.h and
          small != nil and max(small.w, small.h) == 40 and abs(small.w * whole.h - small.h * whole.w) <= max(whole.w, whole.h),
          "videoPicture: the picture it shows now, whole or as it fits"
    let was = whole.px
    for _ in 1 .. 10:
      invalidate()
      run(1)
      sleep(10)
    check whole.px == was and videoPicture("no such clip") == nil, "... the caller's own, as the video goes on"
  guard = 0
  while not videoTextureState("clip").ended and guard < 400:
    invalidate()
    run(1)
    sleep(10)
    inc guard
  check videoTextureState("clip").ended and not videoTextureState("clip").playing, "...played to its end"
  closeVideoTexture("clip")

if not gpuHere:
  echo "test_v09911: ", passed, " checks passed (the GPU's skipped: no OpenGL here)"
  quit 0

setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu(), "the GPU draws"

# (the same shapes by their shaders: the CPU's pixels, nothing sent to the GPU as they change)
page = 4
var worst = 0
var off = 0
for i, k in [0.2, 0.55, 0.9]:
  turn = k
  invalidate()
  run(2)
  let g = gpuSnapshot()
  for j in 0 ..< W * H:
    var d = 0
    for sh in [0, 8, 16]: d = max(d, abs(int((g[j] shr sh) and 255) - int((cpuShapes[i][j] shr sh) and 255)))
    worst = max(worst, d)
    if d > 3: inc off
check off <= 20, "rounded shapes, frames, shadows, a shaded card, a line, arcs: the GPU's as the CPU's (" &
      $off & " off, worst " & $worst & ")"
startFrameReport()
for f in 0 ..< 12:
  turn = f / 12
  run(1)
var sent = 0.0
for fr in lastFrames():
  for c in fr.counters:
    if c.name == "GPU atlas uploads": sent += c.value
stopFrameReport()
check sent == 0, "corners, blurs, a turning line and a growing arc each frame: nothing sent to the GPU (" &
      $sent & " uploads)"

# (the glass material by its shader: the CPU's picture's pixels, nothing sent as a pane grows)
page = 5
paneH = 140
invalidate()
run(2)
block:
  let g = gpuSnapshot()
  var worst, off = 0
  for j in 0 ..< W * H:
    var d = 0
    for sh in [0, 8, 16]: d = max(d, abs(int((g[j] shr sh) and 255) - int((cpuGlass[j] shr sh) and 255)))
    worst = max(worst, d)
    if d > 3: inc off
  check off <= 30, "the glass material by the GPU's shader: the CPU's picture of it (" & $off & " off, worst " &
        $worst & ")"
  startFrameReport()
  for f in 0 ..< 10:
    paneH = 100 + 6 * f
    run(1)
  var sent = 0.0
  for fr in lastFrames():
    for c in fr.counters:
      if c.name in ["GPU picture pixels sent", "GPU atlas uploads"]: sent += c.value
  stopFrameReport()
  check sent == 0, "a pane of it growing each frame: no picture made or sent (" & $sent & ")"

# (pictures and a card's ground in rounded corners: the shader rounds them, nothing copied)
page = 6
startFrameReport()
invalidate()
run(2)
var copied = 0.0
for fr in lastFrames():
  for c in fr.counters:
    if c.name == "GPU masks' corners copied": copied += c.value
stopFrameReport()
block:
  let g = gpuSnapshot()
  var worst, off = 0
  for j in 0 ..< W * H:
    var d = 0
    for sh in [0, 8, 16]: d = max(d, abs(int((g[j] shr sh) and 255) - int((cpuRounded[j] shr sh) and 255)))
    worst = max(worst, d)
    if d > 3: inc off
  if off > 10:
    var a = newBitmap(W, H)
    var bb = newBitmap(W, H)
    for j in 0 ..< W * H:
      a.px[j] = 0xFF000000'u32 or g[j]
      bb.px[j] = 0xFF000000'u32 or cpuRounded[j]
    savePng(a, getTempDir() / "v11-gpu.png")
    savePng(bb, getTempDir() / "v11-cpu.png")
  check off <= 10 and copied == 1, "pictures and a card in rounded corners by the GPU's shader: the CPU's mask's " &
        "pixels, no corner copied but the card with two in its corners (" & $off & " off, worst " & $worst & ", " &
        $copied & " copied)"

# (a picture's texture not on the screen let go of at rest; the one shown kept)
page = 0
run(3)
page = 1
run(3)
check gpuHolds(picA) and gpuHolds(picB), "two pictures drawn one after the other: both on the GPU"
rest()
check not gpuHolds(picA) and gpuHolds(picB), "at rest: the one not on the screen let go of, the one shown kept"

# (a picture the kit drew from its cache: its pixels let go of once the GPU holds it -- one copy)
page = 3
let t0 = getMonoTime()
while keptPictureBytes() == 0 and (getMonoTime() - t0).inMilliseconds < 15_000:
  run(1)
let decoded = keptPictureBytes()
run(3)
let bytes = keptPictureBytes()
let s1 = gpuSnapshot()
check decoded > 0 and bytes == 0, "a picture drawn by the GPU from the kit's cache: its CPU copy let go of (" &
      $decoded & " bytes, then " & $bytes & ")"
check (s1[100 * W + 100] and 0xFFFFFF) != 0x1E1E22'u32,
      "...still drawn, from the GPU's texture (" & hex(s1[100 * W + 100]) & ")"
let b = pictureBitmap(dir / "a.jpg", 320, 240)
check b == nil or b.pixelsReady, "pictureBitmap never hands the app a picture without its pixels"
# (its texture let go of -- the GPU's caches dropped --: decoded again and shown)
dropDrawingCaches()
var shown = false
let t1 = getMonoTime()
while not shown and (getMonoTime() - t1).inMilliseconds < 15_000:
  invalidate()
  run(1)
  shown = (gpuSnapshot()[100 * W + 100] and 0xFFFFFF) == (s1[100 * W + 100] and 0xFFFFFF)
check shown, "its texture gone too: decoded again and drawn as before"
echo "test_v09911: ", passed, " checks passed"
