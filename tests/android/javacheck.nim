## The Java check (0.99.16): what an Android app asks of Java at rest, checked in Android's
## emulator by CI (`tests/android/javacheck.sh` starts it, kills it and looks for its
## notification):
##
## - the app's cache folder is its own (`privateTempDir`): written and read back -- it was
##   /data/local/tmp, which an app cannot write;
## - a sound and a buzz asked in a frame return at once (`playSound`, `vibrate`): Java readies its
##   player on the kit's own thread, not in the frame (35 to 72 ms on a tablet before);
## - the polls an app may ask every frame (`notificationActions`, `sharedIn`, `takeLink`) make no
##   garbage in Java while nothing came for the app: ART's count of the bytes Java allocated, over
##   frames that ask them, beside frames that do not (Dial's 6 MB a minute at 120 Hz before);
## - `notifyAt` set, then the app's process killed: the notification comes at its time (the
##   script looks);
## - (0.99.42) a picture and a text put where the user finds them (`copyToShared`: the phone's
##   Pictures and Download, through its media store -- no access to all files asked).
##
## Its lines -- PASS, FAIL, INFO -- go to results.txt in its data folder, "done" last.
##
##   retroapk tests/android/javacheck.nim --debuggable --abi:x86_64 -o:build/javacheck.apk
##   sh tests/android/javacheck.sh
##
## (0.99.17) On real phones and tablets: a Game Loop test in Firebase Test Lab
## (`.github/workflows/devices.yml`, built with `retroapk --game-loop`): the same checks, its lines
## written to the file Test Lab gave it (RETRO_TEST_LOOP_FD), and it ends by itself -- no script
## kills it, so the notification with the app closed is said as INFO, not looked for.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, times, monotimes, strutils, math]
import retroui
import retroui/[media, native, notifyat, system, device, imaging]
import retroui/uirelays/services

var
  outDir = dataDir("javacheck")
  lines: seq[string]
let loop = getEnv("RETRO_TEST_LOOP").len > 0   # (a Game Loop test: no script kills it or looks)

proc say(kind, s: string) =
  lines.add kind & " " & s
  echo "javacheck: ", kind, " ", s
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: echo "javacheck: results.txt not written"

proc check(ok: bool; s: string) = say(if ok: "PASS" else: "FAIL", s)

proc javaBytes(): int64 =
  ## (ART's count of the bytes Java allocated since the process started)
  try: parseBiggestInt(javaStatic("android.os.Debug", "getRuntimeStat", "art.gc.bytes-allocated"))
  except ValueError: -1

proc tone(path: string) =
  ## (a second of a 440 Hz tone, a 16-bit mono WAV)
  var s = "RIFF\0\0\0\0WAVEfmt "
  template u32(v: int) = (for k in 0 .. 3: s.add char((v shr (8 * k)) and 255))
  template u16(v: int) = (for k in 0 .. 1: s.add char((v shr (8 * k)) and 255))
  u32(16); u16(1); u16(1); u32(22050); u32(44100); u16(2); u16(16)
  s.add "data"
  u32(44100)
  for i in 0 ..< 22050: u16(int(sin(float(i) * 2 * PI * 440 / 22050) * 8000) and 0xFFFF)
  writeFile(path, s)

proc ms(a, b: MonoTime): float = float((b - a).inMicroseconds) / 1000

