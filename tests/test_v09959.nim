## 0.99.59: what a system gives now and then or not at all. No thread to be had -- the work is done all the same --;
## Linux's own sensors (the kernel's files, made here), a webcam's zoom and exposure (its controls, a camera of numbers),
## the desktop asked who is there (polkit's answer, given here over a bus of the test's own); the kit's share sheet
## where the system has none; the packages of an app that asks its owner. And a long justified Arabic paragraph laid
## out in the time a paragraph takes: each letter asked of had copied them all.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times, math, monotimes, osproc, streams, atomics, tables]
import retroui, retroui/[headless, threadstart, background, jobs, offframe, imaging, textengine, rawphoto, linuxpkg]
import retroui/[device, opentypes, msix]
import retroui/macapp
import std/[xmlparser, xmltree, json, strtabs]
import retroui/hardware
when not defined(windows): from std/net import newSocket, bindUnix, close
import retroui/mediagst {.all.}
import retroui/[typeset, frameprof]
import retroui/uirelays/there
import harness
when defined(linux) and not defined(android): import std/posix

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let dir = getTempDir() / "retro-v09959-" & $getCurrentProcessId()
createDir(dir)

# ---- no thread to be had ------------------------------------------------------------------------------------
useHeadless(400, 300)
startApp("v09959", 400, 300)
noThreads.store(true)
var ran = 0
block:
  var t: Thread[void]
  proc nothing() {.thread.} = discard
  check not startThread(t, nothing), "a thread refused is an answer, not an end"
  joinStarted(t)                                    # (nothing to wait for)
  var ts: seq[Thread[void]]
  check startThreads(ts, 4, nothing) == 0 and ts.len == 0, "... a pool's too"
