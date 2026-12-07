## The stream check (0.99.7): retro_exoplayer's player in Android's emulator, as CI runs it
## (`tests/android/streamcheck.sh` puts the film in and collects the lines):
##
## - a film whose sound is AC-3 (ac3.mkv in its data folder, made by the script with ffmpeg) plays, its sound
##   listed in `StreamEvent.tracks` -- FFmpeg's decoders loaded from the APK (`ffmpeg`), no sound
##   left `unplayable` (A1: R8 renamed a class libffmpegJNI.so names, and such a film was silent);
## - while nothing showed it said what for (`waiting`), and nothing once it shows (B4);
## - a stream that never answers, with a time out of 3 s: `error` says so, `waiting` said
##   connecting meanwhile (B4);
## - its position moves while it plays, the state posted by the player, nothing asked a frame (B5).
##
## Built with FFmpeg's library beside it (`retroapk ... --java:FFOUT`, FFOUT/lib/x86_64/libffmpegJNI.so
## from packages/retro_exoplayer/ffmpeg/build-ffmpeg.sh). Its lines -- PASS, FAIL, INFO -- go to
## results.txt in its data folder.
##
##   retroapk tests/android/streamcheck.nim --debuggable --abi:x86_64 --java:FFOUT \
##     --nim:--path:packages/retro_exoplayer/src -o:build/streamcheck.apk
##   sh tests/android/streamcheck.sh
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retro_exoplayer

var
  outDir = dataDir("streamcheck")
  lines: seq[string]
  failed = 0
  step = 0                           # (0 the film, 1 the stream that never answers, 2 done)
  stepAt = -1
  waits: set[StreamWait]
  lastPos = -1
  moved = 0
  soundSaid = false
createDir(outDir)

proc say(line: string) =
  echo line
  lines.add line
  if line.startsWith("FAIL"): inc failed

proc check(ok: bool; what: string) = say((if ok: "PASS " else: "FAIL ") & what)

proc finish() =
  say "INFO " & $failed & " failed"
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: echo "streamcheck: results.txt not written"
  quitApp()

app "streamcheck", 720, 1280:
  if stepAt < 0: stepAt = ui.now
  let r = rect(0, 0, ui.w, ui.h div 2)
  case step
  of 0:
    let film = outDir / "ac3.mkv"
    if not fileExists(film):
      check false, "A1: ac3.mkv is in its data folder (the script puts it in)"
      step = 2
    else:
      let e = streamView("file://" & film, r, key = "film", timeoutMs = 20000)
      waits.incl e.waiting
      if e.positionMs != lastPos:
        if lastPos >= 0 and e.playing: inc moved
        lastPos = e.positionMs
      if not soundSaid and (e.tracks.len > 0 or e.unplayable.len > 0):
        soundSaid = true
        say "INFO A1: tracks " & $e.tracks.len & ", unplayable " & $e.unplayable & ", ffmpeg " & $e.ffmpeg &
            ", format " & e.format
      let done = e.error.len > 0 or (moved >= 4 and soundSaid) or ui.now - stepAt > 25000
      if done:
        var sound = false
        for t in e.tracks:
          if t.audio: sound = true
        check e.error.len == 0, "A1: the film plays (" & e.error & ")"
        check e.ffmpeg, "A1: FFmpeg's sound decoders loaded from the APK (libffmpegJNI.so)"
        check sound, "A1: its AC-3 sound listed in StreamEvent.tracks"
        check e.unplayable.len == 0, "A1: no sound left unplayable (" & e.unplayable.join(" ") & ")"
        check waits * {swConnecting, swHeader, swKeyFrame} != {} and e.waiting == swNone,
              "B4: what it waited for said while nothing showed, nothing once it shows (" & $waits & ")"
        check moved >= 4, "B5: its position moved as it played, the state posted (" & $moved & " moves)"
        streamClose("film")
        waits = {}
        step = 1
        stepAt = ui.now
  of 1:
    # (an address no one answers: 10.255.255.1 is not routed)
    let e = streamView("http://10.255.255.1/never.m3u8", r, key = "never", timeoutMs = 3000)
    waits.incl e.waiting
    if e.error.len > 0 or ui.now - stepAt > 15000:
      check "Nothing to show after 3 s" in e.error, "B4: a stream that never answers stops at its time out (" &
            e.error & ")"
      check swConnecting in waits, "B4: it said it was connecting meanwhile (" & $waits & ")"
      streamClose("never")
      step = 2
  else: finish()
  label "Stream check: step " & $step