proc main() =
  createDir(outDir)
  removeFile(outDir / "results.txt")
  openApp("Java check", 400, 600)
  var step = 0
  var since = getMonoTime()
  var frames = 0
  var bytes0, quiet = 0'i64
  var quietFrames = 0
  var stop = false
  while beginFrame():
    inc frames
    label "Java check: step " & $step
    let secs = float((getMonoTime() - since).inMilliseconds) / 1000
    case step
    of 0:
      let d = privateTempDir("javacheck")
      var ok = false
      try:
        writeFile(d / "a.txt", "hello")
        ok = readFile(d / "a.txt") == "hello"
      except IOError: discard
      check ok and "/cache" in d, "the app's cache folder its own, written and read back: " & d
      # (0.99.42) a copy where the user finds it, no access to all files asked: the media store on
      # Android 10 and later (before, the app's storage permission -- which this one has not)
      let pic = newBitmap(4, 4, 0xFF208060'u32)
      let src = d / "javacheck-card.png"
      if savePng(pic, src):
        let r = copyToShared(src, sfPictures)
        let t = d / "javacheck-notes.txt"
        writeFile(t, "notes")
        let r2 = copyToShared(t, sfDownloads)
        if androidVersion().sdk >= 29:
          check r.startsWith("content://") and r2.startsWith("content://"),
                "copyToShared: a picture in Pictures, a text in Download (" & r & ", " & r2 & ")"
        else:
          say "INFO", "copyToShared before Android 10 (the storage permission): " & r & ", " & r2
      step = 1
    of 1:
      var d = privateTempDir("javacheck")
      try: tone(d / "tone.wav")
      except IOError:
        d = outDir
        tone(d / "tone.wav")
      let t0 = getMonoTime()
      let id = playSound(d / "tone.wav")
      let t1 = getMonoTime()
      discard vibrate(40)
      let t2 = getMonoTime()
      # (a call that only hands the work over: a few milliseconds at most, even in an emulator)
      check ms(t0, t1) < 15 and ms(t1, t2) < 15,
            "a sound and a buzz asked in a frame: playSound " & formatFloat(ms(t0, t1), ffDecimal, 2) &
            " ms, vibrate " & formatFloat(ms(t1, t2), ffDecimal, 2) & " ms (id " & $int(id) & ")"
      step = 2
      since = getMonoTime()
      frames = 0
      bytes0 = javaBytes()
    of 2:
      # (frames asking Java nothing: what Java makes by itself meanwhile)
      if secs >= 10:
        quiet = javaBytes() - bytes0
        quietFrames = frames
        say "INFO", "frames asking nothing: " & $frames & ", Java allocated " & $quiet & " bytes"
        step = 3
        since = getMonoTime()
        frames = 0
        bytes0 = javaBytes()
    of 3:
      # (... and frames asking the three polls each, as their docs allow)
      discard notificationActions()
      discard sharedIn()
      discard takeLink()
      if secs >= 10:
        let b = javaBytes() - bytes0
        let more = float(b) / float(max(1, frames)) - float(quiet) / float(max(1, quietFrames))
        # (0.99.15: 2,812 bytes more a frame on Android 12's emulator -- three calls into Java, their
        # strings, their answers; a third of that is no noise)
        check more < 1000, "three polls asked every frame, nothing come for the app: " & $frames &
              " frames, Java allocated " & $b & " bytes, " & formatFloat(more, ffDecimal, 0) &
              " a frame more than frames asking nothing"
        step = 4
    of 4:
      let ok = notifyAt(getTime() + initDuration(seconds = 90), "Javacheck alarm",
                        "set with the app open, shown with it closed", "javacheck")
      check ok, "notifyAt set, 90 seconds on (the script kills the app and looks for it)"
      if loop: say "INFO", "the notification with the app closed: not looked for (a Game Loop: no script)"
      say "INFO", "done"
      step = 5
      if loop:
        # (the lines into the file Test Lab gave, which it keeps with the run; then the app ends)
        let fd = getEnv("RETRO_TEST_LOOP_FD")
        if fd.len > 0:
          try:
            var f: File
            if open(f, FileHandle(parseInt(fd)), fmWrite):
              f.write(lines.join("\n") & "\n")
              f.close()
          except CatchableError: echo "javacheck: the Game Loop's results not written"
        stop = true
    else: discard
    ui.redraw = true
    wakeIn(0)
    endFrame()
    if stop: break
  closeApp()

main()