offFrame(proc () {.gcsafe.} = {.cast(gcsafe).}: inc ran)
check ran == 1, "a call into the system: made here"
writeFile(dir / "a.png", encodePng(newBitmap(40, 30, 0xFF336699'u32)))
writeFile(dir / "b.txt", "words")
var picture, listed = 0
discard pictureAsync(dir / "a.png", 40, 30, onDone = proc (r: var TaskResult) {.closure.} = picture = r.w)
discard folderAsync(dir, false, onDone = proc (r: var TaskResult) {.closure.} = listed = r.items.len)
for _ in 0 ..< 200:
  discard beginFrame()
  endFrame()
  if picture > 0 and listed > 0: break
check picture == 40 and listed == 2, "a picture read and a folder listed, between the frames"
let j = job(proc (): int {.gcsafe.} = 7)
for _ in 0 ..< 20:
  discard beginFrame()
  endFrame()
check not j.done, "a job waits for a thread"
noThreads.store(false)
for _ in 0 ..< 600:
  discard beginFrame()
  endFrame()
  if j.done: break
  sleep(5)
check j.done and j.value == 7, "... and runs when there is one again"
stopApp()

# ---- a file saved whole, or not at all ----
block:
  let p = dir / "letter.txt"
  writeWhole(p, "the first words")
  check readFile(p) == "the first words", "a new file"
  writeWhole(p, "")
  check readFile(p) == "", "emptied"
  writeWhole(p, "the old words, kept")
  when defined(linux) and not defined(android):
    setFilePermissions(p, {fpUserRead, fpUserWrite, fpGroupRead})
    createSymlink(p, dir / "link.txt")
    writeWhole(dir / "link.txt", "by its link")
    check readFile(p) == "by its link" and symlinkExists(dir / "link.txt") and
      getFilePermissions(p) == {fpUserRead, fpUserWrite, fpGroupRead}, "by a link: the file itself, its permissions as they were"
    # (what is no file -- a pipe, a device -- is written to: as root another file would stand in /dev/null's place)
    let pipe = dir / "pipe"
    discard mkfifo(cstring(pipe), 0o600)
    let held = posix.open(cstring(pipe), O_RDWR or O_NONBLOCK)
    writeWhole(pipe, "through the pipe")
    var came = newString(64)
    came.setLen(max(0, posix.read(held, addr came[0], 64)))
    discard posix.close(held)
    var st: Stat
    check came == "through the pipe" and posix.stat(cstring(pipe), st) == 0 and S_ISFIFO(st.st_mode), "a pipe is written to, and is one still"
    removeFile(pipe)
    # (a file no longer than 4096 bytes may be written from here on: the disk fills up in the middle)
    var most, was: RLimit
    discard getrlimit(cint(1), was)                 # (RLIMIT_FSIZE)
    most = was
    most.rlim_cur = 4096
    signal(SIGXFSZ, SIG_IGN)
    discard setrlimit(cint(1), most)
    var why = ""
    try: writeWhole(p, repeat("new words ", 100_000))
    except IOError as e: why = e.msg
    discard setrlimit(cint(1), was)
    check why.startsWith("cannot write letter.txt") and readFile(p) == "by its link", "the disk full in the middle: told, the old words there: " & why
    var files: seq[string]
    for kind, f in walkDir(dir): files.add f.extractFilename
    check files.len == 4, "... and nothing left beside it"
    # (not one byte may be written: a small file, whose words are still in the program's buffer as it is closed --
    # nobody was told, `saveSettings` answered true and the settings were gone. From Sultan's apps)
    putEnv("XDG_DATA_HOME", dir / "data")
    var kept: Settings
    kept.put("volume", "7")
    check saveSettings("full", kept) and loadSettings("full").getInt("volume") == 7, "settings kept"
    let small = dir / "small.txt"
    writeFile(small, "small")
    let shm = "/dev/shm/retro-v09959-" & $getCurrentProcessId()      # (another disk, where there is one)
    let otherDisk = dirExists("/dev/shm") and (var a, b: Stat; posix.stat("/dev/shm", a) == 0 and
                                               posix.stat(cstring(dir), b) == 0 and a.st_dev != b.st_dev)
    var folder = dir / "folder"
    createDir(folder / "in")
    writeFile(folder / "in" / "a.txt", "in a folder")
    createSymlink("a.txt", folder / "in" / "b.txt")
    most.rlim_cur = 0
    discard setrlimit(cint(1), most)
    kept.put("volume", "9")
    let said = saveSettings("full", kept)
    var told: array[6, bool]
    template tells(k: int; body: untyped) =
      try: body
      except IOError, OSError: told[k] = true
    tells(0): writeWhole(p, "small words")
    tells(1): writeWhole(p, "small words", sync = false)
    tells(2): copyFully(small, dir / "copy.txt")
    tells(3): vCopyFile(small, dir / "copy2.txt")
    if otherDisk:
      tells(4): moveFully(small, shm)
      tells(5): vMove(folder, shm)
    discard setrlimit(cint(1), was)
    check not said and loadSettings("full").getInt("volume") == 7, "a full disk: `saveSettings` says no, the settings are as they were"
    check told[0] and told[1] and readFile(p) == "by its link", "a small file: told too, the old words there"
    check told[2] and told[3] and not fileExists(dir / "copy2.txt"), "a small copy: told, no part of it left"
    if otherDisk:
      check told[4] and told[5] and readFile(small) == "small" and readFile(folder / "in" / "a.txt") == "in a folder" and
        not dirExists(shm) and not fileExists(shm), "a move to another disk that is full: what was to go is where it was"
      vMove(folder, shm)
      check not dirExists(folder) and readFile(shm / "in" / "b.txt") == "in a folder" and symlinkExists(shm / "in" / "b.txt"),
        "... and with room it goes, its links too"
      removeDir(shm)

# ---- a frame as thick on each side ----
fakeDriver()
startApp("box", W, H)
for thick in 1 .. 4:
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    box(rect(100, 100, 40, 30), color(200, 0, 0, 128), thick)
  invalidate()
  run()
  var sides: array[4, int]
  for k in 0 ..< 15:
    sides[0] += ord(px(120, 100 + k) != 0xFFFFFF)
    sides[1] += ord(px(120, 129 - k) != 0xFFFFFF)
    sides[2] += ord(px(100 + k, 115) != 0xFFFFFF)
    sides[3] += ord(px(139 - k, 115) != 0xFFFFFF)
  check sides == [thick, thick, thick, thick] and px(99, 115) == 0xFFFFFF and px(140, 115) == 0xFFFFFF and px(120, 130) == 0xFFFFFF,
    "`box` " & $thick & " thick: each side as thick (" & $sides & ")"
  if thick > 1: check px(139, 129) == px(120, 129) and px(100, 100) == px(120, 100), "... and see-through, even at its corners"

# ---- a list that grows while it is gone through ----
block:
  # (the frame report names the fonts first used in a frame: one that was let go of is read again to be named, and
  # goes into that very list -- an app built with no fonts of its own ended there)
  startFrameReport()

  typeset.facesMadeNow = @[(fMonoBoldItalic, 2000), (fSerifBoldItalic, 2000), (fSerifItalic, 2000)]
  view = proc () = label "words"
  run(3)
  check typeset.facesMadeNow.len == 0, "fonts named that are read again for it"
  stopFrameReport()
  # (a hook that adds one -- the first `toast` does -- is no end of the app)
  var asked {.global.} = 0
  proc second() {.nimcall.} = inc asked
  proc first() {.nimcall.} =
    if asked == 0: beginFrameHooks.add second
  beginFrameHooks.add first
  run(1)
  check asked > 0, "a hook added by a hook runs too"
  beginFrameHooks.setLen(beginFrameHooks.len - 2)

# ---- what is there and is no file: a socket, a device ----
when defined(linux) and not defined(android):
  block:
    let run = dir / "run"
    createDir(run / "pulse")
    let s = newSocket(net.AF_UNIX, net.SOCK_STREAM, net.IPPROTO_NONE)
    check systemAudioSinkIn(run) != "pulsesink", "no sound server: not asked for"
    s.bindUnix(run / "pulse" / "native")
    check not fileExists(run / "pulse" / "native") and isThere(run / "pulse" / "native"), "a socket is there, though no file"
    check systemAudioSinkIn(run) == "pulsesink", "PulseAudio found by its socket"
    check isThere("/dev/null") and isThere(dir) and not isThere(run / "nothing") and not isThere(""), "a device, a folder; nothing"
    s.close()

# ---- a long justified Arabic paragraph -----------------------------------------------------------------------
block:
  proc took(words: int): float =
    var s = ""
    for i in 0 ..< words: s.add (if i > 0: " " else: "") & ["المستشفى", "كتاب", "السلام", "عليكم", "يستطيع", "مدرسة", "البحر"][i mod 7]
    var td = newText(s, defaultStyle())
    td.boxW = 300
    td.boxH = 1e6
    td.para.align = justifyRight
    td.para.rtl = 2
    td.para.kashida = kaMedium
    let t0 = getMonoTime()
    let l = layoutText(td)
    doAssert l.lines.len > words div 12
    float((getMonoTime() - t0).inMicroseconds) / 1000
  discard took(100)
  let (short, long) = (min(took(1000), took(1000)), min(took(4000), took(4000)))
  check long < short * 12, "four times the words, not sixteen times the time: " & $short.int & " and " & $long.int & " ms"

# ---- the Vulkan driver's numbers, where the C compiler has them on this processor (Vulkan's header's places) ----
import retroui/vulkan {.all.}
import std/importutils
block:
  privateAccess(VkDeviceFacts)
  privateAccess(VkLimitsStart)
  var f: VkDeviceFacts
  template at(field: untyped): int = cast[int](addr f.limits.field) - cast[int](addr f)
  let got = (at(maxImageDimension2D), at(maxComputeWorkGroupCount), at(minUniformBufferOffsetAlignment))
  # (a 32-bit Intel but Windows': its 64-bit numbers at multiples of 4)
  const tight = sizeof(pointer) == 4 and defined(i386) and not defined(windows)
  check got == (if tight: (296, 508, 600) else: (300, 516, 616)), "the driver's limits, each in its place: " & $got

# ---- a raw photo's tiles -------------------------------------------------------------------------------------
block:
  var px = newSeq[uint16](64 * 64)
  for i in 0 ..< px.len: px[i] = uint16(i * 31 and 0x3FFF)
  let tile = encodeLj92(px, 64, 64)
  let file = "head" & tile & tile
  let d = decodeLj92(file, 4 + tile.len, tile.len)
  check d.px == px and d.w * d.comps == 64 and d.h == 64, "a tile in the middle of the file, as it was"

when defined(windows):
  # ---- Windows' own sensors: a machine without them says so, and nothing stops ----
  let moves = startMotion()
  sleep(200)
  check motion().ok == moves or not motion().ok, "an accelerometer: " & (if moves: "there" else: "none")
  stopMotion()
  for kind in SensorKind:
    let there = canSensor(kind)
    check startSensor(kind) == there, $kind & (if there: ": there" else: ": none")
    stopSensor(kind)
  check not canSensor(skSteps), "steps are nobody's there"

when defined(linux) and not defined(android):
  import retroui/[iio, sharesheet]
  import retroui/uirelays/dbus
  import retroui/capture {.all.}

  # ---- a webcam's controls: the kernel's calls answered by a camera of numbers ----
  block:
    privateAccess(V4lQuery)
    privateAccess(V4lControl)
    privateAccess(CamState)
    var now {.global.}: Table[uint32, int32]
    now[CidExposure] = 156
    v4lAsk = proc (fd: cint; req: uint; arg: pointer): cint {.nimcall.} =
      if req == VidiocQueryctrl:
        let q = cast[ptr V4lQuery](arg)
        case q.id
        of CidZoom: (q.minimum, q.maximum, q.step, q.default) = (100'i32, 500'i32, 10'i32, 100'i32)
        of CidExposure: (q.minimum, q.maximum, q.step, q.default) = (3'i32, 2047'i32, 1'i32, 250'i32)
        of CidExposureAuto: (q.minimum, q.maximum, q.step, q.default) = (0'i32, 3'i32, 1'i32, 3'i32)
        of CidLedMode: q.flags = 1                      # (disabled)
        else: return -1
        return 0
      let c = cast[ptr V4lControl](arg)
      if req == VidiocGCtrl: c.value = now.getOrDefault(c.id)
      else: now[c.id] = c.value
      0
    let cam = CamState(sys: V4lCam())
    V4lCam(cam.sys).knobs()
    let c = cam.sysCaps
    check c.zoomMin == 1 and c.zoomMax == 5 and not c.flash, "a webcam's zoom, once to five times; no lamp"
    check c.exposureMax > 3.6 and c.exposureMax < 3.8 and c.exposureMin == -4, "its exposure, from what it had by itself"
    check cam.sysSet("zoom", "2.54") and now[CidZoom] == 250, "twice and a half, on its step"
    check cam.sysSet("zoom", "9") and now[CidZoom] == 500, "... never past its most"
    check cam.sysSet("exposure", "1") and now[CidExposureAuto] == 1 and now[CidExposure] == 312, "one EV brighter: twice as long, by hand"
    check cam.sysSet("exposure", "0") and now[CidExposureAuto] == 3, "0: by itself again"
    check not cam.sysSet("flash", "torch") and not cam.sysSet("focus", "0.5 0.5"), "what it has not is told"

  # ---- the kernel's sensors, a folder of its files made here ----
  iioDir = dir / "iio"
  let dev = iioDir / "iio:device0"
  createDir(dev)
  check not canSensor(skLight) and not startMotion(), "a machine without sensors says so"
  proc put(name, value: string) = writeFile(dev / name, value & "\n")
  # (raw numbers of 1/1000 m/s²; the sensor turned a quarter on the board: its x is the screen's y)
  for (n, v) in {"in_accel_x_raw": "0", "in_accel_y_raw": "-4905", "in_accel_z_raw": "8496", "in_accel_scale": "0.001",
                 "in_accel_mount_matrix": "0, 1, 0; -1, 0, 0; 0, 0, 1", "in_illuminance_input": "312.5",
                 "in_pressure_raw": "4050", "in_pressure_scale": "0.025", "in_temp_input": "23500",
                 "in_magn_x_raw": "-100", "in_magn_y_raw": "0", "in_magn_z_raw": "-300", "in_magn_scale": "0.0015"}.items: put(n, v)
  check startMotion(), "its accelerometer is found"
  var m: Motion
  for _ in 0 ..< 200:
    m = motion()
    if m.ok: break
    sleep(5)
  check m.ok and abs(m.tiltX - 0.5) < 0.01 and abs(m.tiltY) < 0.01 and abs(m.gravity[2] - 8.496) < 0.01,
    "leaning right by half, the sensor's place in the machine counted: " & $m.tiltX
  check not shaken(), "still"
  for i in 0 ..< 8:
    put("in_accel_y_raw", (if i mod 2 == 0: "-24000" else: "24000"))
    sleep(45)
  var shook = false
  for _ in 0 ..< 60:
    if shaken():
      shook = true
      break
    sleep(5)
  check shook, "three hard jolts: shaken"
  check not shaken(), "... told once"
  stopMotion()
  check not motion().ok, "turned off"
  for (kind, want) in [(skLight, 312.5), (skPressure, 1012.5), (skTemperature, 23.5), (skCompass, 90.0)]:
    check canSensor(kind) and startSensor(kind), $kind & ": there"
    var v = NaN
    for _ in 0 ..< 200:
      v = sensor(kind)
      if not v.isNaN: break
      sleep(5)
    check abs(v - want) < 0.01, "... " & $v
    stopSensor(kind)
    check sensor(kind).isNaN, "... and off"
  check not canSensor(skSteps) and not canSensor(skProximity), "what it has not, it has not"

  # ---- polkit: the desktop asked who is there, its answers given here ----
  if findExe("dbus-daemon").len > 0:
    let daemon = startProcess("dbus-daemon", args = ["--session", "--nofork", "--print-address"], options = {poUsePath})
    let address = daemon.outputStream.readLine()
    putEnv("DBUS_SYSTEM_BUS_ADDRESS", address)
    let me = getAppFilename().extractFilename.toLowerAscii
    var id = ""
    for c in me:
      if c in {'a'..'z', '0'..'9', '-'}: id.add c
    check not canUnlock(), "a program no package put here has no action to ask for"
    putEnv("RETRO_POLKIT_ACTIONS", dir)
    writeFile(dir / "org.retroui." & id & ".policy", LinuxApp(id: id, name: "Test").policyOf)
    check canUnlock(), "one installed by its package has"
    let authority = connectBus(address)
    var w: DBusWriter
    w.str("org.freedesktop.PolicyKit1")
    w.u32(0)
    discard authority.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName", "su", w.buf)
    proc ask(yes, challenge: bool; error = false): tuple[action: string; flags: uint32; answer: LockAnswer] =
      doAssert askUnlock("To show what is private")
      doAssert unlockAnswer() == laAsking
      for _ in 0 ..< 400:
        for msg in authority.receive():
          if msg.member != "CheckAuthorization": continue
          var r = msg.reader
          r.skip("(sa{sv})")
          result.action = r.str()
          r.skip("a{ss}")
          result.flags = r.u32()
          if error: authority.replyError(msg, "org.freedesktop.PolicyKit1.Error.Failed", "no such action")
          else:
            var a: DBusWriter
            a.struct()
            a.boolean(yes)
            a.boolean(challenge)
            a.endArray(a.beginArray(8))
            authority.reply(msg, "(bba{ss})", a.buf)
        result.answer = unlockAnswer()
        if result.answer != laAsking: return
        sleep(2)
    let a = ask(true, false)
    check a.action == "org.retroui." & id & ".unlock" and a.flags == 1 and a.answer == laOk, "asked for the app's own action: it is the owner"
    check ask(false, false).answer == laFailed, "another, or a Cancel: no"
    check ask(false, true).answer == laUnavailable, "nothing there that could ask"
    check ask(false, false, error = true).answer == laUnavailable, "an error of polkit's"
    authority.close()
    daemon.terminate()
    discard daemon.waitForExit(2000)
    daemon.close()

  # ---- the kit's share sheet ----
  check shareDeeds("words", "", []) == @[sdCopy, sdMail], "words: copied, or sent"
  check sdShow in shareDeeds("", "", ["/tmp/a", "/tmp/b"]) and sdOpen notin shareDeeds("", "", ["/tmp/a", "/tmp/b"]), "files: shown in their folder"
  check mailAddress("A & B", "One\ntwo", "https://www.foxoman.net/?a=1") ==
    "mailto:?subject=A%20%26%20B&body=One%0D%0Atwo%0D%0Ahttps%3A%2F%2Fwww.foxoman.net%2F%3Fa%3D1", "a letter's link"

  # ---- the packages of an app that asks its owner ----
  let prog = dir / "asks"
  writeFile(prog, "\x7fELF org.freedesktop.PolicyKit1.Authority")
  let asks = LinuxApp(id: "asks", name: "Asks & Tells", version: "1.0", program: prog)
  check asks.asksOwner and "Asks and Tells" in asks.policyOf and "auth_self" in asks.policyOf, "its action, in words polkit reads whole"
  writeFile(prog, "\x7fELF")
  check not asks.asksOwner, "another app's packages have none"

  # ---- the kinds of file an app opens, installed for this user: the desktop knows them ----
  if findExe("update-mime-database").len > 0:
    let home = dir / "home"
    createDir(home)
    var notes = LinuxApp(id: "retronotes", name: "Notes & More", version: "1.0", program: prog)
    notes.opens = openKinds(".rnote,application/pdf", "retronotes")
    writeFile(dir / "notes.tar.gz", notes.tarballOf)
    let env = newStringTable({"HOME": home, "PATH": getEnv("PATH"), "XDG_DATA_DIRS": "/usr/share"})
    let (said, code) = execCmdEx("tar xzf notes.tar.gz && sh retronotes-1.0/install.sh", env = env, workingDir = dir)
    # (what the desktop reads its kinds from, made by its own tool)
    let known = try: readFile(home / ".local/share/mime/globs2") except IOError: ""
    check code == 0 and "application/x-retronotes-rnote:*.rnote" in known, "a file of the app's own kind is known" & (if code != 0: ": " & said else: "")
    let entry = readFile(home / ".local/share/applications/retronotes.desktop")
    check "MimeType=application/x-retronotes-rnote;application/pdf;\n" in entry, "its menu entry opens both"
    discard execCmdEx("sh retronotes-1.0/install.sh --uninstall", env = env, workingDir = dir)
    check not fileExists(home / ".local/share/mime/packages/retronotes.xml"), "taken away with it"

  # ---- the files an app brings with it: in every package, found by the installed program ----
  block:
    let home = dir / "home2"
    createDir(home)
    let finder = dir / "finder"
    writeFile(finder & ".nim", "import retroui/mapfile\nvar m = mapAsset(\"sets/words.txt\")\nif m.ok: stdout.write m.text(0 .. m.len - 1)\nelse: quit m.error\n")
    let src = currentSourcePath().parentDir.parentDir / "src"
    let (made, bad) = execCmdEx(quoteShellCommand([getCurrentCompilerExe(), "c", "--hints:off", "--path:" & src,
                                                   "--nimcache:" & dir / "nc-finder", "-o:" & finder, finder & ".nim"]))
    check bad == 0, "a program that reads a file of its own" & (if bad != 0: ": " & made else: "")
    var app = LinuxApp(id: "finder", name: "Finder", version: "1.0", program: finder)
    # (a path too long for a tar's name: its folders in the field for them)
    let deep = "sets/" & repeat("folder-", 11) & "/" & repeat("file-", 8) & ".bin"
    app.files = @[("sets/words.txt", "one two"), (deep, "deep")]
    writeFile(dir / "finder.tar.gz", app.tarballOf)
    let env = newStringTable({"HOME": home, "PATH": getEnv("PATH")})
    let (said, code) = execCmdEx("tar xzf finder.tar.gz && sh finder-1.0/install.sh", env = env, workingDir = dir)
    check code == 0 and readFile(home / ".local/share/finder/files" / deep) == "deep", "installed, a long path whole" & (if code != 0: ": " & said else: "")
    let (words, there) = execCmdEx(home / ".local/bin/finder", workingDir = home)
    check there == 0 and words.strip == "one two", "... and found by it: " & words
    if findExe("dpkg-deb").len > 0:
      writeFile(dir / "finder.deb", app.debOf)
      let (list, _) = execCmdEx("dpkg-deb -c finder.deb", workingDir = dir)
      check "./usr/share/finder/files/sets/words.txt" in list and deep in list, "the Debian package's too"
    discard execCmdEx("sh finder-1.0/install.sh --uninstall", env = env, workingDir = dir)
    check not dirExists(home / ".local/share/finder/files"), "taken away with it"
    let (none, gone) = execCmdEx(quoteShell(finder), workingDir = home)
    check gone != 0 and "no such asset" in none, "none there: said"

# ---- the kinds of file, on every system's paper --------------------------------------------------------------
block:
  let kinds = openKinds("image/jpeg, .RNote,application/pdf,image/jpeg", "Retro Notes")
  check kinds.len == 3 and kinds[0].exts == @["jpg", "jpeg"] and kinds[1].own and kinds[1].mime == "application/x-retronotes-rnote",
    "kinds: known by name, one's own by its ending, none twice"
  check openKinds("image/*", "a").len >= 9 and openKinds("*/*", "a")[0].uti == "public.data", "a family; everything"
  for wrong in [".r note", "pdf", "a/b/c", "."]:
    var told = false
    try: discard openKinds(wrong, "a")
    except ValueError: told = true
    check told, "no kind of file: " & wrong
  let plist = macInfoPlist("Notes & More", "org.me.notes", "Notes", "1.0", extra = macDocTypes(kinds, "Notes & More"))
  let x = parseXml(plist)
  check "com.adobe.pdf" in plist and "org.retroui.retronotes.rnote" in plist and x.findAll("key").len > 20, "Apple's: well-formed, both named"
  var m = MsixApp(name: "Retro.Notes", publisher: "CN=Test", version: "1.0.0.0", displayName: "Notes", publisherName: "Test", exe: "notes.exe")
  m.opens = kinds
  let man = parseXml(manifestOf(m))
  var types: seq[string]
  for t in man.findAll("uap:FileType"): types.add t.innerText
  check types == @[".jpg", ".jpeg", ".rnote", ".pdf"] and man.findAll("Application")[0].findAll("Extensions").len == 1, "Windows': " & types.join(" ")
  let web = parseJson("{ \"name\": \"n\"" & webOpens(kinds, "image/*,.rnote", "Retro Notes") & " }")
  check web["file_handlers"][0]["accept"]["application/x-retronotes-rnote"][0].getStr == ".rnote" and
    web["share_target"]["params"]["files"][0]["accept"].len == 2, "a page's manifest"
  check webOpens([], "", "a") == "", "... and none asked, none said"

removeDir(dir)
echo "v09959: ", passed, " checks"
